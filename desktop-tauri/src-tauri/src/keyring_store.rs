use std::future::Future;
use std::sync::RwLock;

use keyring::Entry;
use tokio::sync::Mutex;
use tokenmini_core::zopc::{ZopcClient, ZopcError};

const KEYRING_SERVICE: &str = "cc.tokenmini.desktop";
const ACCESS_TOKEN_KEY: &str = "zopc-access-token";
const REFRESH_TOKEN_KEY: &str = "zopc-refresh-token";

/// OS-backed secure token store (Windows Credential Manager / macOS Keychain / Linux Secret Service)
/// with in-memory caching and coalesced automatic refresh on HTTP 401.
pub struct SessionManager {
    access_token: RwLock<Option<String>>,
    refresh_token: RwLock<Option<String>>,
    avatar_profile_version: RwLock<Option<String>>,
    refresh_lock: Mutex<()>,
}

impl SessionManager {
    /// Load persisted ZOPC session tokens from the OS credential store.
    pub fn load_from_keyring() -> Self {
        let access = read_keyring_secret(ACCESS_TOKEN_KEY);
        let refresh = read_keyring_secret(REFRESH_TOKEN_KEY);
        Self {
            access_token: RwLock::new(access),
            refresh_token: RwLock::new(refresh),
            avatar_profile_version: RwLock::new(None),
            refresh_lock: Mutex::new(()),
        }
    }

    pub fn is_joined(&self) -> bool {
        let has_access = self
            .access_token
            .read()
            .map(|g| g.as_deref().is_some_and(|v| !v.is_empty()))
            .unwrap_or(false);
        if has_access {
            return true;
        }
        self.refresh_token
            .read()
            .map(|g| g.as_deref().is_some_and(|v| !v.is_empty()))
            .unwrap_or(false)
    }

    pub fn cached_avatar_profile_version(&self) -> Option<String> {
        self.avatar_profile_version
            .read()
            .ok()
            .and_then(|g| g.clone())
            .filter(|v| !v.is_empty())
    }

    pub fn set_avatar_profile_version(&self, version: impl Into<String>) {
        let v = version.into();
        if v.is_empty() {
            return;
        }
        if let Ok(mut guard) = self.avatar_profile_version.write() {
            *guard = Some(v);
        }
    }

    /// Persist tokens in the OS keyring and update the in-memory cache.
    pub fn save_tokens(
        &self,
        access_token: String,
        refresh_token: Option<String>,
    ) -> Result<(), String> {
        write_keyring_secret(ACCESS_TOKEN_KEY, &access_token)?;
        match refresh_token.as_deref().filter(|s| !s.is_empty()) {
            Some(rt) => write_keyring_secret(REFRESH_TOKEN_KEY, rt)?,
            None => delete_keyring_secret(REFRESH_TOKEN_KEY),
        }

        if let Ok(mut guard) = self.access_token.write() {
            *guard = Some(access_token);
        }
        if let Ok(mut guard) = self.refresh_token.write() {
            *guard = refresh_token.filter(|s| !s.is_empty());
        }
        Ok(())
    }

    /// Clear tokens from both the OS keyring and in-memory state.
    pub fn clear_session(&self) {
        delete_keyring_secret(ACCESS_TOKEN_KEY);
        delete_keyring_secret(REFRESH_TOKEN_KEY);
        if let Ok(mut guard) = self.access_token.write() {
            *guard = None;
        }
        if let Ok(mut guard) = self.refresh_token.write() {
            *guard = None;
        }
        if let Ok(mut guard) = self.avatar_profile_version.write() {
            *guard = None;
        }
    }

    fn current_access_token(&self) -> Option<String> {
        self.access_token
            .read()
            .ok()
            .and_then(|g| g.clone())
            .filter(|s| !s.is_empty())
    }

    fn current_refresh_token(&self) -> Option<String> {
        self.refresh_token
            .read()
            .ok()
            .and_then(|g| g.clone())
            .filter(|s| !s.is_empty())
    }

    /// Execute an authenticated ZOPC API operation with automatic single-flight 401 refresh & retry.
    pub async fn authorized<T, F, Fut>(&self, zopc: &ZopcClient, op: F) -> Result<T, ZopcError>
    where
        F: Fn(String) -> Fut,
        Fut: Future<Output = Result<T, ZopcError>>,
    {
        let token = match self.current_access_token() {
            Some(t) => t,
            None => self.refresh_access_token(zopc, None).await?,
        };

        match op(token.clone()).await {
            Ok(val) => Ok(val),
            Err(err) if err.is_unauthorized() => {
                let refreshed = self.refresh_access_token(zopc, Some(&token)).await?;
                match op(refreshed).await {
                    Ok(val) => Ok(val),
                    Err(retry_err) if retry_err.is_unauthorized() => {
                        self.clear_session();
                        Err(retry_err)
                    }
                    Err(retry_err) => Err(retry_err),
                }
            }
            Err(err) => Err(err),
        }
    }

    /// Single-flight refresh guarded by `refresh_lock` so concurrent 401s never race rotating refresh tokens.
    async fn refresh_access_token(
        &self,
        zopc: &ZopcClient,
        failed_access_token: Option<&str>,
    ) -> Result<String, ZopcError> {
        let _guard = self.refresh_lock.lock().await;

        // If another concurrent request already rotated the access token, reuse it immediately.
        if let Some(current) = self.current_access_token() {
            if failed_access_token.is_some_and(|failed| failed != current) {
                return Ok(current);
            }
        }

        let Some(rt) = self.current_refresh_token() else {
            self.clear_session();
            return Err(ZopcError::Unauthorized);
        };

        match zopc.refresh_token(&rt).await {
            Ok(refreshed) => {
                if let Err(err) =
                    self.save_tokens(refreshed.access_token.clone(), Some(refreshed.refresh_token))
                {
                    eprintln!("[tokenmini] failed to persist refreshed tokens to keyring: {err}");
                }
                Ok(refreshed.access_token)
            }
            Err(err) if err.is_unauthorized() => {
                self.clear_session();
                Err(ZopcError::Unauthorized)
            }
            Err(err) => Err(err),
        }
    }
}

fn read_keyring_secret(account: &str) -> Option<String> {
    let entry = Entry::new(KEYRING_SERVICE, account).ok()?;
    match entry.get_password() {
        Ok(secret) if !secret.is_empty() => Some(secret),
        Ok(_) | Err(keyring::Error::NoEntry) => None,
        Err(err) => {
            eprintln!("[tokenmini] keyring read ({account}) unavailable: {err}");
            None
        }
    }
}

fn write_keyring_secret(account: &str, value: &str) -> Result<(), String> {
    let entry = Entry::new(KEYRING_SERVICE, account)
        .map_err(|e| format!("无法初始化系统密钥链条目: {e}"))?;
    entry
        .set_password(value)
        .map_err(|e| format!("无法保存登录凭据到系统密钥链: {e}"))
}

fn delete_keyring_secret(account: &str) {
    if let Ok(entry) = Entry::new(KEYRING_SERVICE, account) {
        match entry.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => {}
            Err(err) => {
                eprintln!("[tokenmini] keyring delete ({account}) warning: {err}");
            }
        }
    }
}
