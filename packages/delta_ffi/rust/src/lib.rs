#![recursion_limit = "256"]

pub use deltachat::*;

mod mail_tls;
mod self_key;

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_accounts_finalize(token: *mut std::ffi::c_void) {
    let accounts = token.cast::<dc_accounts_t>();
    if accounts.is_null() {
        return;
    }
    _discard_native_operations(accounts as usize, &[]);
    let contexts = {
        let accounts = _block_on((&*accounts).read());
        accounts
            .get_all()
            .into_iter()
            .filter_map(|id| accounts.get_account(id))
            .collect::<Vec<_>>()
    };
    _discard_native_operations(accounts as usize, &contexts);
    dc_accounts_stop_io(accounts);
    dc_accounts_unref(accounts);
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_context_finalize(token: *mut std::ffi::c_void) {
    let context = token.cast::<dc_context_t>();
    if context.is_null() {
        return;
    }
    _discard_native_operations(context as usize, &[]);
    dc_stop_ongoing_process(context);
    dc_stop_io(context);
    dc_context_unref(context);
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_context_release(token: *mut std::ffi::c_void) {
    let context = token.cast::<dc_context_t>();
    if !context.is_null() {
        _discard_native_operations(context as usize, &[]);
        dc_context_unref(context);
    }
}

use std::borrow::Cow;
use std::collections::HashMap;
use std::ffi::{CStr, CString};
use std::io::Write;
use std::os::raw::c_char;
use std::ptr;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, LazyLock, Mutex};
use std::time::Duration;

use brotli::DecompressorWriter;
use deltachat_core::accounts::Accounts;
use deltachat_core::chat::ChatId;
use deltachat_core::constants::{Blocked, Chattype, DC_CHAT_ID_LAST_SPECIAL};
use deltachat_core::contact::{self, Origin};
use deltachat_core::context::Context;
use deltachat_core::key::{DcKey, SignedPublicKey, SignedSecretKey};
use deltachat_core::message::MsgId;
use deltachat_core::sql;
use deltachat_core::EventType;
use mailparse::{parse_mail, DispositionType, ParsedMail};
use pgp::types::KeyDetails;
use serde_json::json;
use tokio::runtime::Runtime;
use tokio::sync::{Notify, RwLock};

const STORED_MIME_QUERY: &str = "SELECT mime_headers, mime_compressed FROM msgs WHERE id=?";
const RFC724_MID_QUERY: &str = "SELECT rfc724_mid FROM msgs WHERE id=?";
const RFC724_MID_MESSAGE_IDS_QUERY: &str = r#"
SELECT related.id
FROM msgs AS source
JOIN msgs AS related
  ON related.rfc724_mid = source.rfc724_mid
 AND related.chat_id = source.chat_id
 AND related.from_id = source.from_id
WHERE source.id = ?
  AND source.rfc724_mid != ''
  AND related.hidden = 0
ORDER BY related.timestamp ASC, related.id ASC
"#;
const MAX_MSG_ID_QUERY: &str = "SELECT COALESCE(MAX(id), 0) FROM msgs";
const MSG_IDS_AFTER_QUERY: &str = r#"
SELECT id
FROM msgs
WHERE id > ?
  AND chat_id > ?
  AND hidden = 0
ORDER BY id ASC
LIMIT ?
"#;
const MSG_DEBUG_INFO_QUERY: &str = r#"
SELECT id, rfc724_mid, server_folder, server_uid, chat_id, from_id, to_id,
       timestamp, type, state, msgrmsg, bytes, hidden,
       COALESCE(download_state, -1), COALESCE(mime_compressed, 0),
       COALESCE(LENGTH(txt), 0), COALESCE(LENGTH(subject), 0),
       COALESCE(LENGTH(param), 0),
       CASE WHEN mime_headers IS NULL THEN 0 ELSE LENGTH(mime_headers) END,
       mime_in_reply_to, mime_references
FROM msgs
WHERE id=?
"#;
const IMAP_MATCH_COUNT_QUERY: &str = r#"
SELECT COUNT(*)
FROM imap
WHERE rfc724_mid = (SELECT rfc724_mid FROM msgs WHERE id=?)
  AND rfc724_mid != ''
"#;
const STORED_MIME_COLUMN_BYTES: usize = 0;
const STORED_MIME_COLUMN_COMPRESSED: usize = 1;
const BROTLI_BUFFER_SIZE: usize = 4096;
const NULL_BYTE: u8 = 0;
const AXICHAT_OPENPGP_KEY_KIND_PUBLIC: i32 = 1;
const AXICHAT_OPENPGP_KEY_KIND_PRIVATE: i32 = 2;
const PUBLIC_KEY_ARMOR_BEGIN: &str = "-----BEGIN PGP PUBLIC KEY BLOCK-----";
const PRIVATE_KEY_ARMOR_BEGIN: &str = "-----BEGIN PGP PRIVATE KEY BLOCK-----";
const CONTACT_ID_LAST_SPECIAL: u32 = 9;

static _RUNTIME: LazyLock<Runtime> =
    LazyLock::new(|| Runtime::new().expect("failed to create tokio runtime"));
static _ACTIVE_BACKGROUND_FETCHES: LazyLock<Mutex<HashMap<usize, Arc<Notify>>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));
static _ACTIVE_CONTEXT_BACKGROUND_FETCHES: LazyLock<Mutex<HashMap<usize, Arc<Notify>>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));
static _NATIVE_OPERATIONS: LazyLock<Mutex<_NativeOperations>> =
    LazyLock::new(|| Mutex::new(_NativeOperations::default()));

#[derive(Default)]
struct _NativeOperations {
    next_id: u64,
    pending: HashMap<u64, _NativeOperation>,
    active: HashMap<u64, Arc<_NativeOperationCancellation>>,
}

struct _NativeOperationCancellation {
    owner: usize,
    kind: i32,
    context_identity: Option<usize>,
    stopped: AtomicBool,
    signal: Arc<Notify>,
}

impl _NativeOperationCancellation {
    fn clear_fetch_registration(&self) {
        let registry = match self.kind {
            1 => &*_ACTIVE_CONTEXT_BACKGROUND_FETCHES,
            6 => &*_ACTIVE_BACKGROUND_FETCHES,
            _ => return,
        };
        let mut active = registry
            .lock()
            .expect("active background fetch registry poisoned");
        if active
            .get(&self.owner)
            .is_some_and(|signal| Arc::ptr_eq(signal, &self.signal))
        {
            active.remove(&self.owner);
        }
    }
}

enum _NativeOperationResource {
    SelfKey(Context, self_key::Request),
    Context(Context),
    Accounts(Arc<RwLock<Accounts>>),
}

struct _NativeOperation {
    resource: _NativeOperationResource,
    kind: i32,
    argument: u64,
    request: Option<String>,
    cancellation: Arc<_NativeOperationCancellation>,
}

struct _NativeOperationGuard {
    id: u64,
    cancellation: Arc<_NativeOperationCancellation>,
}

impl Drop for _NativeOperationGuard {
    fn drop(&mut self) {
        self.cancellation.clear_fetch_registration();
        _NATIVE_OPERATIONS
            .lock()
            .expect("native operations poisoned")
            .active
            .remove(&self.id);
    }
}

