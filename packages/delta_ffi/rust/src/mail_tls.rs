use anyhow::{ensure, Result};
use deltachat_core::{accounts::Accounts, config::Config, context::Context, EventType};
use serde::Deserialize;
use std::time::Duration;
use zeroize::Zeroizing;

pub(super) const ERROR: &str =
    "Cannot enforce secure IMAP and SMTP connections. Check the email account settings.";

pub(super) async fn configure(ctx: &Context) -> Result<()> {
    for key in [Config::MailSecurity, Config::SendSecurity] {
        ensure!(
            matches!(ctx.get_config(key).await?.as_deref(), Some("1" | "2")),
            ERROR
        );
    }
    ctx.set_config(Config::ImapCertificateChecks, Some("1"))
        .await?;
    #[allow(deprecated)]
    ctx.configure().await
}

#[derive(Deserialize)]
struct Login {
    certificate_checks: String,
    imap: Vec<Server>,
    smtp: Vec<Server>,
}

#[derive(Deserialize)]
struct Server {
    connection: Connection,
}

#[derive(Deserialize)]
struct Connection {
    security: String,
}

impl Login {
    fn required_changes(&self) -> Result<Vec<String>> {
        let mut paths = Vec::new();
        for (name, servers) in [("imap", &self.imap), ("smtp", &self.smtp)] {
            for (index, server) in servers.iter().enumerate() {
                match server.connection.security.as_str() {
                    "Tls" | "Starttls" => {}
                    "Plain" => paths.push(format!("$.{name}[{index}].connection.security")),
                    _ => anyhow::bail!(ERROR),
                }
            }
        }
        Ok(paths)
    }
}

async fn enforce(ctx: &Context) -> Result<()> {
    ctx.sql().transaction(|tx| {
        let mut changes = Vec::new();
        {
            let mut statement = tx.prepare("SELECT id, configured_param FROM transports")?;
            let mut rows = statement.query([])?;
            while let Some(row) = rows.next()? {
                let raw = Zeroizing::new(row.get::<_, String>(1)?);
                let login: Login = serde_json::from_str(&raw)?;
                let paths = login.required_changes()?;
                if login.certificate_checks != "Strict" || !paths.is_empty() {
                    changes.push((row.get::<_, i64>(0)?, paths));
                }
            }
        }
        for (id, paths) in changes {
            tx.execute(
                "UPDATE transports SET configured_param=json_set(configured_param, '$.certificate_checks', 'Strict') WHERE id=?",
                [id],
            )?;
            for path in paths {
                tx.execute(
                    "UPDATE transports SET configured_param=json_set(configured_param, ?, 'Starttls') WHERE id=?",
                    (path, id),
                )?;
            }
            let raw = Zeroizing::new(tx.query_row(
                "SELECT configured_param FROM transports WHERE id=?", [id], |row| row.get::<_, String>(0),
            )?);
            let login: Login = serde_json::from_str(&raw)?;
            ensure!(login.certificate_checks == "Strict" && login.required_changes()?.is_empty(), ERROR);
        }
        Ok(())
    }).await
}

pub(super) async fn ready(ctx: &Context) -> bool {
    if enforce(ctx).await.is_ok() {
        return true;
    }
    ctx.emit_event(EventType::Error(ERROR.to_string()));
    false
}

pub(super) async fn fetch(ctx: &Context) -> bool {
    ready(ctx).await && ctx.background_fetch().await.is_ok()
}

async fn start_account(ctx: &Context) -> bool {
    if !ready(ctx).await {
        return false;
    }
    ctx.start_io().await;
    true
}

pub(super) async fn start_accounts(accounts: &Accounts) -> Result<Vec<u32>, &'static str> {
    let mut started = false;
    let mut failed = Vec::new();
    for id in accounts.get_all() {
        let Some(ctx) = accounts.get_account(id) else {
            continue;
        };
        if !ctx.is_open().await {
            continue;
        }
        if start_account(&ctx).await {
            started = true;
        } else {
            failed.push(id);
        }
    }
    if !started && !failed.is_empty() {
        return Err(ERROR);
    }
    Ok(failed)
}

pub(super) async fn retry_account(accounts: &Accounts, id: u32) -> bool {
    let Some(ctx) = accounts.get_account(id) else {
        return true;
    };
    ctx.is_open().await && start_account(&ctx).await
}

pub(super) async fn fetch_accounts(
    accounts: &tokio::sync::RwLock<Accounts>,
    timeout: Duration,
) -> bool {
    let result = tokio::time::timeout(timeout, async {
        let mut tasks = tokio::task::JoinSet::new();
        {
            let accounts = accounts.read().await;
            for ctx in accounts
                .get_all()
                .into_iter()
                .filter_map(|id| accounts.get_account(id))
            {
                tasks.spawn(async move { !ctx.is_open().await || fetch(&ctx).await });
            }
        }
        let mut ok = true;
        while let Some(result) = tasks.join_next().await {
            ok &= matches!(result, Ok(true));
        }
        ok
    })
    .await;
    accounts
        .read()
        .await
        .emit_event(EventType::AccountsBackgroundFetchDone);
    matches!(result, Ok(true))
}
