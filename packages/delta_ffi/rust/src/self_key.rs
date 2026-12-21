use super::{
    _NativeOperationCancellation, _NativeOperationResource, _c_string_arg,
    _prepare_native_operation,
};
use deltachat::dc_context_t;
use deltachat_core::{
    contact::{Contact, ContactId},
    context::Context,
    key::{self, DcKey, SignedSecretKey},
};
use pgp::{
    composed::{Message, MessageBuilder},
    crypto::sym::SymmetricKeyAlgorithm,
    types::{KeyDetails, Password},
};
use serde_json::json;
use std::{os::raw::c_char, sync::atomic::Ordering};
use zeroize::Zeroizing;

pub(super) struct Request {
    address: String,
    password: Password,
    action: Action,
}

enum Action {
    Export {
        create: bool,
    },
    Import {
        armored: Zeroizing<String>,
        fingerprint: String,
    },
}

pub(super) fn is_protected(key: &SignedSecretKey) -> bool {
    key.primary_key.secret_params().is_encrypted()
        || key
            .secret_subkeys
            .iter()
            .any(|s| s.key.secret_params().is_encrypted())
}

#[no_mangle]
pub unsafe extern "C" fn axichat_dc_prepare_self_key(
    context: *mut dc_context_t,
    address: *const c_char,
    password: *const c_char,
    armored: *const c_char,
    fingerprint: *const c_char,
    create: i32,
) -> u64 {
    let (Some(ctx), Some(address), Some(password)) = (
        context.as_ref(),
        _c_string_arg(address),
        _c_string_arg(password),
    ) else {
        return 0;
    };
    let password = Zeroizing::new(password);
    let action = match (armored.is_null(), fingerprint.is_null(), create) {
        (true, true, 0 | 1) if password.trim().chars().count() >= 12 => Action::Export {
            create: create == 1,
        },
        (false, false, 0) => Action::Import {
            armored: Zeroizing::new(_c_string_arg(armored).unwrap()),
            fingerprint: _c_string_arg(fingerprint).unwrap(),
        },
        _ => return 0,
    };
    let request = Request {
        address,
        password: Password::from(password.as_str()),
        action,
    };
    _prepare_native_operation(
        context as usize,
        _NativeOperationResource::SelfKey(ctx.clone(), request),
        10,
        0,
        None,
    )
}

fn protect(mut key: SignedSecretKey, password: &Password) -> Result<String, &'static str> {
    if password.read().is_empty() || is_protected(&key) {
        return Err("invalid_key");
    }
    key.verify_bindings().map_err(|_| "invalid_key")?;
    let mut rng = rand::rngs::OsRng;
    key.primary_key
        .set_password(&mut rng, password)
        .map_err(|_| "protection_failed")?;
    for subkey in &mut key.secret_subkeys {
        subkey
            .key
            .set_password(&mut rng, password)
            .map_err(|_| "protection_failed")?;
    }
    if !key.primary_key.secret_params().is_encrypted()
        || key
            .secret_subkeys
            .iter()
            .any(|s| !s.key.secret_params().is_encrypted())
    {
        return Err("protection_failed");
    }
    let armored = key.to_asc(None);
    if armored.is_empty() {
        return Err("protection_failed");
    }
    Ok(armored)
}

fn verify_decryption(key: &SignedSecretKey) -> anyhow::Result<()> {
    let public = key.to_public_key();
    let recipient = public
        .public_subkeys
        .iter()
        .find(|subkey| subkey.algorithm().can_encrypt())
        .ok_or_else(|| anyhow::anyhow!("missing encryption subkey"))?;
    let fingerprint = recipient.fingerprint();
    anyhow::ensure!(key
        .secret_subkeys
        .iter()
        .any(|s| s.fingerprint() == fingerprint));

    let mut rng = rand::rngs::OsRng;
    let mut probe =
        MessageBuilder::from_bytes("", "restore").seipd_v1(&mut rng, SymmetricKeyAlgorithm::AES128);
    probe.encrypt_to_key_anonymous(&mut rng, recipient)?;
    let message = Message::from_bytes(std::io::Cursor::new(probe.to_vec(&mut rng)?))?;
    let mut clear = message.decrypt(&Password::empty(), key)?;
    anyhow::ensure!(clear.as_data_vec()? == b"restore");
    Ok(())
}

fn unlock(
    armored: &str,
    fingerprint: &str,
    password: &Password,
) -> Result<SignedSecretKey, &'static str> {
    if armored.matches(super::PRIVATE_KEY_ARMOR_BEGIN).count() != 1
        || armored.contains(super::PUBLIC_KEY_ARMOR_BEGIN)
    {
        return Err("invalid_key");
    }
    let mut key = SignedSecretKey::from_asc(armored).map_err(|_| "invalid_key")?;
    if key.dc_fingerprint().hex() != fingerprint {
        return Err("invalid_key");
    }
    key.verify_bindings().map_err(|_| "invalid_key")?;
    if is_protected(&key) && password.read().is_empty() {
        return Err("unlock_failed");
    }
    key.primary_key
        .remove_password(password)
        .map_err(|_| "unlock_failed")?;
    for subkey in &mut key.secret_subkeys {
        subkey
            .key
            .remove_password(password)
            .map_err(|_| "unlock_failed")?;
    }
    verify_decryption(&key).map_err(|_| "invalid_key")?;
    Ok(key)
}

impl Request {
    pub(super) async fn run(
        &self,
        ctx: &Context,
        cancellation: &_NativeOperationCancellation,
    ) -> Result<String, &'static str> {
        let check_owner = || async {
            let owner = ctx
                .get_primary_self_addr()
                .await
                .map_err(|_| "account_unavailable")?;
            if cancellation.stopped.load(Ordering::Acquire)
                || !owner.eq_ignore_ascii_case(&self.address)
            {
                return Err("account_unavailable");
            }
            Ok(())
        };
        check_owner().await?;
        match &self.action {
            Action::Export { create } => {
                if *create {
                    Contact::get_by_id(ctx, ContactId::SELF)
                        .await
                        .map_err(|_| "account_unavailable")?
                        .public_key(ctx)
                        .await
                        .map_err(|_| "key_creation_failed")?
                        .ok_or("missing_key")?;
                }
                let raw = Zeroizing::new(ctx.sql().query_row(
                    "SELECT private_key FROM keypairs WHERE id=(SELECT value FROM config WHERE keyname='key_id')",
                    (),
                    |row| row.get::<_, Vec<u8>>(0),
                ).await.map_err(|_| "missing_key")?);
                let key = SignedSecretKey::from_slice(&raw).map_err(|_| "invalid_key")?;
                let armored = protect(key, &self.password)?;
                check_owner().await?;
                Ok(json!({"ok":true,"armored":armored}).to_string())
            }
            Action::Import {
                armored,
                fingerprint,
            } => {
                let key = unlock(armored, fingerprint, &self.password)?;
                check_owner().await?;
                let clear = Zeroizing::new(key.to_asc(None));
                key::preconfigure_keypair(ctx, &clear)
                    .await
                    .map_err(|_| "import_failed")?;
                Ok(json!({"ok":true}).to_string())
            }
        }
    }
}