fn _prepare_native_operation(
    owner: usize,
    resource: _NativeOperationResource,
    kind: i32,
    argument: u64,
    request: Option<String>,
) -> u64 {
    let id = {
        let mut operations = _NATIVE_OPERATIONS
            .lock()
            .expect("native operations poisoned");
        let Some(id) = operations.next_id.checked_add(1) else {
            return 0;
        };
        operations.next_id = id;
        id
    };
    let signal = match kind {
        1 => _register_active_context_background_fetch(owner),
        6 => _register_active_background_fetch(owner),
        _ => Some(Arc::new(Notify::new())),
    };
    let Some(signal) = signal else {
        return 0;
    };
    let cancellation = Arc::new(_NativeOperationCancellation {
        owner,
        kind,
        context_identity: match &resource {
            _NativeOperationResource::Context(context) | _NativeOperationResource::SelfKey(context, _) => Some(_context_identity(context)),
            _NativeOperationResource::Accounts(_) => None,
        },
        stopped: AtomicBool::new(false),
        signal,
    });
    let mut operations = _NATIVE_OPERATIONS
        .lock()
        .expect("native operations poisoned");
    operations.active.insert(id, cancellation.clone());
    operations.pending.insert(
        id,
        _NativeOperation {
            resource,
            kind,
            argument,
            request,
            cancellation,
        },
    );
    id
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_authentication_session(context: *mut dc_context_t) -> u64 {
    context
        .as_ref()
        .map(deltachat_core::authentication::session_id)
        .unwrap_or(0)
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_context_prepare_operation(
    context: *mut dc_context_t,
    kind: i32,
    argument: u64,
) -> u64 {
    let Some(context_ref) = context.as_ref() else {
        return 0;
    };
    if !matches!(kind, 1..=4 | 7)
        || (kind == 7 && !(1..=200).contains(&argument))
        || (kind == 1 && argument <= 2)
    {
        return 0;
    }
    _prepare_native_operation(
        context as usize,
        _NativeOperationResource::Context(context_ref.clone()),
        kind,
        argument,
        None,
    )
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_prepare_context_open(
    context: *mut dc_context_t,
    passphrase: *const c_char,
) -> u64 {
    let (Some(ctx), Some(passphrase)) = (context.as_ref(), _c_string_arg(passphrase)) else {
        return 0;
    };
    _prepare_native_operation(
        context as usize,
        _NativeOperationResource::Context(ctx.clone()),
        9,
        0,
        Some(passphrase),
    )
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_prepare_mailbox_history(
    context: *mut dc_context_t,
    request: *const c_char,
) -> u64 {
    let (Some(ctx), Some(request)) = (context.as_ref(), _c_string_arg(request)) else {
        return 0;
    };
    if request.len() > 65536 {
        return 0;
    }
    _prepare_native_operation(
        context as usize,
        _NativeOperationResource::Context(ctx.clone()),
        8,
        0,
        Some(request),
    )
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_accounts_prepare_operation(
    accounts: *mut dc_accounts_t,
    kind: i32,
    argument: u64,
) -> u64 {
    let Some(accounts_ref) = accounts.as_ref() else {
        return 0;
    };
    if !matches!(kind, 3..=6 | 11)
        || (kind == 6 && argument <= 2)
        || (kind == 11 && argument == 0)
        || (matches!(kind, 5 | 11) && u32::try_from(argument).is_err())
    {
        return 0;
    }
    _prepare_native_operation(
        accounts as usize,
        _NativeOperationResource::Accounts(std::ops::Deref::deref(accounts_ref).clone()),
        kind,
        argument,
        None,
    )
}

fn _context_identity(context: &Context) -> usize {
    std::ptr::from_ref(std::ops::Deref::deref(context)) as usize
}

fn _discard_native_operations(owner: usize, contexts: &[Context]) {
    let (pending, cancellations) = {
        let mut operations = _NATIVE_OPERATIONS
            .lock()
            .expect("native operations poisoned");
        let ids: Vec<u64> = operations
            .active
            .iter()
            .filter_map(|(id, cancellation)| {
                (cancellation.owner == owner
                    || contexts.iter().any(|context| {
                        Some(_context_identity(context)) == cancellation.context_identity
                    }))
                .then_some(*id)
            })
            .collect();
        let mut pending = Vec::new();
        let mut cancellations = Vec::new();
        for id in ids {
            if let Some(operation) = operations.pending.remove(&id) {
                pending.push((id, operation));
            }
            if let Some(cancellation) = operations.active.remove(&id) {
                cancellation.stopped.store(true, Ordering::Release);
                cancellation.clear_fetch_registration();
                cancellations.push(cancellation);
            }
        }
        (pending, cancellations)
    };
    for cancellation in &cancellations {
        cancellation.signal.notify_one();
    }
    for (id, operation) in pending {
        drop(_NativeOperationGuard {
            id,
            cancellation: operation.cancellation.clone(),
        });
    }
}

#[no_mangle]
pub extern "C" fn axichat_dc_discard_operation(id: u64) {
    let operation = _NATIVE_OPERATIONS
        .lock()
        .expect("native operations poisoned")
        .pending
        .remove(&id);
    if let Some(operation) = operation {
        drop(_NativeOperationGuard {
            id,
            cancellation: operation.cancellation.clone(),
        });
    }
}

#[no_mangle]
pub extern "C" fn axichat_dc_run_operation(id: u64) -> *mut c_char {
    let operation = _NATIVE_OPERATIONS
        .lock()
        .expect("native operations poisoned")
        .pending
        .remove(&id);
    let Some(mut operation) = operation else {
        return _string_to_c("Native operation is no longer available".to_string());
    };
    let _guard = _NativeOperationGuard {
        id,
        cancellation: operation.cancellation.clone(),
    };
    if matches!(operation.kind, 7 | 8) {
        return _string_to_c(run_history_on_worker(operation));
    }
    if let (_NativeOperationResource::Context(context), 2) = (&operation.resource, operation.kind) {
        return _string_to_c(configure_on_worker(
            context.clone(),
            Some(operation.cancellation),
        ));
    }
    let cancellation = &operation.cancellation;
    let result = _block_on(Box::pin(async {
        if cancellation.stopped.load(Ordering::Acquire) {
            return "Canceled".to_string();
        }
        match (&operation.resource, operation.kind) {
            (_NativeOperationResource::SelfKey(context, request), 10) => {
                request.run(context, cancellation).await.unwrap_or_else(_json_error)
            }
            (_NativeOperationResource::Context(context), 9) => {
                let Some(passphrase) = operation.request.take() else {
                    return "Missing database passphrase".to_string();
                };
                match context.open(passphrase).await {
                    Ok(true) => "1",
                    Ok(false) | Err(_) => "0",
                }
                .to_string()
            }
            (_NativeOperationResource::Context(context), 1) => {
                let fetched = tokio::select! {
                    biased;
                    _ = cancellation.signal.notified() => false,
                    result = mail_tls::fetch(context) => result,
                    _ = tokio::time::sleep(Duration::from_secs(operation.argument)) => false,
                };
                if fetched { "1" } else { "0" }.to_string()
            }
            (_NativeOperationResource::Context(context), kind @ (3 | 4)) => {
                if kind == 3 && !cancellation.stopped.load(Ordering::Acquire) {
                    if !mail_tls::ready(context).await {
                        return mail_tls::ERROR.to_string();
                    }
                    if !cancellation.stopped.load(Ordering::Acquire) {
                        context.start_io().await;
                    }
                } else {
                    context.stop_io().await;
                }
                if cancellation.stopped.load(Ordering::Acquire) {
                    context.stop_io().await;
                }
                String::new()
            }
            (_NativeOperationResource::Accounts(accounts), kind @ (3 | 4 | 11)) => {
                let accounts = accounts.write().await;
                if kind == 4 || cancellation.stopped.load(Ordering::Acquire) {
                    accounts.stop_io().await;
                    return String::new();
                }
                let result = if kind == 11 {
                    let done = mail_tls::retry_account(&accounts, operation.argument as u32).await;
                    if done { "1" } else { "0" }.to_string()
                } else {
                    match mail_tls::start_accounts(&accounts).await {
                        Ok(failed) if failed.is_empty() => String::new(),
                        Ok(failed) => json!(failed).to_string(),
                        Err(error) => error.to_string(),
                    }
                };
                if cancellation.stopped.load(Ordering::Acquire) {
                    accounts.stop_io().await;
                }
                result
            }
            (_NativeOperationResource::Accounts(accounts), 5) => {
                let mut accounts = accounts.write().await;
                if cancellation.stopped.load(Ordering::Acquire) {
                    return "0".to_string();
                }
                match accounts.remove_account(operation.argument as u32).await {
                    Ok(()) => "1",
                    Err(error) => {
                        accounts.emit_event(EventType::Error(format!(
                            "Failed to remove account: {error:#}"
                        )));
                        "0"
                    }
                }
                .to_string()
            }
            (_NativeOperationResource::Accounts(accounts), 6) => {
                let fetch = mail_tls::fetch_accounts(accounts, Duration::from_secs(operation.argument));
                let fetched = tokio::select! {
                    biased;
                    _ = cancellation.signal.notified() => false,
                    result = fetch => result,
                };
                if fetched { "1" } else { "0" }.to_string()
            }
            _ => "Invalid native operation".to_string(),
        }
    }));
    _string_to_c(result)
}

struct HistoryJob {
    _slot: tokio::sync::SemaphorePermit<'static>,
    operation: _NativeOperation,
    deadline: std::time::Instant,
    reply: std::sync::mpsc::SyncSender<String>,
}

static HISTORY_SLOT: tokio::sync::Semaphore = tokio::sync::Semaphore::const_new(1);
static HISTORY_WORKER: Mutex<Option<std::sync::mpsc::Sender<HistoryJob>>> = Mutex::new(None);

fn history_worker() -> std::io::Result<std::sync::mpsc::Sender<HistoryJob>> {
    let mut worker = HISTORY_WORKER.lock().unwrap();
    if let Some(sender) = worker.as_ref() {
        return Ok(sender.clone());
    }
    let (sender, jobs) = std::sync::mpsc::channel::<HistoryJob>();
    std::thread::Builder::new()
        .name("axi-mail-history".into())
        .stack_size(16 * 1024 * 1024)
        .spawn(move || {
            for job in jobs {
                let result = _block_on(run_history_page(&job));
                let _ = job.reply.send(result);
            }
        })?;
    *worker = Some(sender.clone());
    Ok(sender)
}

fn run_history_on_worker(operation: _NativeOperation) -> String {
    let deadline = std::time::Instant::now() + Duration::from_secs(90);
    let cancellation = &operation.cancellation;
    let slot = _block_on(async {
        tokio::select! {
            biased;
            _ = cancellation.signal.notified() => Err("Canceled"),
            _ = tokio::time::sleep_until(deadline.into()) => Err("Mailbox history timed out"),
            slot = HISTORY_SLOT.acquire() => slot.map_err(|_| "Mailbox history worker stopped"),
        }
    });
    let permit = match slot {
        Ok(permit) => permit,
        Err(error) => return error.to_string(),
    };
    if cancellation.stopped.load(Ordering::Acquire) {
        return "Canceled".to_string();
    }
    let sender = match history_worker() {
        Ok(sender) => sender,
        Err(error) => return format!("Cannot start mailbox history worker: {error}"),
    };
    let (reply, result) = std::sync::mpsc::sync_channel(1);
    let job = HistoryJob {
        operation,
        deadline,
        reply,
        _slot: permit,
    };
    if sender.send(job).is_err() {
        return "Mailbox history worker stopped".to_string();
    }
    result
        .recv()
        .unwrap_or_else(|_| "Mailbox history worker stopped".to_string())
}

async fn run_history_page(job: &HistoryJob) -> String {
    let operation = &job.operation;
    let _NativeOperationResource::Context(context) = &operation.resource else {
        return "Invalid history operation".to_string();
    };
    if operation.cancellation.stopped.load(Ordering::Acquire) {
        return "Canceled".to_string();
    }
    tokio::select! {
        biased;
        _ = operation.cancellation.signal.notified() => "Canceled".to_string(),
        _ = tokio::time::sleep_until(job.deadline.into()) => "Mailbox history timed out".to_string(),
        result = async {
            if !mail_tls::ready(context).await { return mail_tls::ERROR.to_string(); }
            if operation.kind == 7 {
                deltachat_core::inbox_history_page(context, operation.argument as u32).await
            } else if let Some(request) = operation.request.as_deref() {
                deltachat_core::mailbox_history_page(context, request).await
            } else {
                return "Missing mailbox request".to_string();
            }.map_or_else(|error| format!("Mailbox history failed: {error:#}"), |page| page.to_string())
        } => result,
    }
}

fn _block_on<T>(future: impl std::future::Future<Output = T>) -> T {
    _RUNTIME.block_on(future)
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_delete_msgs_checked(
    context: *mut dc_context_t,
    ids: *const u32,
    count: usize,
) -> i32 {
    mailbox_delete_operation(context, ids, count, true)
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_can_delete_mailbox_msgs(
    context: *mut dc_context_t,
    ids: *const u32,
    count: usize,
) -> i32 {
    mailbox_delete_operation(context, ids, count, false)
}

unsafe fn mailbox_delete_operation(
    context: *mut dc_context_t,
    ids: *const u32,
    count: usize,
    delete: bool,
) -> i32 {
    let Some(context) = context.as_ref() else {
        return 0;
    };
    if ids.is_null() || count == 0 {
        return 0;
    }
    let ids = std::slice::from_raw_parts(ids, count);
    if ids.iter().any(|id| *id <= 9) {
        return 0;
    }
    let ids: Vec<MsgId> = ids.iter().copied().map(MsgId::new).collect();
    if delete {
        i32::from(_block_on(deltachat_core::message::delete_mailbox_msgs(context, &ids)).is_ok())
    } else {
        i32::from(matches!(
            _block_on(deltachat_core::message::can_delete_mailbox_msgs(
                context, &ids
            )),
            Ok(true)
        ))
    }
}

fn configure_on_worker(
    context: Context,
    cancellation: Option<Arc<_NativeOperationCancellation>>,
) -> String {
    let worker = std::thread::Builder::new()
        .name("axi-mail-configure".into())
        .stack_size(16 * 1024 * 1024)
        .spawn(move || {
            _block_on(async {
                let Some(cancellation) = cancellation else {
                    return mail_tls::configure(&context).await;
                };
                anyhow::ensure!(!cancellation.stopped.load(Ordering::Acquire), "Canceled");
                let configure = mail_tls::configure(&context);
                tokio::pin!(configure);
                loop {
                    if cancellation.stopped.load(Ordering::Acquire) {
                        context.stop_ongoing().await;
                    }
                    tokio::select! {
                        result = &mut configure => return result,
                        _ = cancellation.signal.notified() => {},
                        _ = tokio::time::sleep(Duration::from_millis(10)), if cancellation.stopped.load(Ordering::Acquire) => {},
                    }
                }
            })
        });
    let result = match worker {
        Ok(worker) => worker.join().expect("mail configuration worker panicked"),
        Err(error) => Err(error.into()),
    };
    match result {
        Ok(()) => String::new(),
        Err(error) => deltachat_core::authentication::encode_error(&error),
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_configure_wait(context: *mut dc_context_t) -> *mut c_char {
    let Some(context) = context.as_ref() else {
        return _string_to_c("Missing configuration context".to_string());
    };
    _string_to_c(configure_on_worker(context.clone(), None))
}

#[allow(non_camel_case_types)]
pub struct axichat_dc_event_wait_t {
    emitter: Box<dc_event_emitter_t>,
    cancelled: AtomicBool,
    cancellation: Notify,
}

impl axichat_dc_event_wait_t {
    async fn recv(&self) -> Option<dc_event_t> {
        if self.cancelled.load(Ordering::Acquire) {
            return None;
        }
        tokio::select! {
            biased;
            _ = self.cancellation.notified() => None,
            event = self.emitter.recv() => event,
        }
    }

    fn cancel(&self) {
        self.cancelled.store(true, Ordering::Release);
        self.cancellation.notify_one();
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_event_wait_new(
    emitter: *mut dc_event_emitter_t,
) -> *mut axichat_dc_event_wait_t {
    if emitter.is_null() {
        return ptr::null_mut();
    }
    Box::into_raw(Box::new(axichat_dc_event_wait_t {
        emitter: Box::from_raw(emitter),
        cancelled: AtomicBool::new(false),
        cancellation: Notify::new(),
    }))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_event_wait_next(
    wait: *const axichat_dc_event_wait_t,
) -> *mut dc_event_t {
    let Some(wait) = wait.as_ref() else {
        return ptr::null_mut();
    };
    match _block_on(wait.recv()) {
        Some(event) => Box::into_raw(Box::new(event)),
        None => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_event_wait_cancel(wait: *const axichat_dc_event_wait_t) {
    if let Some(wait) = wait.as_ref() {
        wait.cancel();
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_event_wait_free(wait: *mut axichat_dc_event_wait_t) {
    if !wait.is_null() {
        drop(Box::from_raw(wait));
    }
}

fn _register_active_background_fetch(accounts: usize) -> Option<Arc<Notify>> {
    let mut active = _ACTIVE_BACKGROUND_FETCHES
        .lock()
        .expect("active background fetch registry poisoned");
    if active.contains_key(&accounts) {
        return None;
    }
    let signal = Arc::new(Notify::new());
    active.insert(accounts, signal.clone());
    Some(signal)
}

fn _stop_active_background_fetch(accounts: usize) -> bool {
    let active = _ACTIVE_BACKGROUND_FETCHES
        .lock()
        .expect("active background fetch registry poisoned");
    let Some(signal) = active.get(&accounts) else {
        return false;
    };
    signal.notify_one();
    true
}

fn _finish_active_background_fetch(accounts: usize) {
    _ACTIVE_BACKGROUND_FETCHES
        .lock()
        .expect("active background fetch registry poisoned")
        .remove(&accounts);
}

fn _register_active_context_background_fetch(context: usize) -> Option<Arc<Notify>> {
    let mut active = _ACTIVE_CONTEXT_BACKGROUND_FETCHES
        .lock()
        .expect("active context background fetch registry poisoned");
    if active.contains_key(&context) {
        return None;
    }
    let signal = Arc::new(Notify::new());
    active.insert(context, signal.clone());
    Some(signal)
}

fn _stop_active_context_background_fetch(context: usize) -> bool {
    let active = _ACTIVE_CONTEXT_BACKGROUND_FETCHES
        .lock()
        .expect("active context background fetch registry poisoned");
    let Some(signal) = active.get(&context) else {
        return false;
    };
    signal.notify_one();
    true
}

fn _finish_active_context_background_fetch(context: usize) {
    _ACTIVE_CONTEXT_BACKGROUND_FETCHES
        .lock()
        .expect("active context background fetch registry poisoned")
        .remove(&context);
}

struct _ActiveBackgroundFetchGuard {
    accounts: usize,
}

impl Drop for _ActiveBackgroundFetchGuard {
    fn drop(&mut self) {
        _finish_active_background_fetch(self.accounts);
    }
}

struct _ActiveContextBackgroundFetchGuard {
    context: usize,
}

impl Drop for _ActiveContextBackgroundFetchGuard {
    fn drop(&mut self) {
        _finish_active_context_background_fetch(self.context);
    }
}

fn _read_stored_mime(context: &Context, msg_id: MsgId) -> Option<Vec<u8>> {
    let query = context.sql();
    let fetched = _block_on(query.query_row(STORED_MIME_QUERY, (msg_id,), |row| {
        let bytes = sql::row_get_vec(row, STORED_MIME_COLUMN_BYTES)?;
        let compressed: Option<bool> = row.get(STORED_MIME_COLUMN_COMPRESSED)?;
        Ok((bytes, compressed.unwrap_or(false)))
    }))
    .ok()?;
    let (bytes, compressed) = fetched;
    if bytes.is_empty() {
        return None;
    }
    if !compressed {
        return Some(bytes);
    }
    _decompress_stored_mime(&bytes)
}

fn _read_original_mime_headers(context: &Context, msg_id: MsgId) -> Option<Vec<u8>> {
    let mime = _read_stored_mime(context, msg_id)?;
    let (headers, body_start) = mailparse::parse_headers(&mime).ok()?;
    if !headers
        .iter()
        .any(|header| header.get_key_ref().eq_ignore_ascii_case("from"))
    {
        return None;
    }
    Some(mime[..body_start].to_vec())
}

fn _read_message_reply_headers(context: &Context, msg_id: MsgId) -> Option<String> {
    match _block_on(msg_id.get_reply_headers(context)) {
        Ok(Some(headers)) => Some(headers),
        Ok(None) => {
            if let Some(original) = _read_original_mime_headers(context, msg_id) {
                return deltachat_core::message::retained_reply_headers(&original);
            }
            let queued: String = _block_on(context.sql().query_get_value(
                "SELECT mime FROM smtp WHERE msg_id=? ORDER BY rowid LIMIT 1",
                (msg_id,),
            ))
            .ok()??;
            deltachat_core::message::retained_reply_headers(queued.as_bytes())
        }
        Err(_) => None,
    }
}

fn _read_msg_rfc724_mid(context: &Context, msg_id: MsgId) -> Option<String> {
    let value: String =
        _block_on(context.sql().query_get_value(RFC724_MID_QUERY, (msg_id,))).ok()??;
    let sanitized = value.replace('\0', "").trim().to_string();
    if sanitized.is_empty() {
        return None;
    }
    Some(sanitized)
}

fn _read_msg_ids_by_rfc724_mid(context: &Context, msg_id: MsgId) -> Vec<u32> {
    _block_on(
        context
            .sql()
            .query_map_vec(RFC724_MID_MESSAGE_IDS_QUERY, (msg_id,), |row| {
                let msg_id: MsgId = row.get(0)?;
                Ok(msg_id.to_u32())
            }),
    )
    .unwrap_or_default()
}

fn _read_max_msg_id(context: &Context) -> u32 {
    let max_id: Option<i64> = _block_on(context.sql().query_get_value(MAX_MSG_ID_QUERY, ()))
        .ok()
        .flatten();
    max_id.unwrap_or_default().max(0) as u32
}

fn _read_msg_ids_after(context: &Context, after_id: u32, limit: u32) -> Result<Vec<u32>, String> {
    if limit == 0 {
        return Ok(Vec::new());
    }
    _block_on(context.sql().query_map_vec(
        MSG_IDS_AFTER_QUERY,
        (after_id, DC_CHAT_ID_LAST_SPECIAL.to_u32(), limit),
        |row| {
            let msg_id: MsgId = row.get(0)?;
            Ok(msg_id.to_u32())
        },
    ))
    .map_err(|err| err.to_string())
}

fn _read_msg_debug_info(context: &Context, msg_id: MsgId) -> String {
    let related_ids = _read_msg_ids_by_rfc724_mid(context, msg_id);
    let imap_match_count: i64 = _block_on(
        context
            .sql()
            .query_get_value(IMAP_MATCH_COUNT_QUERY, (msg_id,)),
    )
    .ok()
    .flatten()
    .unwrap_or_default();
    _block_on(
        context
            .sql()
            .query_row(MSG_DEBUG_INFO_QUERY, (msg_id,), |row| {
                let rfc724_mid: String = row.get(1)?;
                let server_folder: String = row.get(2)?;
                let mime_in_reply_to: Option<String> = row.get(19)?;
                let mime_references: Option<String> = row.get(20)?;
                Ok(json!({
                    "ok": true,
                    "id": row.get::<_, i64>(0)?,
                    "rfc724Mid": _debug_string_stats(&rfc724_mid),
                    "serverFolder": _debug_string_stats(&server_folder),
                    "serverUid": row.get::<_, i64>(3)?,
                    "chatId": row.get::<_, i64>(4)?,
                    "fromId": row.get::<_, i64>(5)?,
                    "toId": row.get::<_, i64>(6)?,
                    "timestamp": row.get::<_, i64>(7)?,
                    "type": row.get::<_, i64>(8)?,
                    "state": row.get::<_, i64>(9)?,
                    "msgrmsg": row.get::<_, i64>(10)?,
                    "bytes": row.get::<_, i64>(11)?,
                    "hidden": row.get::<_, i64>(12)?,
                    "downloadState": row.get::<_, i64>(13)?,
                    "mimeCompressed": row.get::<_, i64>(14)?,
                    "txtLength": row.get::<_, i64>(15)?,
                    "subjectLength": row.get::<_, i64>(16)?,
                    "paramLength": row.get::<_, i64>(17)?,
                    "mimeHeadersLength": row.get::<_, i64>(18)?,
                    "mimeInReplyTo": _debug_optional_string_stats(mime_in_reply_to.as_deref()),
                    "mimeReferences": _debug_optional_string_stats(mime_references.as_deref()),
                    "relatedByRfc724Mid": related_ids,
                    "imapMatchCount": imap_match_count,
                })
                .to_string())
            }),
    )
    .unwrap_or_else(|error| {
        json!({
            "ok": false,
            "id": msg_id.to_u32(),
            "error": error.to_string(),
        })
        .to_string()
    })
}

fn _read_msg_rfc822_body_json(context: &Context, msg_id: MsgId) -> String {
    let has_clean_body = _block_on(msg_id.get_subject_body_version(context)).ok() == Some(2);
    let stored = std::cell::LazyCell::new(|| {
        _block_on(deltachat_core::message::Message::load_from_db(
            context, msg_id,
        ))
        .ok()
    });
    let queued_mime = || {
        _block_on(context.sql().query_get_value::<String>(
            "SELECT mime FROM smtp WHERE msg_id=? ORDER BY rowid LIMIT 1",
            (msg_id,),
        ))
        .ok()
        .flatten()
        .map(String::into_bytes)
    };
    let has_local_file = |message: &deltachat_core::message::Message| {
        message.get_viewtype().has_file()
            && !message
                .get_filemime()
                .is_some_and(|mime| mime.trim().eq_ignore_ascii_case("message/rfc822"))
            && message.get_file(context).is_some_and(|path| path.is_file())
    };
    let mut caption_backup = None;
    let retained = _read_stored_mime(context, msg_id);
    for (raw_mime, is_retained) in retained.into_iter().map(|mime| (mime, true)).chain(
        std::iter::once_with(queued_mime)
            .flatten()
            .map(|mime| (mime, false)),
    ) {
        let plain_caption =
            raw_mime.strip_prefix(b"Content-Type: text/plain; charset=utf-8\r\n\r\n");
        let local_part =
            if is_retained && (plain_caption.is_some() || _is_standalone_html_part(&raw_mime)) {
                stored
                    .as_ref()
                    .filter(|m| m.get_from_id() == contact::ContactId::SELF)
            } else {
                None
            };
        if local_part.is_some_and(|m| m.get_viewtype().has_file() && m.quoted_text().is_some()) {
            if has_clean_body {
                caption_backup = plain_caption
                    .and_then(|bytes| std::str::from_utf8(bytes).ok())
                    .map(str::to_owned);
            }
            continue;
        }
        let body = _rfc822_body_json_from_raw_mime(&raw_mime);
        if let Ok(mut value) = serde_json::from_str::<serde_json::Value>(&body) {
            if value["reason"] == "attachments_only" && stored.as_ref().is_some_and(&has_local_file)
            {
                return json!({"ok":true,"plainText":"","htmlBody":null}).to_string();
            }
            if value["ok"] == true {
                if has_clean_body
                    && value["plainText"].is_null()
                    && value["plainSections"].is_null()
                {
                    if let Some(message) = local_part {
                        value["plainText"] = json!(message.get_text());
                    }
                }
                return value.to_string();
            }
        }
    }
    if let Some(message) = stored.as_ref() {
        let has_caption_backup = caption_backup.is_some();
        let text = caption_backup.unwrap_or_else(|| message.get_text());
        if !message.get_viewtype().has_file() && has_clean_body {
            return json!({"ok": true, "plainText": text,
                "htmlBody": null, "bodySeparationVersion": axichat_dc_subject_body_version()})
            .to_string();
        }
        let quote = message.quoted_text().filter(|text| !text.trim().is_empty());
        let needs_quote_order = quote.is_some() && !text.is_empty();
        if (text.is_empty() || has_clean_body)
            && has_local_file(message)
            && (has_caption_backup || !message.has_html())
            && !(quote.is_some() && message.has_protected_quote())
            && matches!(
                _block_on(context.sql().query_get_value::<bool>(
                    "SELECT download_state=0
                       AND (COALESCE(length(mime_headers),0)=0 OR (?3 AND timestamp_sent=0))
                       AND NOT EXISTS (SELECT 1 FROM smtp WHERE msg_id=?1 AND length(mime)>0)
                       AND (NOT ?2 OR msgrmsg=1)
                     FROM msgs WHERE id=?1",
                    (msg_id, needs_quote_order, has_caption_backup),
                )),
                Ok(Some(true))
            )
        {
            let mut body = json!({"ok": true, "plainText": text, "htmlBody": null});
            if let Some(quote) = quote {
                body["attachmentQuote"] = json!(quote);
            }
            return body.to_string();
        }
    }
    json!({"ok": false, "reason": "missing_mime"}).to_string()
}

#[no_mangle]
pub extern "C" fn axichat_dc_subject_body_version() -> u32 {
    7
}

fn _is_standalone_html_part(raw: &[u8]) -> bool {
    use mailparse::MailHeaderMap;
    let Ok((headers, _)) = mailparse::parse_headers(raw) else {
        return false;
    };
    headers.iter().all(|header| {
        let name = header.get_key_ref();
        name.eq_ignore_ascii_case("Content-Type")
            || name.eq_ignore_ascii_case("Content-Transfer-Encoding")
    }) && headers
        .get_first_value("Content-Type")
        .is_some_and(|value| mailparse::parse_content_type(&value).mimetype == "text/html")
}

fn _rfc822_body_json_from_raw_mime(raw_mime: &[u8]) -> String {
    use mailparse::MailHeaderMap;
    let mail = match parse_mail(&raw_mime) {
        Ok(mail) => mail,
        Err(error) => {
            return json!({
                "ok": false,
                "reason": "parse_failed",
                "error": error.to_string(),
            })
            .to_string();
        }
    };
    let mut body = _inline_body(&mail);
    if body.as_ref().is_none_or(|body| !body.has_content()) {
        if let Some(attached) = _attached_rfc822_body(&mail) {
            body = Some(attached);
        }
    }
    let Some(body) = body else {
        let reason = if _contains_only_attachments(&mail) {
            "attachments_only"
        } else {
            "missing_body"
        };
        return json!({"ok": false, "reason": reason}).to_string();
    };
    let plain = body.sections("plainText");
    let html = body.sections("htmlBody");
    let original_envelope = mail.headers.get_first_value("Message-ID").is_some()
        && mail.headers.get_first_value("From").is_some();
    if plain.len() > 1 || html.len() > 1 {
        let encode = |parts: Vec<&MimeText>| {
            parts
                .into_iter()
                .map(|part| json!({(part.key): part.text}))
                .collect::<Vec<_>>()
        };
        return json!({"ok": true, "bodySeparationVersion": axichat_dc_subject_body_version(),
            "originalEnvelope": original_envelope,
            "plainSections": encode(plain), "htmlSections": encode(html)})
        .to_string();
    }
    json!({"ok": true, "bodySeparationVersion": axichat_dc_subject_body_version(),
        "originalEnvelope": original_envelope,
        "plainText": plain.first().filter(|leaf| leaf.key == "plainText").map(|leaf| &leaf.text),
        "htmlBody": html.first().filter(|leaf| leaf.key == "htmlBody").map(|leaf| &leaf.text)
    })
    .to_string()
}

struct MimeText {
    key: &'static str,
    text: String,
}

enum InlineBody {
    Text(MimeText),
    Mixed(Vec<Self>),
    Alternative(Vec<Self>),
}

impl InlineBody {
    fn has_content(&self) -> bool {
        match self {
            Self::Text(value) => !value.text.is_empty(),
            Self::Mixed(parts) | Self::Alternative(parts) => parts.iter().any(Self::has_content),
        }
    }

    fn sections(&self, preferred: &str) -> Vec<&MimeText> {
        match self {
            Self::Text(value) => vec![value],
            Self::Mixed(parts) => parts
                .iter()
                .flat_map(|part| part.sections(preferred))
                .collect(),
            Self::Alternative(parts) => {
                let mut fallback = Vec::new();
                for part in parts.iter().rev() {
                    let selected = part.sections(preferred);
                    if selected
                        .iter()
                        .any(|leaf| leaf.key == preferred && !leaf.text.is_empty())
                    {
                        return selected;
                    }
                    if fallback.is_empty() {
                        fallback = selected;
                    }
                }
                fallback
            }
        }
    }
}

fn _has_mime_body(mail: &ParsedMail<'_>) -> bool {
    let headers = mail.get_headers();
    let bytes = headers.get_raw_bytes();
    bytes.ends_with(b"\n\n") || bytes.ends_with(b"\r\n\r\n") || bytes == b"\n" || bytes == b"\r\n"
}

fn _names_file(mail: &ParsedMail<'_>, disposition: &mailparse::ParsedContentDisposition) -> bool {
    mail.ctype.params.contains_key("name")
        || ["filename", "filename*", "name"]
            .iter()
            .any(|key| disposition.params.contains_key(*key))
}

fn _contains_only_attachments(mail: &ParsedMail<'_>) -> bool {
    if !_has_mime_body(mail) {
        return false;
    }
    let mime = &mail.ctype.mimetype;
    if mime.eq_ignore_ascii_case("multipart/mixed") {
        let Some(boundary) = mail.ctype.params.get("boundary") else {
            return false;
        };
        let closing = format!("--{boundary}--");
        return !mail.subparts.is_empty()
            && mail
                .raw_bytes
                .rsplit(|&b| b == b'\n')
                .any(|line| line.trim_ascii_end() == closing.as_bytes())
            && mail.subparts.iter().all(_contains_only_attachments);
    }
    let disposition = mail.get_content_disposition();
    !mime.to_ascii_lowercase().starts_with("multipart/")
        && !mime.eq_ignore_ascii_case("message/rfc822")
        && (disposition.disposition == DispositionType::Attachment
            || _names_file(mail, &disposition))
        && _decoded_mime_bytes(mail).is_ok_and(|bytes| !bytes.is_empty())
}

fn _inline_body(mail: &ParsedMail<'_>) -> Option<InlineBody> {
    if !_has_mime_body(mail) {
        return None;
    }
    let disposition = mail.get_content_disposition();
    if disposition.disposition == DispositionType::Attachment {
        return None;
    }
    let mime = mail.ctype.mimetype.to_ascii_lowercase();
    match mime.as_str() {
        "text/plain" | "text/html" => {
            if _names_file(mail, &disposition) {
                return None;
            }
            let key = if mime == "text/html" {
                "htmlBody"
            } else {
                "plainText"
            };
            Some(InlineBody::Text(MimeText {
                key,
                text: _clean_rfc822_body_part(mail.get_body().ok()?),
            }))
        }

        "multipart/related" => {
            use mailparse::MailHeaderMap;
            let root = match mail.ctype.params.get("start") {
                Some(start) => mail.subparts.iter().find(|part| {
                    part.headers.get_first_value("Content-ID").as_deref() == Some(start.as_str())
                }),
                None => mail.subparts.first(),
            };
            root.and_then(_inline_body)
        }
        "multipart/signed" | "multipart/report" => mail.subparts.first().and_then(_inline_body),
        "message/rfc822" => {
            let raw = _decoded_mime_bytes(mail).ok()?;
            _inline_body(&parse_mail(&raw).ok()?)
        }
        _ if mime.starts_with("multipart/") => {
            let children: Vec<_> = mail.subparts.iter().filter_map(_inline_body).collect();
            if children.is_empty() {
                return None;
            }
            Some(if mime == "multipart/alternative" {
                InlineBody::Alternative(children)
            } else {
                InlineBody::Mixed(children)
            })
        }
        _ => None,
    }
}

fn _decoded_mime_bytes<'a>(
    mail: &'a ParsedMail<'_>,
) -> Result<Cow<'a, [u8]>, mailparse::MailParseError> {
    use mailparse::body::Body;
    match mail.get_body_encoded() {
        Body::Base64(body) | Body::QuotedPrintable(body) => body.get_decoded().map(Cow::Owned),
        Body::SevenBit(body) | Body::EightBit(body) => Ok(Cow::Borrowed(body.get_raw())),
        Body::Binary(body) => Ok(Cow::Borrowed(body.get_raw())),
    }
}

fn _attached_rfc822_body(mail: &ParsedMail<'_>) -> Option<InlineBody> {
    let attached = mail.get_content_disposition().disposition == DispositionType::Attachment;
    if mail.ctype.mimetype.eq_ignore_ascii_case("message/rfc822") {
        let raw = _decoded_mime_bytes(mail).ok()?;
        let nested = parse_mail(&raw).ok()?;
        return if attached {
            _inline_body(&nested).filter(InlineBody::has_content)
        } else {
            _attached_rfc822_body(&nested)
        };
    }
    if attached {
        return None;
    }
    mail.subparts.iter().find_map(_attached_rfc822_body)
}

fn _clean_rfc822_body_part(value: String) -> String {
    value.replace('\0', "").trim().to_string()
}

fn _debug_optional_string_stats(value: Option<&str>) -> serde_json::Value {
    match value {
        Some(value) => _debug_string_stats(value),
        None => serde_json::Value::Null,
    }
}

fn _debug_string_stats(value: &str) -> serde_json::Value {
    let normalized = value.split_whitespace().collect::<Vec<_>>().join(" ");
    if normalized.is_empty() {
        return serde_json::Value::Null;
    }
    json!({
        "len": normalized.len(),
        "hash": _debug_fingerprint(&normalized),
    })
}

fn _debug_fingerprint(value: &str) -> String {
    let mut hash: u32 = 0x811c9dc5;
    for byte in value.as_bytes() {
        hash ^= u32::from(*byte);
        hash = hash.wrapping_mul(0x01000193);
    }
    format!("{hash:08x}")
}

fn _decompress_stored_mime(compressed: &[u8]) -> Option<Vec<u8>> {
    if compressed.is_empty() {
        return None;
    }
    let mut decompressor = DecompressorWriter::new(Vec::new(), BROTLI_BUFFER_SIZE);
    if decompressor.write_all(compressed).is_err() {
        return None;
    }
    if decompressor.flush().is_err() {
        return None;
    }
    let bytes = std::mem::take(decompressor.get_mut());
    if bytes.is_empty() {
        return None;
    }
    Some(bytes)
}

fn _headers_to_c_string(headers: &[u8]) -> *mut std::os::raw::c_char {
    let sanitized: Vec<u8> = headers
        .iter()
        .copied()
        .filter(|byte| *byte != NULL_BYTE)
        .collect();
    let decoded = String::from_utf8_lossy(&sanitized).to_string();
    _string_to_c(decoded)
}

fn _string_to_c(value: String) -> *mut c_char {
    let value = CString::new(value).unwrap_or_else(|_| CString::new("{}").unwrap());
    unsafe { libc::strdup(value.as_ptr()) }
}

unsafe fn _c_string_arg(value: *const c_char) -> Option<String> {
    if value.is_null() {
        return None;
    }
    Some(CStr::from_ptr(value).to_string_lossy().to_string())
}

fn _json_error(reason: &str) -> String {
    json!({
        "ok": false,
        "reason": reason,
    })
    .to_string()
}

fn _armor_block_count(armored: &str, marker: &str) -> usize {
    armored.match_indices(marker).count()
}

fn _key_user_ids(public_key: &SignedPublicKey) -> Vec<String> {
    public_key
        .details
        .users
        .iter()
        .filter_map(|user| String::from_utf8(user.id.id().to_vec()).ok())
        .collect()
}

fn _user_id_matches_address(user_id: &str, expected_addr: &str) -> bool {
    let expected = expected_addr.trim().to_ascii_lowercase();
    if expected.is_empty() {
        return false;
    }
    let normalized = user_id.trim().to_ascii_lowercase();
    if normalized == expected {
        return true;
    }
    let Some(start) = normalized.rfind('<') else {
        return false;
    };
    let Some(end) = normalized[start + 1..].find('>') else {
        return false;
    };
    normalized[start + 1..start + 1 + end].trim() == expected
}

fn _has_encryption_capability(public_key: &SignedPublicKey) -> bool {
    public_key.primary_key.algorithm().can_encrypt()
        || public_key
            .public_subkeys
            .iter()
            .any(|subkey| subkey.algorithm().can_encrypt())
}

fn _public_key_metadata_json(
    public_key: SignedPublicKey,
    expected_addr: &str,
    kind: &str,
    protected: bool,
) -> String {
    let user_ids = _key_user_ids(&public_key);
    let has_expected_address = user_ids
        .iter()
        .any(|user_id| _user_id_matches_address(user_id, expected_addr));
    let has_encryption_capability = _has_encryption_capability(&public_key);
    json!({
        "ok": true,
        "kind": kind,
        "protected": protected,
        "fingerprint": public_key.dc_fingerprint().hex(),
        "userIds": user_ids,
        "hasExpectedAddress": has_expected_address,
        "hasEncryptionCapability": has_encryption_capability,
    })
    .to_string()
}

fn _inspect_openpgp_key_json(armored: &str, expected_addr: &str, expected_kind: i32) -> String {
    let public_blocks = _armor_block_count(armored, PUBLIC_KEY_ARMOR_BEGIN);
    let private_blocks = _armor_block_count(armored, PRIVATE_KEY_ARMOR_BEGIN);
    match expected_kind {
        AXICHAT_OPENPGP_KEY_KIND_PUBLIC => {
            if private_blocks > 0 {
                return _json_error("wrong_key_kind");
            }
            if public_blocks != 1 {
                return if public_blocks == 0 {
                    _json_error("no_public_key")
                } else {
                    _json_error("ambiguous_key")
                };
            }
            match SignedPublicKey::from_asc(armored) {
                Ok(public_key) => {
                    _public_key_metadata_json(public_key, expected_addr, "public", false)
                }
                Err(_) => _json_error("invalid_key"),
            }
        }
        AXICHAT_OPENPGP_KEY_KIND_PRIVATE => {
            if public_blocks > 0 && private_blocks == 0 {
                return _json_error("wrong_key_kind");
            }
            if private_blocks != 1 {
                return if private_blocks == 0 {
                    _json_error("no_private_key")
                } else {
                    _json_error("ambiguous_key")
                };
            }
            match SignedSecretKey::from_asc(armored) {
                Ok(key) => _public_key_metadata_json(
                    key.to_public_key(),
                    expected_addr,
                    "private",
                    self_key::is_protected(&key),
                ),
                Err(_) => _json_error("invalid_key"),
            }
        }
        _ => _json_error("unsupported_key_kind"),
    }
}

fn _vcard_escape(value: &str) -> String {
    value
        .replace('\\', "\\\\")
        .replace('\r', "")
        .replace('\n', "\\n")
        .replace(';', "\\;")
        .replace(',', "\\,")
}

fn _contact_public_key_import_json(
    context: &Context,
    address: &str,
    display_name: &str,
    armored: &str,
) -> String {
    let metadata = _inspect_openpgp_key_json(armored, address, AXICHAT_OPENPGP_KEY_KIND_PUBLIC);
    let Ok(parsed_metadata) = serde_json::from_str::<serde_json::Value>(&metadata) else {
        return _json_error("invalid_key");
    };
    if !parsed_metadata
        .get("ok")
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false)
    {
        return metadata;
    }
    if !parsed_metadata
        .get("hasEncryptionCapability")
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false)
    {
        return _json_error("no_encryption_capability");
    }
    let public_key = match SignedPublicKey::from_asc(armored) {
        Ok(key) => key,
        Err(_) => return _json_error("invalid_key"),
    };
    let key_base64 = public_key.to_base64();
    let name = if display_name.trim().is_empty() {
        address
    } else {
        display_name.trim()
    };
    let vcard = format!(
        "BEGIN:VCARD\r\nVERSION:4.0\r\nFN:{}\r\nEMAIL:{}\r\nKEY:data:application/pgp-keys;base64\\,{}\r\nEND:VCARD\r\n",
        _vcard_escape(name),
        _vcard_escape(address),
        key_base64,
    );
    let import_result = _block_on(contact::import_vcard(context, &vcard));
    let contact_ids = match import_result {
        Ok(ids) => ids,
        Err(_) => return _json_error("import_failed"),
    };
    let Some(contact_id) = contact_ids.first().copied() else {
        return _json_error("import_failed");
    };
    let chat_id = match _block_on(ChatId::create_for_contact(context, contact_id)) {
        Ok(chat_id) => chat_id,
        Err(_) => return _json_error("import_failed"),
    };
    json!({
        "ok": true,
        "kind": "public",
        "fingerprint": public_key.dc_fingerprint().hex(),
        "userIds": _key_user_ids(&public_key),
        "hasExpectedAddress": parsed_metadata
            .get("hasExpectedAddress")
            .and_then(serde_json::Value::as_bool)
            .unwrap_or(false),
        "hasEncryptionCapability": true,
        "contactId": contact_id.to_u32(),
        "chatId": chat_id.to_u32(),
    })
    .to_string()
}

fn _normalized_match(left: &str, right: &str) -> bool {
    left.trim().eq_ignore_ascii_case(right.trim())
}

fn _contact_public_key_removal_json(
    context: &Context,
    address: &str,
    fingerprint: &str,
    contact_id: u32,
    chat_id: u32,
) -> String {
    if address.trim().is_empty() {
        return _json_error("missing_address");
    }
    if fingerprint.trim().is_empty() {
        return _json_error("missing_fingerprint");
    }
    if contact_id <= CONTACT_ID_LAST_SPECIAL {
        return _json_error("invalid_contact");
    }
    if chat_id <= DC_CHAT_ID_LAST_SPECIAL.to_u32() {
        return _json_error("invalid_chat");
    }

    let expected_fingerprint = fingerprint.trim().to_ascii_uppercase();
    _block_on(async move {
        let contact = match context
            .sql()
            .query_row_optional(
                "SELECT addr, fingerprint
                 FROM contacts
                 WHERE id=? AND id>?",
                (contact_id, CONTACT_ID_LAST_SPECIAL),
                |row| {
                    let addr: String = row.get(0)?;
                    let fingerprint: String = row.get(1)?;
                    Ok((addr, fingerprint))
                },
            )
            .await
        {
            Ok(contact) => contact,
            Err(_) => return _json_error("contact_lookup_failed"),
        };
        let Some((stored_address, stored_fingerprint)) = contact else {
            return _json_error("contact_not_found");
        };
        if stored_fingerprint.trim().is_empty() {
            return _json_error("contact_not_key_contact");
        }
        if !_normalized_match(&stored_address, address) {
            return _json_error("address_mismatch");
        }
        if !_normalized_match(&stored_fingerprint, &expected_fingerprint) {
            return _json_error("fingerprint_mismatch");
        }

        let chat_has_contact = match context
            .sql()
            .exists(
                "SELECT COUNT(*)
                 FROM chats_contacts
                 WHERE chat_id=? AND contact_id=?
                 AND add_timestamp>=remove_timestamp",
                (chat_id, contact_id),
            )
            .await
        {
            Ok(exists) => exists,
            Err(_) => return _json_error("chat_lookup_failed"),
        };
        if !chat_has_contact {
            return _json_error("chat_contact_mismatch");
        }

        let fallback_contact_id: Option<u32> = match context
            .sql()
            .query_get_value(
                "SELECT id
                 FROM contacts
                 WHERE addr=? COLLATE NOCASE
                 AND id>?
                 AND id<>?
                 AND origin>=?
                 AND fingerprint<>? COLLATE NOCASE
                 ORDER BY
                   (
                     SELECT COUNT(*)
                     FROM chats c
                     INNER JOIN chats_contacts cc
                     ON c.id=cc.chat_id
                     WHERE c.type=?
                     AND c.id>?
                     AND c.blocked=?
                     AND cc.contact_id=contacts.id
                     AND cc.add_timestamp>=cc.remove_timestamp
                   ) DESC,
                   last_seen DESC,
                   fingerprint DESC
                 LIMIT 1",
                (
                    address.trim(),
                    CONTACT_ID_LAST_SPECIAL,
                    contact_id,
                    Origin::IncomingReplyTo as u32,
                    expected_fingerprint.as_str(),
                    Chattype::Single,
                    DC_CHAT_ID_LAST_SPECIAL,
                    Blocked::Not,
                ),
            )
            .await
        {
            Ok(contact_id) => contact_id,
            Err(_) => return _json_error("fallback_lookup_failed"),
        };

        let mutation_result = if let Some(fallback_contact_id) = fallback_contact_id {
            let cleanup_fingerprint = expected_fingerprint.clone();
            let fallback_already_in_chat = match context
                .sql()
                .exists(
                    "SELECT COUNT(*)
                     FROM chats_contacts
                     WHERE chat_id=? AND contact_id=?",
                    (chat_id, fallback_contact_id),
                )
                .await
            {
                Ok(exists) => exists,
                Err(_) => return _json_error("fallback_chat_lookup_failed"),
            };
            context
                .sql()
                .transaction(move |transaction| {
                    if fallback_already_in_chat {
                        transaction.execute(
                            "UPDATE chats_contacts
                             SET add_timestamp=0, remove_timestamp=0
                             WHERE chat_id=? AND contact_id=?",
                            (chat_id, fallback_contact_id),
                        )?;
                        transaction.execute(
                            "DELETE FROM chats_contacts
                             WHERE chat_id=? AND contact_id=?",
                            (chat_id, contact_id),
                        )?;
                    } else {
                        transaction.execute(
                            "UPDATE chats_contacts
                             SET contact_id=?
                             WHERE chat_id=? AND contact_id=?",
                            (fallback_contact_id, chat_id, contact_id),
                        )?;
                    }
                    transaction.execute(
                        "UPDATE contacts
                         SET origin=?, fingerprint='', verifier=0
                         WHERE id=?",
                        (Origin::Hidden, contact_id),
                    )?;
                    transaction.execute(
                        "DELETE FROM public_keys
                         WHERE fingerprint=? COLLATE NOCASE
                         AND NOT EXISTS (
                           SELECT 1 FROM contacts WHERE fingerprint=? COLLATE NOCASE
                         )",
                        (cleanup_fingerprint.as_str(), cleanup_fingerprint.as_str()),
                    )?;
                    Ok(fallback_contact_id)
                })
                .await
        } else {
            let cleanup_fingerprint = expected_fingerprint.clone();
            context
                .sql()
                .transaction(move |transaction| {
                    transaction.execute(
                        "UPDATE contacts
                         SET fingerprint='', verifier=0
                         WHERE id=?",
                        (contact_id,),
                    )?;
                    transaction.execute(
                        "DELETE FROM public_keys
                         WHERE fingerprint=? COLLATE NOCASE
                         AND NOT EXISTS (
                           SELECT 1 FROM contacts WHERE fingerprint=? COLLATE NOCASE
                         )",
                        (cleanup_fingerprint.as_str(), cleanup_fingerprint.as_str()),
                    )?;
                    Ok(contact_id)
                })
                .await
        };

        let fallback_contact_id = match mutation_result {
            Ok(contact_id) => contact_id,
            Err(_) => return _json_error("update_failed"),
        };

        let pinned_key_still_active = match context
            .sql()
            .exists(
                "SELECT COUNT(*)
                 FROM chats_contacts cc
                 LEFT JOIN contacts c ON c.id=cc.contact_id
                 WHERE cc.chat_id=?
                 AND cc.add_timestamp>=cc.remove_timestamp
                 AND c.fingerprint=? COLLATE NOCASE",
                (chat_id, expected_fingerprint.as_str()),
            )
            .await
        {
            Ok(exists) => exists,
            Err(_) => return _json_error("verification_failed"),
        };
        if pinned_key_still_active {
            return _json_error("active_key_still_present");
        }

        let chat_has_active_contact = match context
            .sql()
            .exists(
                "SELECT COUNT(*)
                 FROM chats_contacts
                 WHERE chat_id=?
                 AND add_timestamp>=remove_timestamp",
                (chat_id,),
            )
            .await
        {
            Ok(exists) => exists,
            Err(_) => return _json_error("verification_failed"),
        };
        if !chat_has_active_contact {
            return _json_error("chat_without_active_contact");
        }

        context.emit_event(EventType::ContactsChanged(None));

        json!({
            "ok": true,
            "contactId": contact_id,
            "chatId": chat_id,
            "fallbackContactId": fallback_contact_id,
            "fingerprint": expected_fingerprint,
        })
        .to_string()
    })
}

#[no_mangle]
pub unsafe extern "C" fn dc_get_msg_mime_headers(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut std::os::raw::c_char {
    if context.is_null() {
        return ptr::null_mut();
    }
    let ctx = &*context;
    let headers = match _read_original_mime_headers(ctx, MsgId::new(msg_id)) {
        Some(headers) => headers,
        None => match _block_on(MsgId::new(msg_id).get_reply_headers(ctx)) {
            Ok(Some(headers)) => headers.into_bytes(),
            Ok(None) | Err(_) => return ptr::null_mut(),
        },
    };
    _headers_to_c_string(&headers)
}

fn mailbox_addresses(header: &mailparse::MailHeader<'_>) -> Option<Vec<String>> {
    let mut recipients = Vec::new();
    let mut parts = Vec::new();
    let mut part = Vec::new();
    let mut quoted = false;
    let mut escaped = false;
    let mut literal = false;
    let mut angle = false;
    let mut group = false;
    let mut comments = 0usize;
    for &ch in header.get_value_raw() {
        if escaped {
            if comments == 0 {
                part.push(ch);
            }
            escaped = false;
            continue;
        }
        if ch == b'\\' && (quoted || literal || comments > 0) {
            if comments == 0 {
                part.push(ch);
            }
            escaped = true;
            continue;
        }
        if comments > 0 {
            match ch {
                b'(' => comments += 1,
                b')' => comments -= 1,
                _ => {}
            }
            continue;
        }
        match ch {
            b'"' if !literal => quoted = !quoted,
            b'(' if !quoted && !literal => {
                comments = 1;
                part.push(b' ');
                continue;
            }
            b')' if !quoted && !literal => return None,
            b'[' if !quoted && !literal => literal = true,
            b']' if !quoted && literal => literal = false,
            b'<' if !quoted && !literal && !angle => angle = true,
            b'>' if !quoted && !literal && angle => angle = false,
            b':' if !quoted && !literal && !angle => {
                if group {
                    return None;
                }
                group = true;
            }
            b';' if !quoted && !literal && !angle => {
                if !group {
                    return None;
                }
                group = false;
            }
            b',' if !quoted && !literal && !angle && !group => {
                parts.push(std::mem::take(&mut part));
                continue;
            }
            _ => {}
        }
        part.push(ch);
    }
    if quoted || literal || angle || group || comments > 0 || escaped {
        return None;
    }
    parts.push(part);
    let mut found_address_or_group = false;
    for item in parts {
        if item.iter().all(u8::is_ascii_whitespace) {
            continue;
        }
        let mut raw = b"To: ".to_vec();
        raw.extend(item);
        raw.extend_from_slice(b"\r\n");
        let (item_header, _) = mailparse::parse_header(&raw).ok()?;
        for address in mailparse::addrparse_header(&item_header).ok()?.iter() {
            found_address_or_group = true;
            match address {
                mailparse::MailAddr::Single(address) => recipients.push(address.addr.clone()),
                mailparse::MailAddr::Group(group) => {
                    recipients.extend(group.addrs.iter().map(|address| address.addr.clone()));
                }
            }
        }
    }
    for address in &mut recipients {
        if let Some((local, domain)) = address.rsplit_once('@') {
            *address = format!(
                "{}@{}",
                local.trim_end_matches([' ', '\t']),
                domain.trim_start_matches([' ', '\t'])
            );
        }
    }
    found_address_or_group.then_some(recipients)
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_parse_mailbox_list(value: *const c_char) -> *mut c_char {
    let Some(value) = _c_string_arg(value) else {
        return ptr::null_mut();
    };
    if value.is_empty() || value.contains(['\r', '\n']) {
        return ptr::null_mut();
    }
    let raw = format!("To: {value}\r\n");
    let addresses = mailparse::parse_header(raw.as_bytes())
        .ok()
        .and_then(|(header, _)| mailbox_addresses(&header));
    match addresses {
        Some(addresses) => _string_to_c(json!(addresses).to_string()),
        None => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_original_recipients(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() {
        return ptr::null_mut();
    }
    let context = &*context;
    let id = MsgId::new(msg_id);
    let headers = match _block_on(id.get_reply_headers(context)) {
        Ok(Some(headers)) => headers.into_bytes(),
        Ok(None) => match _read_original_mime_headers(context, id)
            .and_then(|headers| deltachat_core::message::retained_reply_headers(&headers))
        {
            Some(headers) => headers.into_bytes(),
            None => return ptr::null_mut(),
        },
        Err(_) => return ptr::null_mut(),
    };
    let parsed = match mailparse::parse_headers(&headers) {
        Ok((headers, _)) => headers,
        Err(_) => return ptr::null_mut(),
    };
    let mut from_headers = parsed
        .iter()
        .filter(|header| header.get_key_ref().eq_ignore_ascii_case("from"));
    let from_header = match (from_headers.next(), from_headers.next()) {
        (Some(header), None) => Some(header),
        _ => None,
    };
    let authors = from_header.and_then(mailbox_addresses).unwrap_or_default();
    let sender = match authors.as_slice() {
        [author] => Some(author),
        _ => None,
    };
    let mut to = Vec::new();
    let mut cc = Vec::new();
    for header in &parsed {
        let recipients = match header.get_key().to_ascii_lowercase().as_str() {
            "to" => &mut to,
            "cc" => &mut cc,
            _ => continue,
        };
        match mailbox_addresses(header) {
            Some(addresses) => recipients.extend(addresses),
            None => return ptr::null_mut(),
        }
    }
    let mut envelope = json!({ "to": to, "cc": cc, "from": sender, "authors": authors });
    if let (Some(header), Some(sender)) = (from_header, sender) {
        if let Ok(parsed) = mailparse::addrparse_header(header) {
            if let [mailparse::MailAddr::Single(mailbox)] = parsed.as_slice() {
                if mailbox.addr.eq_ignore_ascii_case(sender) {
                    if let Some(name) = &mailbox.display_name {
                        let display_name = name.split_whitespace().collect::<Vec<_>>().join(" ");
                        if !display_name.is_empty() {
                            envelope["fromName"] = json!(display_name);
                        }
                    }
                }
            }
        }
    }
    _string_to_c(envelope.to_string())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_reply_headers(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() || msg_id <= deltachat_core::constants::DC_MSG_ID_LAST_SPECIAL {
        return ptr::null_mut();
    }
    match _read_message_reply_headers(&*context, MsgId::new(msg_id)) {
        Some(headers) => _headers_to_c_string(headers.as_bytes()),
        None => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_rfc724_mid(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() {
        return ptr::null_mut();
    }
    let ctx = &*context;
    match _read_msg_rfc724_mid(ctx, MsgId::new(msg_id)) {
        Some(rfc724_mid) => _string_to_c(rfc724_mid),
        None => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_address_block_states(
    context: *mut dc_context_t,
    address: *const c_char,
) -> *mut c_char {
    if context.is_null() || address.is_null() {
        return ptr::null_mut();
    }
    let Ok(address) = CStr::from_ptr(address).to_str() else {
        return ptr::null_mut();
    };
    let result = _block_on((&*context).sql().query_map_vec(
        "SELECT id, blocked FROM contacts WHERE addr = ? COLLATE NOCASE",
        (address,),
        |row| Ok((row.get::<_, contact::ContactId>(0)?, row.get::<_, bool>(1)?)),
    ));
    match result {
        Ok(rows) => {
            let states: Vec<_> = rows
                .into_iter()
                .filter(|(id, _)| !id.is_special())
                .map(|(id, blocked)| (id.to_u32(), blocked))
                .collect();
            _string_to_c(json!(states).to_string())
        }
        Err(_) => ptr::null_mut(),
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_ids_by_rfc724_mid(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() {
        return _string_to_c("[]".to_string());
    }
    let ctx = &*context;
    let ids = _read_msg_ids_by_rfc724_mid(ctx, MsgId::new(msg_id));
    _string_to_c(serde_json::to_string(&ids).unwrap_or_else(|_| "[]".to_string()))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_max_msg_id(context: *mut dc_context_t) -> u32 {
    if context.is_null() {
        return 0;
    }
    let ctx = &*context;
    _read_max_msg_id(ctx)
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_unread_messages(
    context: *mut dc_context_t,
    chat_id: u32,
) -> *mut c_char {
    read_unread_messages(context, chat_id, None)
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_unread_messages_from(
    context: *mut dc_context_t,
    sender: *const c_char,
) -> *mut c_char {
    let Some(sender) = _c_string_arg(sender).filter(|s| !s.trim().is_empty()) else {
        return _string_to_c(_json_error("missing sender"));
    };
    read_unread_messages(context, 0, Some(sender))
}

unsafe fn read_unread_messages(
    context: *mut dc_context_t,
    chat_id: u32,
    sender: Option<String>,
) -> *mut c_char {
    use deltachat_core::message::MessageState;
    if context.is_null() {
        return _string_to_c(json!({"ok": false, "reason": "missing context"}).to_string());
    }
    let ctx = &*context;
    let sender_predicate = if sender.is_some() {
        "a.addr = ?7 COLLATE NOCASE"
    } else {
        "?7 IS NULL"
    };
    let query = format!(
        "SELECT m.chat_id, m.id FROM msgs m
         JOIN chats c ON c.id=m.chat_id JOIN contacts a ON a.id=m.from_id
         WHERE m.state IN (?1,?2) AND m.hidden=0 AND m.chat_id>?3
         AND c.blocked!=?4 AND a.blocked=0 AND m.chat_id BETWEEN ?5 AND ?6
         AND {sender_predicate} ORDER BY m.timestamp, m.id"
    );
    let last_chat_id = if chat_id == 0 { u32::MAX } else { chat_id };
    let rows = _block_on(ctx.sql().query_map_vec(
        &query,
        (
            MessageState::InFresh,
            MessageState::InNoticed,
            DC_CHAT_ID_LAST_SPECIAL.to_u32(),
            Blocked::Yes,
            chat_id,
            last_chat_id,
            sender,
        ),
        |r| Ok((r.get::<_, u32>(0)?, r.get::<_, u32>(1)?)),
    ));
    let result = match rows {
        Ok(rows) => json!({"ok": true, "rows": rows}),
        Err(error) => json!({"ok": false, "reason": error.to_string()}),
    };
    _string_to_c(result.to_string())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_ids_after(
    context: *mut dc_context_t,
    after_id: u32,
    limit: u32,
) -> *mut c_char {
    if context.is_null() {
        return _string_to_c(json!({"ok": false, "reason": "missing context"}).to_string());
    }
    let ctx = &*context;
    let payload = match _read_msg_ids_after(ctx, after_id, limit) {
        Ok(ids) => json!({"ok": true, "ids": ids}),
        Err(reason) => json!({"ok": false, "reason": reason}),
    };
    _string_to_c(payload.to_string())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_debug_info(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() {
        return _string_to_c(_json_error("missing_context"));
    }
    let ctx = &*context;
    _string_to_c(_read_msg_debug_info(ctx, MsgId::new(msg_id)))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_msg_rfc822_body(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() || msg_id == 0 {
        return ptr::null_mut();
    }
    let ctx = &*(context as *mut Context);
    _string_to_c(_read_msg_rfc822_body_json(ctx, MsgId::new(msg_id)))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_provider_spam_state(
    context: *mut dc_context_t,
    msg_id: u32,
) -> *mut c_char {
    if context.is_null() || msg_id == 0 {
        return _string_to_c(_json_error("invalid_message"));
    }
    let ctx = &*(context as *mut Context);
    let result = _block_on(ctx.provider_spam_state(MsgId::new(msg_id)));
    let payload = match result {
        Ok(state) => {
            json!({"ok": true, "spam": state.spam, "pending_spam": state.pending_spam, "move_failed": state.move_failed, "can_move": state.can_move})
        }
        Err(_) => json!({"ok": false, "reason": "provider_spam_unavailable"}),
    };
    _string_to_c(payload.to_string())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_get_provider_spam_states(
    context: *mut dc_context_t,
    after_msg_id: u32,
    limit: u32,
) -> *mut c_char {
    if context.is_null() || !(1..=500).contains(&limit) {
        return _string_to_c(_json_error("invalid_provider_spam_page"));
    }
    let ctx = &*(context as *mut Context);
    let result = _block_on(ctx.provider_spam_states(after_msg_id, limit));
    let payload = match result {
        Ok(states) => {
            let states: Vec<_> = states.into_iter().map(|(message_id, state)| {
                json!({"message_id": message_id, "spam": state.spam, "pending_spam": state.pending_spam, "move_failed": state.move_failed, "can_move": state.can_move})
            }).collect();
            json!({"ok": true, "states": states})
        }
        Err(_) => json!({"ok": false, "reason": "provider_spam_unavailable"}),
    };
    _string_to_c(payload.to_string())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_queue_provider_spam_move(
    context: *mut dc_context_t,
    msg_id: u32,
    spam: i32,
) -> i32 {
    if context.is_null() || msg_id == 0 || !matches!(spam, 0 | 1) {
        return 0;
    }
    let ctx = &*(context as *mut Context);
    i32::from(_block_on(ctx.queue_provider_spam_move(MsgId::new(msg_id), spam == 1)).is_ok())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_inspect_openpgp_key(
    armored: *const c_char,
    expected_addr: *const c_char,
    expected_kind: i32,
) -> *mut c_char {
    let Some(armored) = _c_string_arg(armored) else {
        return _string_to_c(_json_error("missing_key"));
    };
    let expected_addr = _c_string_arg(expected_addr).unwrap_or_default();
    _string_to_c(_inspect_openpgp_key_json(
        &armored,
        &expected_addr,
        expected_kind,
    ))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_import_contact_public_key(
    context: *mut dc_context_t,
    address: *const c_char,
    display_name: *const c_char,
    armored_public_key: *const c_char,
) -> *mut c_char {
    if context.is_null() {
        return _string_to_c(_json_error("missing_context"));
    }
    let Some(address) = _c_string_arg(address) else {
        return _string_to_c(_json_error("missing_address"));
    };
    let display_name = _c_string_arg(display_name).unwrap_or_default();
    let Some(armored_public_key) = _c_string_arg(armored_public_key) else {
        return _string_to_c(_json_error("missing_key"));
    };
    let ctx = &*context;
    _string_to_c(_contact_public_key_import_json(
        ctx,
        &address,
        &display_name,
        &armored_public_key,
    ))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_remove_contact_public_key(
    context: *mut dc_context_t,
    address: *const c_char,
    fingerprint: *const c_char,
    contact_id: u32,
    chat_id: u32,
) -> *mut c_char {
    if context.is_null() {
        return _string_to_c(_json_error("missing_context"));
    }
    let Some(address) = _c_string_arg(address) else {
        return _string_to_c(_json_error("missing_address"));
    };
    let Some(fingerprint) = _c_string_arg(fingerprint) else {
        return _string_to_c(_json_error("missing_fingerprint"));
    };
    let ctx = &*context;
    _string_to_c(_contact_public_key_removal_json(
        ctx,
        &address,
        &fingerprint,
        contact_id,
        chat_id,
    ))
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_accounts_background_fetch(
    accounts: *mut dc_accounts_t,
    timeout_seconds: u64,
) -> i32 {
    if accounts.is_null() || timeout_seconds <= 2 {
        eprintln!("ignoring careless call to axichat_dc_accounts_background_fetch()");
        return 0;
    }

    let accounts_key = accounts as usize;
    let Some(stop_signal) = _register_active_background_fetch(accounts_key) else {
        return 0;
    };
    let _active_fetch = _ActiveBackgroundFetchGuard {
        accounts: accounts_key,
    };

    {
        let accounts = &*accounts;
        let background_fetch = mail_tls::fetch_accounts(accounts, Duration::from_secs(timeout_seconds));
        _block_on(async {
            tokio::select! {
                result = background_fetch => i32::from(result),
                _ = stop_signal.notified() => 0,
            }
        })
    }
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_accounts_stop_background_fetch(
    accounts: *mut dc_accounts_t,
) -> i32 {
    if accounts.is_null() {
        eprintln!("ignoring careless call to axichat_dc_accounts_stop_background_fetch()");
        return 0;
    }
    if _stop_active_background_fetch(accounts as usize) {
        return 1;
    }
    0
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_context_background_fetch(
    context: *mut dc_context_t,
    timeout_seconds: u64,
) -> i32 {
    if context.is_null() || timeout_seconds <= 2 {
        eprintln!("ignoring careless call to axichat_dc_context_background_fetch()");
        return 0;
    }

    let context_key = context as usize;
    let Some(stop_signal) = _register_active_context_background_fetch(context_key) else {
        return 0;
    };
    let _active_fetch = _ActiveContextBackgroundFetchGuard {
        context: context_key,
    };

    let context = &*context;
    _block_on(async {
        tokio::select! {
            result = mail_tls::fetch(context) => i32::from(result),
            _ = tokio::time::sleep(Duration::from_secs(timeout_seconds)) => 0,
            _ = stop_signal.notified() => 0,
        }
    })
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_context_stop_background_fetch(
    context: *mut dc_context_t,
) -> i32 {
    if context.is_null() {
        eprintln!("ignoring careless call to axichat_dc_context_stop_background_fetch()");
        return 0;
    }
    if _stop_active_context_background_fetch(context as usize) {
        return 1;
    }
    0
}

#[cfg(test)]
mod tests {
    use super::*;
    use deltachat_core::context::ContextBuilder;
    use serde_json::Value;
    use std::path::PathBuf;

    #[test]
    fn nested_rfc822_body_preserves_transfer_decoding_and_borrows_unencoded_data() {
        for (encoding, body, borrowed) in [
            (
                "7bit",
                "Content-Type: text/plain\r\n\r\ncomplete body",
                true,
            ),
            ("8bit", "Content-Type: text/plain\n\ncomplete body", true),
            ("binary", "complete body", true),
            ("base64", "Y29tcGxldGUgYm9keQ==", false),
            ("quoted-printable", "complete=20body", false),
        ] {
            let raw = format!(
                "Content-Type: message/rfc822\r\nContent-Transfer-Encoding: {encoding}\r\n\r\n{body}"
            );
            let mail = parse_mail(raw.as_bytes()).unwrap();
            let actual = _decoded_mime_bytes(&mail).unwrap();
            assert_eq!(actual.as_ref(), mail.get_body_raw().unwrap());
            assert_eq!(matches!(actual, Cow::Borrowed(_)), borrowed);
        }
    }

    fn event_wait(events: &deltachat_core::Events) -> axichat_dc_event_wait_t {
        axichat_dc_event_wait_t {
            emitter: Box::new(events.get_emitter()),
            cancelled: AtomicBool::new(false),
            cancellation: Notify::new(),
        }
    }

    #[test]
    fn event_wait_cancellation_before_wait_is_latched() {
        let events = deltachat_core::Events::new();
        let wait = event_wait(&events);
        wait.cancel();
        assert!(_block_on(wait.recv()).is_none());
        assert!(_block_on(wait.recv()).is_none());
    }

    #[test]
    fn event_wait_cancellation_interrupts_blocked_wait() {
        let events = deltachat_core::Events::new();
        let wait = event_wait(&events);
        std::thread::scope(|scope| {
            let (send, receive) = std::sync::mpsc::channel();
            let waiting = &wait;
            scope.spawn(move || send.send(_block_on(waiting.recv()).is_none()).unwrap());
            assert!(receive.recv_timeout(Duration::from_millis(25)).is_err());
            wait.cancel();
            assert!(receive.recv_timeout(Duration::from_secs(2)).unwrap());
        });
    }

    #[test]
    fn event_wait_preserves_order_and_account_identity() {
        let events = deltachat_core::Events::new();
        let wait = event_wait(&events);
        for id in [17, 3, 29] {
            events.emit(deltachat_core::Event {
                id,
                typ: EventType::Info("test".to_string()),
            });
        }
        for id in [17, 3, 29] {
            assert_eq!(_block_on(wait.recv()).unwrap().id, id);
        }
        drop(events);
        assert!(_block_on(wait.recv()).is_none());
    }

    #[test]
    fn event_wait_cancellation_wins_over_queued_events() {
        let events = deltachat_core::Events::new();
        let wait = event_wait(&events);
        events.emit(deltachat_core::Event {
            id: 17,
            typ: EventType::Info("queued".to_string()),
        });
        wait.cancel();
        assert!(_block_on(wait.recv()).is_none());
    }

    fn unique_accounts_key() -> usize {
        static NEXT_KEY: LazyLock<Mutex<usize>> = LazyLock::new(|| Mutex::new(1000));
        let mut key = NEXT_KEY.lock().expect("test key registry poisoned");
        *key += 1;
        *key
    }

    fn unique_db_path(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!(
            "axichat-delta-ffi-{name}-{}-{}",
            std::process::id(),
            unique_accounts_key()
        ));
        std::fs::create_dir_all(&dir).expect("create test database directory");
        dir.join("db.sqlite")
    }

    #[tokio::test(flavor = "multi_thread", worker_threads = 2)]
    async fn bundled_sqlcipher_has_keyed_connection_shutdown_guard() -> anyhow::Result<()> {
        let path = unique_db_path("sqlcipher-shutdown");
        let ctx = ContextBuilder::new(path.clone())
            .with_password("fixture-passphrase".into())
            .open()
            .await?;
        let version = ctx
            .sql()
            .query_get_value::<String>("PRAGMA cipher_version", ())
            .await?
            .expect("SQLCipher must be enabled");
        drop(ctx);
        std::fs::remove_dir_all(path.parent().unwrap())?;
        let mut parts = version.split('.');
        let major = parts.next().unwrap().parse::<u32>()?;
        let minor = parts.next().unwrap().parse::<u32>()?;
        assert!(
            (major, minor) >= (4, 21),
            "SQLCipher {version} predates the keyed connection shutdown guard"
        );
        Ok(())
    }

    #[tokio::test(flavor = "multi_thread", worker_threads = 2)]
    async fn restored_mail_tls_preserves_accounts_and_upgrades_every_candidate(
    ) -> anyhow::Result<()> {
        let path = unique_db_path("mail-tls");
        let ctx = ContextBuilder::new(path.clone()).open().await?;
        let mut initial = json!({
            "addr":"alice@example.org","provider_id":"test","oauth2":true,
            "imap_user":"test", "imap_password":"synthetic secret",
            "smtp_user":"test", "smtp_password":"another synthetic secret",
            "imap":[
                {"connection":{"security":"Tls","host":"imap.example.org","port":993},"user":"test"},
                {"connection":{"security":"Plain","host":"imap.example.org","port":143},"user":"user"}
            ],
            "smtp":[
                {"connection":{"security":"Starttls","host":"smtp.example.org","port":587},"user":"user"},
                {"connection":{"security":"Plain","host":"smtp.example.org","port":2525},"user":"test"}
            ]
        });
        let mut expected = initial.clone();
        expected["certificate_checks"] = json!("Strict");
        expected["imap"][1]["connection"]["security"] = json!("Starttls");
        expected["smtp"][1]["connection"]["security"] = json!("Starttls");
        for preference in [
            "OldAutomatic",
            "Automatic",
            "AcceptInvalidCertificates",
            "AcceptInvalidCertificates2",
            "Strict",
        ] {
            initial["certificate_checks"] = json!(preference);
            ctx.sql().execute(
                "INSERT OR REPLACE INTO transports (addr,entered_param,configured_param) VALUES ('alice@example.org','original',?)",
                (initial.to_string(),),
            ).await?;
            assert!(mail_tls::ready(&ctx).await);
            let (entered, actual) = ctx
                .sql()
                .query_row(
                    "SELECT entered_param,configured_param FROM transports",
                    (),
                    |row| Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?)),
                )
                .await?;
            assert_eq!(entered, "original");
            assert_eq!(serde_json::from_str::<Value>(&actual)?, expected);
        }
        ctx.sql().execute("CREATE TRIGGER deny_updates BEFORE UPDATE ON transports BEGIN SELECT RAISE(ABORT, 'unexpected write'); END",()).await?;
        drop(ctx);
        let ctx = ContextBuilder::new(path.clone()).open().await?;
        assert!(mail_tls::ready(&ctx).await);
        drop(ctx);
        std::fs::remove_dir_all(path.parent().unwrap())?;
        Ok(())
    }

    #[test]
    fn mail_configuration_returns_errors_and_releases_canceled_operations() -> anyhow::Result<()> {
        let path = unique_db_path("mail-configure-worker");
        let mut context = _block_on(ContextBuilder::new(path.clone()).open())?;
        _block_on(context.set_config(deltachat_core::config::Config::MailSecurity, Some("3")))?;
        for canceled in [true, false] {
            let id = unsafe { axichat_dc_context_prepare_operation(&mut context, 2, 0) };
            assert_ne!(id, 0);
            if canceled {
                _NATIVE_OPERATIONS.lock().unwrap().active[&id]
                    .stopped
                    .store(true, Ordering::Release);
            }
            let reply = axichat_dc_run_operation(id);
            let message = unsafe { _c_string_arg(reply) }.unwrap();
            unsafe { dc_str_unref(reply) };
            assert_eq!(message, if canceled { "Canceled" } else { mail_tls::ERROR });
            let registry = _NATIVE_OPERATIONS.lock().unwrap();
            assert!(!registry.active.contains_key(&id));
            assert!(!registry.pending.contains_key(&id));
        }
        drop(context);
        std::fs::remove_dir_all(path.parent().unwrap())?;
        Ok(())
    }

    #[tokio::test(flavor = "multi_thread", worker_threads = 2)]
    async fn mail_tls_retries_only_failed_open_mailboxes() -> anyhow::Result<()> {
        let path = unique_db_path("mail-tls-retry");
        let mut accounts = Accounts::new(path.clone(), true).await?;
        let failed_id = accounts.add_account().await?;
        let failed = accounts.get_account(failed_id).unwrap();
        accounts.add_closed_account().await?;
        let login = json!({"certificate_checks":"Automatic","imap":[],"smtp":[]}).to_string();
        let insert = "INSERT INTO transports (addr,entered_param,configured_param)
                      VALUES ('test@example.org','original',?)";
        failed.sql().execute(insert, (&login,)).await?;
        failed.sql().execute(
            "CREATE TRIGGER fail_upgrade BEFORE UPDATE ON transports
             BEGIN SELECT RAISE(ABORT, 'transient error'); END",
            (),
        ).await?;
        assert_eq!(mail_tls::start_accounts(&accounts).await, Err(mail_tls::ERROR));

        let healthy_id = accounts.add_account().await?;
        let healthy = accounts.get_account(healthy_id).unwrap();
        assert_eq!(mail_tls::start_accounts(&accounts).await, Ok(vec![failed_id]));
        assert!(!mail_tls::retry_account(&accounts, failed_id).await);
        failed.sql().execute("DROP TRIGGER fail_upgrade", ()).await?;
        healthy.sql().execute(insert, (&login,)).await?;
        assert!(mail_tls::retry_account(&accounts, failed_id).await);
        for (ctx, expected) in [(&failed, "Strict"), (&healthy, "Automatic")] {
            let checks: String = ctx.sql().query_row(
                "SELECT json_extract(configured_param, '$.certificate_checks') FROM transports",
                (),
                |row| row.get(0),
            ).await?;
            assert_eq!(checks, expected);
        }
        drop(failed);
        accounts.remove_account(failed_id).await?;
        assert!(mail_tls::retry_account(&accounts, failed_id).await);
        drop(healthy);
        drop(accounts);
        std::fs::remove_dir_all(path.parent().unwrap())?;
        Ok(())
    }

    #[tokio::test(flavor = "multi_thread", worker_threads = 2)]
    async fn mail_tls_rejects_plain_setup_and_rolls_back_failed_repairs() -> anyhow::Result<()> {
        use deltachat_core::config::Config;
        let path = unique_db_path("mail-tls-rollback");
        let ctx = ContextBuilder::new(path.clone()).open().await?;
        for (imap, smtp) in [("3", "1"), ("2", "3"), ("0", "0")] {
            ctx.set_config(Config::MailSecurity, Some(imap)).await?;
            ctx.set_config(Config::SendSecurity, Some(smtp)).await?;
            assert_eq!(
                mail_tls::configure(&ctx).await.unwrap_err().to_string(),
                mail_tls::ERROR
            );
        }
        let original = json!({"certificate_checks":"OldAutomatic","imap":[],
            "smtp":[{"connection":{"security":"Plain"}}]})
        .to_string();
        ctx.sql().execute(
            "INSERT INTO transports (addr,entered_param,configured_param) VALUES ('alice@example.org','original',?)",
            (&original,),
        ).await?;
        ctx.sql().execute("CREATE TRIGGER fail_upgrade BEFORE UPDATE ON transports WHEN NEW.configured_param LIKE '%Starttls%' BEGIN SELECT RAISE(ABORT, 'test'); END",()).await?;
        assert!(!mail_tls::ready(&ctx).await);
        assert!(!mail_tls::fetch(&ctx).await);
        assert_eq!(
            ctx.sql()
                .query_row("SELECT configured_param FROM transports", (), |row| row
                    .get::<_, String>(
                    0
                ))
                .await?,
            original
        );
        ctx.sql()
            .execute("UPDATE transports SET configured_param='{}'", ())
            .await?;
        assert!(!mail_tls::ready(&ctx).await);
        drop(ctx);
        std::fs::remove_dir_all(path.parent().unwrap())?;
        Ok(())
    }

    #[test]
    fn self_key_protected_round_trip() {
        use deltachat_core::config::Config;
        const ADDRESS: &str = "fixture@example.org";
        const PASSWORD: &str = "  pássphrase for the test 🔏  ";
        let run = |ctx: &Context,
                   owner: &str,
                   password: &str,
                   import: Option<(&str, &str)>,
                   create: bool| {
            let owner = CString::new(owner).unwrap();
            let password = CString::new(password).unwrap();
            let data = import.map(|(a, f)| (CString::new(a).unwrap(), CString::new(f).unwrap()));
            let id = unsafe {
                self_key::axichat_dc_prepare_self_key(
                    ctx as *const Context as *mut Context,
                    owner.as_ptr(),
                    password.as_ptr(),
                    data.as_ref().map_or(ptr::null(), |d| d.0.as_ptr()),
                    data.as_ref().map_or(ptr::null(), |d| d.1.as_ptr()),
                    i32::from(create),
                )
            };
            if id == 0 {
                return Value::Null;
            }
            unsafe {
                let out = axichat_dc_run_operation(id);
                let value: Value = serde_json::from_slice(CStr::from_ptr(out).to_bytes()).unwrap();
                dc_str_unref(out);
                value
            }
        };
        let path = unique_db_path("self-key");
        let open = |name: &str| {
            _block_on(async {
                let ctx = ContextBuilder::new(path.with_file_name(name))
                    .open()
                    .await
                    .unwrap();
                ctx.set_config(Config::ConfiguredAddr, Some(ADDRESS))
                    .await
                    .unwrap();
                ctx
            })
        };
        let source = open("source");
        let target = open("target");
        assert!(run(&source, ADDRESS, "", None, true).is_null());
        assert_eq!(
            run(&source, "other@example.org", PASSWORD, None, true)["reason"],
            "account_unavailable"
        );
        assert_eq!(
            run(&source, ADDRESS, PASSWORD, None, false)["reason"],
            "missing_key"
        );
        let result = run(&source, ADDRESS, PASSWORD, None, true);
        let armored = result["armored"].as_str().expect("protected key");
        let metadata: Value = serde_json::from_str(&_inspect_openpgp_key_json(
            armored,
            ADDRESS,
            AXICHAT_OPENPGP_KEY_KIND_PRIVATE,
        ))
        .unwrap();
        assert_eq!(metadata["protected"], true);
        let locked = SignedSecretKey::from_asc(armored).unwrap();
        assert!(locked.primary_key.secret_params().is_encrypted());
        assert!(!locked.secret_subkeys.is_empty());
        assert!(locked
            .secret_subkeys
            .iter()
            .all(|s| s.key.secret_params().is_encrypted()));
        let fp = locked.dc_fingerprint().hex();
        let import = Some((armored, fp.as_str()));
        let mut incomplete = locked.clone();
        let public_only = incomplete.secret_subkeys.remove(0).signed_public_key();
        incomplete.public_subkeys.push(public_only);
        let incomplete_armor = incomplete.to_asc(None);
        assert_eq!(
            run(
                &target,
                ADDRESS,
                PASSWORD,
                Some((&incomplete_armor, &fp)),
                false
            )["reason"],
            "invalid_key"
        );
        assert_eq!(
            run(&target, ADDRESS, PASSWORD, Some((armored, "bad")), false)["reason"],
            "invalid_key"
        );
        assert_eq!(
            run(&target, ADDRESS, "wrong", import, false)["reason"],
            "unlock_failed"
        );
        assert_eq!(
            run(&target, ADDRESS, PASSWORD, None, false)["reason"],
            "missing_key"
        );
        assert_eq!(run(&target, ADDRESS, PASSWORD, import, false)["ok"], true);
        assert_eq!(
            run(&target, ADDRESS, PASSWORD, import, false)["reason"],
            "import_failed"
        );
        let backup = run(&target, ADDRESS, "another password", None, false);
        let copy = SignedSecretKey::from_asc(backup["armored"].as_str().unwrap()).unwrap();
        assert_eq!(copy.dc_fingerprint().hex(), fp);
        let legacy = open("legacy");
        let mut plain = locked;
        let password = pgp::types::Password::from(PASSWORD);
        plain.primary_key.remove_password(&password).unwrap();
        for subkey in &mut plain.secret_subkeys {
            subkey.key.remove_password(&password).unwrap();
        }
        assert_eq!(
            run(
                &legacy,
                ADDRESS,
                "",
                Some((&plain.to_asc(None), &fp)),
                false
            )["ok"],
            true
        );
        drop((source, target, legacy));
        std::fs::remove_dir_all(path.parent().unwrap()).unwrap();
    }

    fn decode_rfc822_body_json(raw: String) -> Value {
        serde_json::from_str(&raw).expect("valid RFC822 body JSON")
    }

    fn receive_reply_fixture(
        name: &str,
        account: &str,
        raw: &[u8],
    ) -> (Context, Vec<MsgId>, PathBuf) {
        let db_path = unique_db_path(name);
        let db_dir = db_path.parent().unwrap().to_path_buf();
        let (context, msg_ids) = _block_on(async {
            let context = ContextBuilder::new(db_path).open().await.unwrap();
            context
                .set_config(deltachat_core::config::Config::Addr, Some(account))
                .await
                .unwrap();
            context
                .set_config(
                    deltachat_core::config::Config::ConfiguredAddr,
                    Some(account),
                )
                .await
                .unwrap();
            context
                .set_config(deltachat_core::config::Config::ShowEmails, Some("2"))
                .await
                .unwrap();
            let received = deltachat_core::receive_imf::receive_imf(&context, raw, false)
                .await
                .unwrap()
                .unwrap();
            (context, received.msg_ids)
        });
        (context, msg_ids, db_dir)
    }

    #[tokio::test(flavor = "multi_thread", worker_threads = 2)]
    async fn explicit_self_attachment_is_queued_once_regardless_of_bcc_self(
    ) -> Result<(), Box<dyn std::error::Error>> {
        use deltachat_core::chat::{forward_msgs, resend_msgs, send_msg};
        use deltachat_core::config::Config;
        use deltachat_core::contact::{Contact, ContactId};
        use deltachat_core::message::{Message, MessageState, Viewtype};

        let address = "owner@example.org";
        let peer = "recipient@example.org";
        let db_path = unique_db_path("explicit-self-attachment");
        let directory = db_path.parent().unwrap().to_owned();
        let context = ContextBuilder::new(db_path).open().await?;
        context.set_config(Config::Addr, Some(address)).await?;
        context
            .set_config(Config::ConfiguredAddr, Some(address))
            .await?;
        context
            .set_config(Config::DeleteServerAfter, Some("0"))
            .await?;
        let self_chat = ChatId::create_for_contact(&context, ContactId::SELF).await?;
        let contact = Contact::create(&context, "", peer).await?;
        let peer_chat = ChatId::create_for_contact(&context, contact).await?;
        let path = directory.join("forwarded.txt");
        std::fs::write(&path, b"forwarded attachment")?;

        context.set_config_bool(Config::BccSelf, false).await?;
        let mut local = Message::new_text("local note".to_owned());
        let local_id = send_msg(&context, self_chat, &mut local).await?;
        assert_eq!(
            context
                .sql()
                .count("SELECT COUNT(*) FROM smtp WHERE msg_id=?", (local_id,))
                .await?,
            0
        );

        forward_msgs(&context, &[local_id], self_chat).await?;
        resend_msgs(&context, &[local_id]).await?;
        let copies = context
            .sql()
            .query_map_vec("SELECT recipients FROM smtp", (), |row| {
                row.get::<_, String>(0)
            })
            .await?;
        assert_eq!(copies, [address, address]);

        for (chat_id, bcc_self, envelope) in [
            (self_chat, false, address.to_owned()),
            (peer_chat, false, peer.to_owned()),
            (self_chat, true, address.to_owned()),
            (peer_chat, true, format!("{peer} {address}")),
        ] {
            context.set_config_bool(Config::BccSelf, bcc_self).await?;
            let id = tokio::task::block_in_place(|| {
                let mut context = context.clone();
                let file = CString::new(path.to_str().unwrap()).unwrap();
                unsafe {
                    let message = dc_msg_new(&mut context, Viewtype::File as i32);
                    assert!(!message.is_null());
                    dc_msg_set_file_and_deduplicate(
                        message,
                        file.as_ptr(),
                        ptr::null(),
                        ptr::null(),
                    );
                    let id = dc_send_msg(&mut context, chat_id.to_u32(), message);
                    dc_msg_unref(message);
                    assert_ne!(id, 0);
                    MsgId::new(id)
                }
            });
            let recipients = context
                .sql()
                .query_map_vec("SELECT recipients FROM smtp WHERE msg_id=?", (id,), |row| {
                    row.get::<_, String>(0)
                })
                .await?;
            assert_eq!(recipients, [envelope]);
            assert_eq!(id.get_state(&context).await?, MessageState::OutPending);
        }
        drop(context);
        std::fs::remove_dir_all(directory)?;
        Ok(())
    }

    #[test]
    fn unread_snapshot_includes_noticed_mail_and_respects_chat_scope() {
        use deltachat_core::message::MessageState;
        let (context, ids, dir) = receive_reply_fixture(
            "noticed-unread", "owner@example.org",
            b"From: sender@example.org\r\nTo: owner@example.org\r\nMessage-ID: <noticed@example.org>\r\nSubject: Test\r\n\r\nTest",
        );
        let id = ids[0].to_u32();
        let chat: u32 = _block_on(
            context
                .sql()
                .query_get_value("SELECT chat_id FROM msgs WHERE id=?1", (id,)),
        )
        .unwrap()
        .unwrap();
        let read = |scope| {
            let raw = unsafe {
                axichat_dc_get_unread_messages((&context as *const Context).cast_mut(), scope)
            };
            let result: Value =
                serde_json::from_str(unsafe { CStr::from_ptr(raw) }.to_str().unwrap()).unwrap();
            unsafe {
                dc_str_unref(raw);
            }
            assert_eq!(result["ok"], true);
            result["rows"].clone()
        };
        for state in [
            MessageState::InFresh,
            MessageState::InNoticed,
            MessageState::InSeen,
        ] {
            _block_on(
                context
                    .sql()
                    .execute("UPDATE msgs SET state=? WHERE id=?", (state, id)),
            )
            .unwrap();
            let expected = if state == MessageState::InSeen {
                json!([])
            } else {
                json!([[chat, id]])
            };
            assert_eq!(read(0), expected);
            assert_eq!(read(chat), expected);
            assert_eq!(read(chat + 1), json!([]));
        }
        drop(context);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn opening_unread_matches_the_author_across_direct_and_cc_mail() {
        let (context, direct, dir) = receive_reply_fixture("sender-unread", "owner@example.org",
            b"From: alice@example.org\r\nTo: owner@example.org\r\nSubject: Direct\r\nMessage-ID: <direct@example.org>\r\n\r\nDirect");
        let receive = |raw: &[u8]| {
            _block_on(deltachat_core::receive_imf::receive_imf(
                &context, raw, false,
            ))
            .unwrap()
            .unwrap()
            .msg_ids[0]
                .to_u32()
        };
        let cc = receive(b"From: alice@example.org\r\nTo: owner@example.org\r\nCc: bob@example.org\r\nSubject: Shared\r\nMessage-ID: <cc@example.org>\r\n\r\nHello");
        let reply = receive(b"From: bob@example.org\r\nTo: owner@example.org\r\nCc: alice@example.org\r\nSubject: Re: Shared\r\nIn-Reply-To: <cc@example.org>\r\nMessage-ID: <reply@example.org>\r\n\r\nHello");
        let read = |address| {
            let address = CString::new(address).unwrap();
            let raw = unsafe {
                axichat_dc_get_unread_messages_from(
                    (&context as *const Context).cast_mut(),
                    address.as_ptr(),
                )
            };
            let result: Value =
                serde_json::from_slice(unsafe { CStr::from_ptr(raw) }.to_bytes()).unwrap();
            unsafe {
                dc_str_unref(raw);
            }
            assert_eq!(result["ok"], true);
            result["rows"]
                .as_array()
                .unwrap()
                .iter()
                .map(|row| (row[0].as_u64().unwrap(), row[1].as_u64().unwrap() as u32))
                .collect::<Vec<_>>()
        };
        let alice = read("ALICE@example.org");
        let bob = read("bob@example.org");
        assert_eq!(alice.len(), 2);
        assert_eq!(bob.len(), 1);
        let direct_chat = alice
            .iter()
            .find(|(_, id)| *id == direct[0].to_u32())
            .unwrap()
            .0;
        let cc_chat = alice.iter().find(|(_, id)| *id == cc).unwrap().0;
        assert_ne!(direct_chat, cc_chat);
        assert_eq!(bob, vec![(cc_chat, reply)]);
        assert!(read("stranger@example.org").is_empty());
        drop(context);
        std::fs::remove_dir_all(dir).unwrap();
    }

    fn fixture_mime_headers(context: &Context, msg_id: MsgId) -> Option<String> {
        let raw = unsafe {
            dc_get_msg_mime_headers((context as *const Context).cast_mut(), msg_id.to_u32())
        };
        if raw.is_null() {
            return None;
        }
        let headers = unsafe { CStr::from_ptr(raw) }.to_str().unwrap().to_owned();
        unsafe { dc_str_unref(raw) };
        Some(headers)
    }

    #[test]
    fn address_block_lookup_includes_every_exact_contact() {
        let (context, _, db_dir) = receive_reply_fixture(
            "address-blocks", "me@example.org",
            b"From: sample@example.org\r\nTo: me@example.org\r\nMessage-ID: <block-fixture@example.org>\r\n\r\nFixture.",
        );
        _block_on(context.sql().execute(
            "INSERT INTO contacts (addr, fingerprint, blocked) VALUES
             ('peer@example.org', '', 1), ('peer@example.org', 'AABB', 0),
             ('other-peer@example.org', 'CCDD', 0)",
            (),
        ))
        .unwrap();
        let address = CString::new("PEER@example.org").unwrap();
        let raw = unsafe {
            axichat_dc_get_address_block_states(
                (&context as *const Context).cast_mut(),
                address.as_ptr(),
            )
        };
        assert!(!raw.is_null());
        let mut rows: Vec<(u32, bool)> =
            serde_json::from_slice(unsafe { CStr::from_ptr(raw) }.to_bytes()).unwrap();
        unsafe { dc_str_unref(raw) };
        rows.sort_unstable();
        assert_eq!(rows.len(), 2);
        assert_ne!(rows[0].0, rows[1].0);
        assert!(rows[0].1);
        assert!(!rows[1].1);
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn original_recipients_preserve_literal_plus_and_exclude_bcc() {
        let (context, ids, db_dir) = receive_reply_fixture(
            "original-recipients",
            "+alice@axi.im",
            b"From: Original Name <sender@example.org>\r\nTo: Team: +alice+shop@axi.im, +001234+shop@axi.im;\r\nCc: Other <alice+shop@axi.im>\r\nBcc: hidden@axi.im\r\nMessage-ID: <recipients@example.org>\r\n\r\nBody.",
        );
        let id = ids[0];
        let raw = unsafe {
            axichat_dc_get_msg_original_recipients(
                (&context as *const Context).cast_mut(),
                id.to_u32(),
            )
        };
        assert!(!raw.is_null());
        let result: Value =
            serde_json::from_str(unsafe { CStr::from_ptr(raw) }.to_str().unwrap()).unwrap();
        unsafe { dc_str_unref(raw) };
        assert_eq!(
            result["to"],
            json!(["+alice+shop@axi.im", "+001234+shop@axi.im"])
        );
        assert_eq!(result["cc"], json!(["alice+shop@axi.im"]));
        assert_eq!(result["from"], json!("sender@example.org"));
        assert_eq!(result["fromName"], json!("Original Name"));
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    fn fixture_original_recipients(context: &Context, id: MsgId) -> Option<Value> {
        let raw = unsafe {
            axichat_dc_get_msg_original_recipients(
                (context as *const Context).cast_mut(),
                id.to_u32(),
            )
        };
        if raw.is_null() {
            return None;
        }
        let result =
            serde_json::from_str(unsafe { CStr::from_ptr(raw) }.to_str().unwrap()).unwrap();
        unsafe { dc_str_unref(raw) };
        Some(result)
    }

    #[test]
    fn original_recipients_use_legacy_original_mime() {
        let original = b"From: sender@example.org\r\nTo: Team: +alice+shop@axi.im, +001234+shop@axi.im;\r\nCc: other@example.org\r\nBcc: hidden@example.org\r\nMessage-ID: <legacy-recipients@example.org>\r\n\r\nBody.";
        for compressed in [false, true] {
            let (context, ids, db_dir) =
                receive_reply_fixture("legacy-original-recipients", "+alice@axi.im", original);
            let id = ids[0];
            let mut stored = Vec::new();
            if compressed {
                let mut writer = brotli::CompressorWriter::new(&mut stored, 4096, 5, 22);
                writer.write_all(original).unwrap();
            } else {
                stored.extend_from_slice(original);
            }
            _block_on(context.sql().execute(
                "UPDATE msgs SET param='', mime_headers=?, mime_compressed=? WHERE id=?",
                (stored, compressed, id),
            ))
            .unwrap();
            assert_eq!(_block_on(id.get_reply_headers(&context)).unwrap(), None);
            let recipients = fixture_original_recipients(&context, id).unwrap();
            assert_eq!(
                recipients["to"],
                json!(["+alice+shop@axi.im", "+001234+shop@axi.im"])
            );
            assert_eq!(recipients["cc"], json!(["other@example.org"]));
            drop(context);
            std::fs::remove_dir_all(db_dir).unwrap();
        }
    }

    #[test]
    fn original_recipients_reject_oversized_mime_headers() {
        let cc = (0..6000)
            .map(|index| format!("recipient{index}@example.org"))
            .collect::<Vec<_>>()
            .join(", ");
        let raw = format!(
            "From: sender@example.org\r\nTo: +alice@axi.im\r\nCc: {cc}\r\n\
             Message-ID: <oversized-original-recipients@example.org>\r\n\
             MIME-Version: 1.0\r\nContent-Type: text/html; charset=utf-8\r\n\r\n\
             <p>Oversized recipient fixture.</p>\r\n",
        );
        let (context, ids, db_dir) = receive_reply_fixture(
            "oversized-original-recipients",
            "+alice@axi.im",
            raw.as_bytes(),
        );
        let id = ids[0];
        assert_eq!(_block_on(id.get_reply_headers(&context)).unwrap(), None);
        let original = _read_original_mime_headers(&context, id).unwrap();
        assert!(original.len() > 64 * 1024);
        assert_eq!(
            deltachat_core::message::retained_reply_headers(&original),
            None
        );
        let recipients = fixture_original_recipients(&context, id);
        assert!(
            recipients.is_none(),
            "oversized recipients must be rejected"
        );
        let message =
            _block_on(deltachat_core::message::Message::load_from_db(&context, id)).unwrap();
        assert!(message.get_text().contains("Oversized recipient fixture."));
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn original_recipients_do_not_guess_missing_legacy_headers() {
        let (context, ids, db_dir) = receive_reply_fixture(
            "missing-original-recipients",
            "+alice@axi.im",
            b"From: sender@example.org\r\nTo: +alice+shop@axi.im\r\nMessage-ID: <missing-recipients@example.org>\r\n\r\nBody.",
        );
        let id = ids[0];
        _block_on(
            context
                .sql()
                .execute("UPDATE msgs SET param='' WHERE id=?", (id,)),
        )
        .unwrap();
        assert!(_read_stored_mime(&context, id).is_none());
        assert_eq!(fixture_original_recipients(&context, id), None);
        _block_on(context.sql().execute(
            "UPDATE msgs SET mime_headers=?, mime_compressed=0 WHERE id=?",
            (
                b"Content-Type: text/html\r\n\r\n<p>To: wrong@example.org</p>".as_slice(),
                id,
            ),
        ))
        .unwrap();
        assert_eq!(fixture_original_recipients(&context, id), None);
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn original_recipients_prefer_retained_headers() {
        let (context, ids, db_dir) = receive_reply_fixture(
            "retained-original-recipients",
            "+alice@axi.im",
            b"From: sender@example.org\r\nTo: +alice+shop@axi.im\r\nMessage-ID: <retained-recipients@example.org>\r\n\r\nBody.",
        );
        let id = ids[0];
        _block_on(context.sql().execute(
            "UPDATE msgs SET mime_headers=?, mime_compressed=0 WHERE id=?",
            (
                b"From: other@example.org\r\nTo: wrong@example.org\r\n\r\nBody.".as_slice(),
                id,
            ),
        ))
        .unwrap();
        let recipients = fixture_original_recipients(&context, id).unwrap();
        assert_eq!(recipients["to"], json!(["+alice+shop@axi.im"]));
        _block_on(context.sql().execute(
            "UPDATE msgs SET param='', mime_headers=?, mime_compressed=0 WHERE id=?",
            (b"From: one@example.org\r\nFrom: two@example.org\r\nTo: friend@example.org\r\n\r\nBody.".as_slice(), id),
        )).unwrap();
        let ambiguous = fixture_original_recipients(&context, id).unwrap();
        assert!(ambiguous["from"].is_null());
        assert_eq!(ambiguous["authors"], json!([]));
        assert_eq!(ambiguous["to"], json!(["friend@example.org"]));
        _block_on(context.sql().execute(
            "UPDATE msgs SET mime_headers=? WHERE id=?",
            (b"From: Smith <one@example.org>, Two <+two@example.org>\r\nSender: agent@example.org\r\nReply-To: replies@example.org\r\n\r\nBody.".as_slice(), id),
        )).unwrap();
        let coauthored = fixture_original_recipients(&context, id).unwrap();
        assert!(coauthored["from"].is_null());
        assert_eq!(
            coauthored["authors"],
            json!(["one@example.org", "+two@example.org"])
        );
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn reply_headers_survive_plaintext_ingestion_without_stored_mime() {
        let (context, msg_ids, db_dir) = receive_reply_fixture(
            "plain-reply-headers",
            "+alice@axi.im",
            b"From: Sender <sender@example.org>\r\n\
                  Reply-To: replies@example.org\r\n\
                  To: +alice+shop@axi.im, bob@example.org\r\n\
                  Cc: carol@example.org\r\n\
                  Bcc: private@example.org\r\n\
                  Message-ID: <plain-reply-headers@example.org>\r\n\
                  Content-Type: text/plain; charset=utf-8\r\n\r\n\
                  Plaintext reply fixture.\r\n",
        );
        assert_eq!(msg_ids.len(), 1);
        let msg_id = msg_ids[0];
        assert!(_read_stored_mime(&context, msg_id).is_none());
        let headers = fixture_mime_headers(&context, msg_id)
            .expect("plain messages must retain original reply headers");
        assert!(headers.contains("Reply-To: replies@example.org"));
        assert!(headers.contains("To: +alice+shop@axi.im, bob@example.org"));
        assert!(headers.contains("Cc: carol@example.org"));
        assert!(!headers.contains("private@example.org"));
        assert!(!headers.contains("Plaintext reply fixture"));
        let message = _block_on(deltachat_core::message::Message::load_from_db(
            &context, msg_id,
        ))
        .unwrap();
        assert_eq!(message.get_text(), "Plaintext reply fixture.");
        assert!(!message.has_html());
        let body = decode_rfc822_body_json(_read_msg_rfc822_body_json(&context, msg_id));
        assert_eq!(body["ok"], true);
        assert_eq!(body["plainText"], "Plaintext reply fixture.");
        drop(context);
        let reopened = _block_on(ContextBuilder::new(db_dir.join("db.sqlite")).open()).unwrap();
        assert_eq!(fixture_mime_headers(&reopened, msg_id), Some(headers));
        drop(reopened);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn reply_headers_preserve_folding_and_duplicate_reply_to_for_validation() {
        let (context, msg_ids, db_dir) = receive_reply_fixture(
            "folded-reply-headers",
            "+001234@axi.im",
            b"From: \"A < B\" <sender@example.org>\r\n\
              Reply-To: first@example.org\r\n\
              Reply-To: second@example.org\r\n\
              To: +001234+shop@axi.im,\r\n\
               \tbob@example.org\r\n\
              Cc: carol@example.org\r\n\
              Bcc: hidden@example.org\r\n\
              Message-ID: <folded-reply-headers@example.org>\r\n\r\nBody.",
        );
        assert_eq!(msg_ids.len(), 1);
        let headers = fixture_mime_headers(&context, msg_ids[0]).unwrap();
        assert!(headers.contains("From: \"A < B\" <sender@example.org>"));
        assert_eq!(headers.matches("Reply-To:").count(), 2);
        assert!(headers.contains("+001234+shop@axi.im,"));
        assert!(headers.contains("bob@example.org"));
        assert!(!headers.contains("hidden@example.org"));
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn reply_headers_keep_accounts_isolated_even_when_native_message_ids_match() {
        let mut fixtures = Vec::new();
        for account in ["+alice@axi.im", "+alice.work@example.org"] {
            let raw = format!(
                "From: sender@example.org\r\nTo: {account}\r\n\
                 Message-ID: <same-message@example.org>\r\n\r\nBody."
            );
            fixtures.push(receive_reply_fixture(
                "scoped-reply-headers",
                account,
                raw.as_bytes(),
            ));
        }
        assert_eq!(fixtures[0].1, fixtures[1].1);
        let first = fixture_mime_headers(&fixtures[0].0, fixtures[0].1[0]).unwrap();
        let second = fixture_mime_headers(&fixtures[1].0, fixtures[1].1[0]).unwrap();
        assert!(first.contains("To: +alice@axi.im"));
        assert!(!first.contains("+alice.work@example.org"));
        assert!(second.contains("To: +alice.work@example.org"));
        assert!(!second.contains("+alice@axi.im"));
        for (context, _, db_dir) in fixtures {
            drop(context);
            std::fs::remove_dir_all(db_dir).unwrap();
        }
    }

    #[test]
    fn reply_headers_do_not_guess_recipients_for_legacy_messages() {
        let (context, msg_ids, db_dir) = receive_reply_fixture(
            "legacy-reply-headers",
            "alice@example.org",
            b"From: sender@example.org\r\nTo: alice@example.org\r\n\
              Message-ID: <legacy-reply-headers@example.org>\r\n\r\nBody.",
        );
        let msg_id = msg_ids[0];
        _block_on(
            context
                .sql()
                .execute("UPDATE msgs SET param='' WHERE id=?", (msg_id,)),
        )
        .unwrap();
        assert!(_read_stored_mime(&context, msg_id).is_none());
        assert_eq!(fixture_mime_headers(&context, msg_id), None);
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn reply_headers_are_not_copied_to_new_outgoing_messages() {
        let (context, msg_ids, db_dir) = receive_reply_fixture(
            "forwarded-reply-headers",
            "alice@example.org",
            b"From: sender@example.org\r\nTo: alice@example.org, bob@example.org\r\n\
              Message-ID: <forwarded-reply-headers@example.org>\r\n\r\nBody.",
        );
        let original_id = msg_ids[0];
        let original = fixture_mime_headers(&context, original_id).unwrap();
        let forwarded_id =
            _block_on(async {
                let contact = deltachat_core::contact::Contact::create(
                    &context,
                    "",
                    "forward-target@example.org",
                )
                .await
                .unwrap();
                let chat_id = ChatId::create_for_contact(&context, contact).await.unwrap();
                deltachat_core::chat::forward_msgs(&context, &[original_id], chat_id)
                    .await
                    .unwrap();
                context.sql().query_get_value::<MsgId>(
                "SELECT id FROM msgs WHERE chat_id=? AND from_id=1 ORDER BY id DESC LIMIT 1",
                (chat_id,),
            ).await.unwrap().unwrap()
            });
        let retained = _block_on(forwarded_id.get_reply_headers(&context))
            .unwrap()
            .unwrap();
        assert!(retained.contains("forward-target@example.org"));
        assert!(!retained.contains("bob@example.org"));
        assert!(!retained.contains("sender@example.org"));
        let forwarded = fixture_mime_headers(&context, forwarded_id).unwrap();
        assert!(forwarded.contains("forward-target@example.org"));
        assert!(!forwarded.contains("bob@example.org"));
        assert!(!forwarded.contains("sender@example.org"));
        assert_eq!(fixture_mime_headers(&context, original_id), Some(original));
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn reply_headers_are_retained_for_each_part_without_changing_stored_html() {
        let (context, msg_ids, db_dir) = receive_reply_fixture(
            "multipart-reply-headers",
            "alice@example.org",
            b"From: sender@example.org\r\nTo: alice@example.org, bob@example.org\r\n\
              Cc: carol@example.org\r\nBcc: hidden@example.org\r\n\
              Message-ID: <multipart-reply-headers@example.org>\r\n\
              MIME-Version: 1.0\r\nContent-Type: multipart/mixed; boundary=parts\r\n\r\n\
              --parts\r\nContent-Type: text/html; charset=utf-8\r\n\r\n\
              <p>Original HTML body.</p>\r\n\
              --parts\r\nContent-Type: application/octet-stream\r\n\
              Content-Disposition: attachment; filename=fixture.bin\r\n\r\n\
              fixture-attachment\r\n\
              --parts\r\nContent-Type: application/octet-stream\r\n\
              Content-Disposition: attachment; filename=second.bin\r\n\r\n\
              second-attachment\r\n--parts--\r\n",
        );
        assert!(msg_ids.len() >= 2);
        let mut stored_bodies = 0;
        for msg_id in msg_ids {
            let retained = _block_on(msg_id.get_reply_headers(&context))
                .unwrap()
                .unwrap();
            assert!(retained.contains("To: alice@example.org, bob@example.org"));
            assert!(retained.contains("Cc: carol@example.org"));
            assert!(!retained.contains("hidden@example.org"));
            assert!(!retained.contains("Original HTML body"));
            let headers = fixture_mime_headers(&context, msg_id).unwrap();
            assert!(headers.contains("From: sender@example.org"));
            if _read_stored_mime(&context, msg_id).is_some() {
                stored_bodies += 1;
                let body = decode_rfc822_body_json(_read_msg_rfc822_body_json(&context, msg_id));
                assert_eq!(body["ok"], true);
                assert!(body["htmlBody"]
                    .as_str()
                    .unwrap()
                    .contains("Original HTML body"));
            }
        }
        assert_eq!(stored_bodies, 1);
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn reply_headers_reject_oversized_metadata_without_losing_the_message() {
        let raw = format!(
            "From: sender@example.org\r\nTo: alice@example.org\r\nCc: \"{}\" <bob@example.org>\r\n\
             Message-ID: <oversized-reply-headers@example.org>\r\n\r\nBody.",
            "x".repeat(64 * 1024),
        );
        let (context, msg_ids, db_dir) = receive_reply_fixture(
            "oversized-reply-headers",
            "alice@example.org",
            raw.as_bytes(),
        );
        let msg_id = msg_ids[0];
        assert_eq!(_block_on(msg_id.get_reply_headers(&context)).unwrap(), None);
        let message = _block_on(deltachat_core::message::Message::load_from_db(
            &context, msg_id,
        ))
        .unwrap();
        assert_eq!(message.get_text(), "Body.");
        drop(context);
        std::fs::remove_dir_all(db_dir).unwrap();
    }

    #[test]
    fn rfc822_body_parser_extracts_full_multipart_mime() {
        let raw_mime = br#"From: alice@example.org
To: bob@example.org
Subject: Multipart
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="outer"

--outer
Content-Type: multipart/alternative; boundary="alt"

--alt
Content-Type: text/plain; charset=utf-8

Plain body.

--alt
Content-Type: text/html; charset=utf-8

<html><body><p>HTML body.</p></body></html>

--alt--
--outer
Content-Type: text/plain
Content-Disposition: attachment; filename="notes.txt"

Attachment body.
--outer--
"#;

        let decoded = decode_rfc822_body_json(_rfc822_body_json_from_raw_mime(raw_mime));

        assert_eq!(decoded["ok"], true);
        assert_eq!(decoded["plainText"], "Plain body.");
        assert_eq!(
            decoded["htmlBody"],
            "<html><body><p>HTML body.</p></body></html>"
        );
    }

    #[test]
    fn rfc822_body_parser_reports_header_only_values() {
        let raw_mime = br#"From: alice@example.org
To: bob@example.org
Subject: Header only
MIME-Version: 1.0
"#;

        let decoded = decode_rfc822_body_json(_rfc822_body_json_from_raw_mime(raw_mime));

        assert_eq!(decoded["ok"], false);
        assert_eq!(decoded["reason"], "missing_body");
    }

    #[test]
    fn rfc822_body_parser_uses_attached_message_rfc822_body_as_fallback() {
        let raw_mime = br#"From: alice@example.org
To: bob@example.org
Subject: Attached EML
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="outer"

--outer
Content-Type: message/rfc822
Content-Disposition: attachment; filename="forwarded.eml"

From: carol@example.org
To: dave@example.org
Subject: Nested
MIME-Version: 1.0
Content-Type: text/plain; charset=utf-8

Nested attachment body.

--outer--
"#;

        let decoded = decode_rfc822_body_json(_rfc822_body_json_from_raw_mime(raw_mime));

        assert_eq!(decoded["ok"], true);
        assert_eq!(decoded["plainText"], "Nested attachment body.");
    }

    #[test]
    fn rfc822_body_parser_does_not_merge_separate_attached_messages() {
        let raw_mime = br#"From: alice@example.org
To: bob@example.org
Subject: Multiple Attached EML
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="outer"

--outer
Content-Type: message/rfc822
Content-Disposition: attachment; filename="plain.eml"

From: carol@example.org
To: dave@example.org
Subject: Plain Nested
MIME-Version: 1.0
Content-Type: text/plain; charset=utf-8

First attachment plain body.

--outer
Content-Type: message/rfc822
Content-Disposition: attachment; filename="html.eml"

From: erin@example.org
To: frank@example.org
Subject: HTML Nested
MIME-Version: 1.0
Content-Type: text/html; charset=utf-8

<p>Second attachment HTML body.</p>

--outer--
"#;

        let decoded = decode_rfc822_body_json(_rfc822_body_json_from_raw_mime(raw_mime));

        assert_eq!(decoded["ok"], true);
        assert_eq!(decoded["plainText"], "First attachment plain body.");
        assert!(decoded["htmlBody"].is_null());
    }

    #[test]
    fn rfc822_body_parser_prefers_normal_body_over_attached_message_rfc822_body() {
        let raw_mime = br#"From: alice@example.org
To: bob@example.org
Subject: Attached EML With Intro
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="outer"

--outer
Content-Type: text/plain; charset=utf-8

Intro body.

--outer
Content-Type: message/rfc822
Content-Disposition: attachment; filename="forwarded.eml"

From: carol@example.org
To: dave@example.org
Subject: Nested
MIME-Version: 1.0
Content-Type: text/plain; charset=utf-8

Nested attachment body.

--outer--
"#;

        let decoded = decode_rfc822_body_json(_rfc822_body_json_from_raw_mime(raw_mime));

        assert_eq!(decoded["ok"], true);
        assert_eq!(decoded["plainText"], "Intro body.");
    }

    #[test]
    fn rfc822_body_reader_parses_delta_stored_mime_blob() {
        let db_path = unique_db_path("stored-mime");
        let db_dir = db_path
            .parent()
            .expect("test database path has a parent")
            .to_path_buf();
        let raw_mime = br#"From: alice@example.org
To: bob@example.org
Subject: Stored MIME
MIME-Version: 1.0
Content-Type: multipart/alternative; boundary="alt"

--alt
Content-Type: text/plain; charset=utf-8

Stored plain body.

--alt
Content-Type: text/html; charset=utf-8

<p>Stored HTML body.</p>

--alt--
"#;

        let context = _block_on(async {
            let context = ContextBuilder::new(db_path)
                .open()
                .await
                .expect("open test Delta context");
            context
                .sql()
                .execute(
                    "INSERT INTO msgs (
                        id, rfc724_mid, chat_id, from_id, to_id, timestamp,
                        timestamp_sent, timestamp_rcvd, type, state, msgrmsg,
                        txt, subject, mime_headers, mime_compressed
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (
                        9001,
                        "stored-mime@example.org",
                        1,
                        1,
                        2,
                        1,
                        1,
                        1,
                        20,
                        10,
                        2,
                        "",
                        "Stored MIME",
                        raw_mime.as_slice(),
                        false,
                    ),
                )
                .await
                .expect("insert stored MIME message");
            context
        });
        let decoded =
            decode_rfc822_body_json(_read_msg_rfc822_body_json(&context, MsgId::new(9001)));
        drop(context);
        std::fs::remove_dir_all(db_dir).expect("remove test database directory");

        assert_eq!(decoded["ok"], true);
        assert_eq!(decoded["plainText"], "Stored plain body.");
        assert_eq!(decoded["htmlBody"], "<p>Stored HTML body.</p>");
    }

    #[test]
    fn duplicate_active_fetch_is_rejected() {
        let key = unique_accounts_key();
        let first = _register_active_background_fetch(key);
        assert!(first.is_some());
        let second = _register_active_background_fetch(key);
        assert!(second.is_none());
        _finish_active_background_fetch(key);
    }

    #[test]
    fn stop_signals_active_fetch_only() {
        let key = unique_accounts_key();
        let other_key = unique_accounts_key();
        let signal = _register_active_background_fetch(key).unwrap();

        assert!(_stop_active_background_fetch(key));
        assert!(!_stop_active_background_fetch(other_key));
        assert!(_block_on(async {
            tokio::time::timeout(Duration::from_millis(100), signal.notified())
                .await
                .is_ok()
        }));

        _finish_active_background_fetch(key);
    }

    #[test]
    fn stop_without_active_fetch_does_not_create_pending_stop() {
        let key = unique_accounts_key();

        assert!(!_stop_active_background_fetch(key));
        let signal = _register_active_background_fetch(key).unwrap();
        assert!(!_block_on(async {
            tokio::time::timeout(Duration::from_millis(10), signal.notified())
                .await
                .is_ok()
        }));

        _finish_active_background_fetch(key);
    }

    #[test]
    fn cleanup_removes_active_entry() {
        let key = unique_accounts_key();

        assert!(_register_active_background_fetch(key).is_some());
        _finish_active_background_fetch(key);
        assert!(_register_active_background_fetch(key).is_some());

        _finish_active_background_fetch(key);
    }
}
