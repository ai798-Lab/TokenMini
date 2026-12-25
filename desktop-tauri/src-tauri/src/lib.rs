mod keyring_store;
mod windows;

use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicI64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use serde::Serialize;
use tauri::{AppHandle, Emitter, Manager, RunEvent, State};
use tauri_plugin_opener::OpenerExt;
use tokenmini_core::scanner::{scan_all_default, RankingDailyAggregate, UsageSnapshot};
use tokenmini_core::updater::{check_for_update, is_allowed_external_url, UpdateCheckResult};
use tokenmini_core::zopc::{
    RankingDeviceIdentity, RankingListResponse, RankingMeResponse, RankingMetric, RankingPeriod,
    ZopcClient, ZopcError,
};

use crate::keyring_store::SessionManager;
use crate::windows::{now_ms, open_window_by_label, DASHBOARD_LABEL, LEADERBOARD_LABEL, TRAY_ID};

const MAX_AVATAR_BYTES: usize = 4 * 1024 * 1024;
const DEFAULT_OTP_RETRY_SECONDS: u64 = 60;
const AUTO_SYNC_INITIAL_DELAY_SECS: u64 = 8;
const AUTO_SYNC_INTERVAL_SECS: u64 = 15 * 60;
const UPDATE_CHECK_INITIAL_DELAY_SECS: u64 = 5;
const UPDATE_CHECK_INTERVAL_SECS: u64 = 6 * 60 * 60;
const UPDATE_CACHE_TTL_MS: i64 = 30 * 60 * 1000;

pub const EVENT_UPDATE_AVAILABLE: &str = "tokenmini://update-available";
pub const EVENT_UPDATE_CHECK_RESULT: &str = "tokenmini://update-check-result";

pub struct AppState {
    pub zopc: Arc<ZopcClient>,
    pub session: SessionManager,
    exiting: AtomicBool,
    pub(crate) last_popover_blur_ms: AtomicI64,
    uploaded_day_fingerprints: Mutex<HashMap<String, String>>,
    update_cache: Mutex<Option<UpdateCheckResult>>,
}

impl AppState {
    fn new() -> Result<Self, String> {
        let zopc =
            Arc::new(ZopcClient::from_env().map_err(|e| format!("初始化 ZOPC 客户端失败: {e}"))?);
        let session = SessionManager::load_from_keyring();
        Ok(Self {
            zopc,
            session,
            exiting: AtomicBool::new(false),
            last_popover_blur_ms: AtomicI64::new(0),
            uploaded_day_fingerprints: Mutex::new(HashMap::new()),
            update_cache: Mutex::new(None),
        })
    }

    pub fn is_exiting(&self) -> bool {
        self.exiting.load(Ordering::SeqCst)
    }

    pub fn mark_exiting(&self) {
        self.exiting.store(true, Ordering::SeqCst);
    }

    fn clear_uploaded_fingerprints(&self) {
        if let Ok(mut guard) = self.uploaded_day_fingerprints.lock() {
            guard.clear();
        }
    }
}

async fn sync_snapshot_aggregates(
    state: &AppState,
    snapshot: &UsageSnapshot,
    force: bool,
) -> Result<(), ZopcError> {
    let aggregates: Vec<RankingDailyAggregate> = (if snapshot.ranking_backfill_aggregates.is_empty()
    {
        vec![snapshot.ranking_aggregate.clone()]
    } else {
        snapshot.ranking_backfill_aggregates.clone()
    })
    .into_iter()
    // 严禁上报 0:0，避免覆盖同日服务端已有正值记录导致用户从排行榜消失。
    .filter(|agg| agg.total_tokens > 0 || agg.estimated_cost_micro_usd > 0)
    .collect();

    if aggregates.is_empty() {
        return Ok(());
    }
    let identity = Arc::new(RankingDeviceIdentity::load()?);

    let to_upload: Vec<RankingDailyAggregate> = if force {
        aggregates
    } else {
        let guard = state
            .uploaded_day_fingerprints
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        aggregates
            .into_iter()
            .filter(|agg| {
                guard.get(&agg.local_day).map(String::as_str)
                    != Some(identity.upload_fingerprint(agg).as_str())
            })
            .collect()
    };

    for agg in to_upload {
        let fp = identity.upload_fingerprint(&agg);
        let day = agg.local_day.clone();
        let agg = Arc::new(agg);
        state
            .session
            .authorized(&state.zopc, |token| {
                let zopc = Arc::clone(&state.zopc);
                let payload = Arc::clone(&agg);
                let identity = Arc::clone(&identity);
                async move { zopc.upload_daily_usage(&payload, &identity, &token).await }
            })
            .await?;

        if let Ok(mut guard) = state.uploaded_day_fingerprints.lock() {
            guard.insert(day, fp);
            if guard.len() > 45 {
                let mut keys: Vec<String> = guard.keys().cloned().collect();
                keys.sort();
                let drop_count = keys.len().saturating_sub(45);
                for old_key in keys.into_iter().take(drop_count) {
                    guard.remove(&old_key);
                }
            }
        }
    }

    Ok(())
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SessionStatusResponse {
    pub is_joined: bool,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SendOtpResponse {
    pub retry_after_seconds: u64,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct RankingsBundleResponse {
    pub ranking: RankingListResponse,
    pub me: Option<RankingMeResponse>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncUsageResponse {
    pub synced_at_ms: i64,
    pub me: Option<RankingMeResponse>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct OkResponse {
    pub ok: bool,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct UpdateNicknameResponse {
    pub nickname: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SelectBuiltinAvatarResponse {
    pub profile_version: String,
    pub avatar_ref: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct UploadCustomAvatarResponse {
    pub profile_version: String,
    pub avatar_ref: String,
    pub avatar_url: Option<String>,
}

fn format_zopc_error(err: ZopcError) -> String {
    match err {
        ZopcError::Unauthorized => "登录已过期，请重新登录 ZOPC 账号".to_string(),
        other => other.to_string(),
    }
}

fn is_profile_conflict(err: &ZopcError) -> bool {
    matches!(
        err,
        ZopcError::Server {
            code: Some(code),
            ..
        } if code == "profile_conflict"
    ) || matches!(err, ZopcError::Server { status: 409, .. })
}

async fn resolve_avatar_profile_version(state: &AppState) -> Result<String, ZopcError> {
    if let Some(version) = state.session.cached_avatar_profile_version() {
        return Ok(version);
    }
    let me = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.get_my_ranking(RankingPeriod::Week, &token).await }
        })
        .await?;
    state
        .session
        .set_avatar_profile_version(me.profile.avatar_profile_version.clone());
    Ok(me.profile.avatar_profile_version)
}

async fn refresh_avatar_profile_version(state: &AppState) -> Result<String, ZopcError> {
    let me = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.get_my_ranking(RankingPeriod::Week, &token).await }
        })
        .await?;
    state
        .session
        .set_avatar_profile_version(me.profile.avatar_profile_version.clone());
    Ok(me.profile.avatar_profile_version)
}

/// Extract `(width, height)` from a valid PNG IHDR chunk.
fn parse_png_dimensions(bytes: &[u8]) -> Result<(u32, u32), String> {
    const PNG_SIGNATURE: &[u8; 8] = b"\x89PNG\r\n\x1a\n";
    if bytes.len() < 24 || &bytes[0..8] != PNG_SIGNATURE || &bytes[12..16] != b"IHDR" {
        return Err("图片格式不受支持，请上传有效的 PNG 图片".to_string());
    }
    let width = u32::from_be_bytes([bytes[16], bytes[17], bytes[18], bytes[19]]);
    let height = u32::from_be_bytes([bytes[20], bytes[21], bytes[22], bytes[23]]);
    if width == 0 || height == 0 {
        return Err("无效的 PNG 尺寸".to_string());
    }
    Ok((width, height))
}

async fn scan_usage_blocking() -> Result<UsageSnapshot, String> {
    tokio::task::spawn_blocking(scan_all_default)
        .await
        .map_err(|e| format!("扫描本地用量日志失败: {e}"))
}

// =============================================================================
// 14 Tauri 2 IPC Commands (matching desktop-tauri/IPC-CONTRACT.md)
// =============================================================================

#[tauri::command]
async fn scan_usage() -> Result<UsageSnapshot, String> {
    scan_usage_blocking().await
}

#[tauri::command]
async fn get_session_status(state: State<'_, AppState>) -> Result<SessionStatusResponse, String> {
    Ok(SessionStatusResponse {
        is_joined: state.session.is_joined(),
    })
}

#[tauri::command]
async fn zopc_send_otp(
    state: State<'_, AppState>,
    phone: String,
) -> Result<SendOtpResponse, String> {
    let normalized = ZopcClient::normalize_phone(&phone);
    let resp = state
        .zopc
        .send_otp(&normalized)
        .await
        .map_err(format_zopc_error)?;
    Ok(SendOtpResponse {
        retry_after_seconds: resp.retry_after_seconds.unwrap_or(DEFAULT_OTP_RETRY_SECONDS),
    })
}

#[tauri::command]
async fn zopc_verify_otp(
    state: State<'_, AppState>,
    phone: String,
    code: String,
) -> Result<RankingMeResponse, String> {
    let normalized = ZopcClient::normalize_phone(&phone);
    let auth = state
        .zopc
        .verify_otp(&normalized, code.trim())
        .await
        .map_err(format_zopc_error)?;
    state.session.save_tokens(auth.token, auth.refresh_token)?;

    // Best-effort immediate backfill sync covering current month & cross-month week upon joining.
    if let Ok(snapshot) = scan_usage_blocking().await {
        let _ = sync_snapshot_aggregates(&state, &snapshot, true).await;
    }

    let me = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.get_my_ranking(RankingPeriod::Day, &token).await }
        })
        .await
        .map_err(format_zopc_error)?;
    state
        .session
        .set_avatar_profile_version(me.profile.avatar_profile_version.clone());
    Ok(me)
}

#[tauri::command]
async fn zopc_special_login(
    state: State<'_, AppState>,
    code: String,
) -> Result<RankingMeResponse, String> {
    let auth = state
        .zopc
        .special_login(code.trim())
        .await
        .map_err(format_zopc_error)?;
    state.session.save_tokens(auth.token, None)?;

    if let Ok(snapshot) = scan_usage_blocking().await {
        let _ = sync_snapshot_aggregates(&state, &snapshot, true).await;
    }

    let me = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.get_my_ranking(RankingPeriod::Day, &token).await }
        })
        .await
        .map_err(format_zopc_error)?;
    state
        .session
        .set_avatar_profile_version(me.profile.avatar_profile_version.clone());
    Ok(me)
}

#[tauri::command]
async fn zopc_get_rankings(
    state: State<'_, AppState>,
    metric: String,
    period: String,
) -> Result<RankingsBundleResponse, String> {
    let parsed_metric: RankingMetric = metric
        .parse()
        .map_err(|_| format!("不支持的排行指标: {metric}"))?;
    let parsed_period: RankingPeriod = period
        .parse()
        .map_err(|_| format!("不支持的排行周期: {period}"))?;

    if state.session.is_joined() {
        let ranking_fut = state.session.authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move {
                zopc.get_rankings(parsed_metric, parsed_period, Some(&token))
                    .await
            }
        });
        let me_fut = state.session.authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.get_my_ranking(parsed_period, &token).await }
        });

        match tokio::try_join!(ranking_fut, me_fut) {
            Ok((ranking, me)) => {
                state
                    .session
                    .set_avatar_profile_version(me.profile.avatar_profile_version.clone());
                return Ok(RankingsBundleResponse {
                    ranking,
                    me: Some(me),
                });
            }
            Err(err) if err.is_unauthorized() => {
                // Session could not be refreshed; fall back cleanly to public leaderboard.
                let ranking = state
                    .zopc
                    .get_rankings(parsed_metric, parsed_period, None)
                    .await
                    .map_err(format_zopc_error)?;
                return Ok(RankingsBundleResponse { ranking, me: None });
            }
            Err(err) => return Err(format_zopc_error(err)),
        }
    }

    let ranking = state
        .zopc
        .get_rankings(parsed_metric, parsed_period, None)
        .await
        .map_err(format_zopc_error)?;
    Ok(RankingsBundleResponse { ranking, me: None })
}

#[tauri::command]
async fn zopc_sync_usage(state: State<'_, AppState>) -> Result<SyncUsageResponse, String> {
    let snapshot = scan_usage_blocking().await?;
    if !state.session.is_joined() {
        return Ok(SyncUsageResponse {
            synced_at_ms: now_ms(),
            me: None,
        });
    }

    sync_snapshot_aggregates(&state, &snapshot, true)
        .await
        .map_err(format_zopc_error)?;

    let me = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.get_my_ranking(RankingPeriod::Day, &token).await }
        })
        .await
        .ok();
    if let Some(ref my_rank) = me {
        state
            .session
            .set_avatar_profile_version(my_rank.profile.avatar_profile_version.clone());
    }

    Ok(SyncUsageResponse {
        synced_at_ms: now_ms(),
        me,
    })
}

#[tauri::command]
async fn zopc_set_privacy(
    state: State<'_, AppState>,
    public_profile: bool,
) -> Result<OkResponse, String> {
    state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.set_privacy(public_profile, &token).await }
        })
        .await
        .map_err(format_zopc_error)?;
    Ok(OkResponse { ok: true })
}

#[tauri::command]
async fn zopc_leave_ranking(state: State<'_, AppState>) -> Result<OkResponse, String> {
    state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            async move { zopc.leave_ranking(&token).await }
        })
        .await
        .map_err(format_zopc_error)?;
    state.session.clear_session();
    state.clear_uploaded_fingerprints();
    Ok(OkResponse { ok: true })
}

#[tauri::command]
async fn zopc_update_nickname(
    state: State<'_, AppState>,
    nickname: String,
) -> Result<UpdateNicknameResponse, String> {
    let trimmed = nickname.trim();
    let char_count = trimmed.chars().count();
    if char_count == 0 || char_count > 24 {
        return Err("昵称长度需在 1 至 24 个字符之间".to_string());
    }

    let trimmed_owned = trimmed.to_string();
    let resp = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            let nick = trimmed_owned.clone();
            async move { zopc.update_nickname(&nick, &token).await }
        })
        .await
        .map_err(format_zopc_error)?;

    Ok(UpdateNicknameResponse {
        nickname: resp.nickname.unwrap_or(trimmed_owned),
    })
}

#[tauri::command]
async fn zopc_select_builtin_avatar(
    state: State<'_, AppState>,
    avatar_id: String,
) -> Result<SelectBuiltinAvatarResponse, String> {
    let expected_version = resolve_avatar_profile_version(&state)
        .await
        .map_err(format_zopc_error)?;

    let first_attempt = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = state.zopc.clone();
            let id = avatar_id.clone();
            let version = expected_version.clone();
            async move { zopc.select_builtin_avatar(&id, &version, &token).await }
        })
        .await;

    let result = match first_attempt {
        Ok(res) => res,
        Err(err) if is_profile_conflict(&err) => {
            let fresh_version = refresh_avatar_profile_version(&state)
                .await
                .map_err(format_zopc_error)?;
            state
                .session
                .authorized(&state.zopc, |token| {
                    let zopc = state.zopc.clone();
                    let id = avatar_id.clone();
                    let version = fresh_version.clone();
                    async move { zopc.select_builtin_avatar(&id, &version, &token).await }
                })
                .await
                .map_err(format_zopc_error)?
        }
        Err(err) => return Err(format_zopc_error(err)),
    };

    state
        .session
        .set_avatar_profile_version(result.profile_version.clone());

    Ok(SelectBuiltinAvatarResponse {
        profile_version: result.profile_version,
        avatar_ref: result.avatar_ref,
    })
}

#[tauri::command]
async fn zopc_upload_custom_avatar(
    state: State<'_, AppState>,
    png_base64: String,
) -> Result<UploadCustomAvatarResponse, String> {
    let png_bytes = ZopcClient::decode_png_base64(&png_base64).map_err(format_zopc_error)?;
    if png_bytes.len() > MAX_AVATAR_BYTES {
        return Err("头像文件超过 4 MB 上限".to_string());
    }
    let (width, height) = parse_png_dimensions(&png_bytes)?;

    let png_bytes = Arc::new(png_bytes);

    let expected_version = resolve_avatar_profile_version(&state)
        .await
        .map_err(format_zopc_error)?;

    let first_attempt = state
        .session
        .authorized(&state.zopc, |token| {
            let zopc = Arc::clone(&state.zopc);
            let bytes = Arc::clone(&png_bytes);
            let version = expected_version.clone();
            async move {
                zopc.upload_custom_avatar_png(&bytes, width, height, &version, &token)
                    .await
            }
        })
        .await;

    let result = match first_attempt {
        Ok(res) => res,
        Err(err) if is_profile_conflict(&err) => {
            let fresh_version = refresh_avatar_profile_version(&state)
                .await
                .map_err(format_zopc_error)?;
            state
                .session
                .authorized(&state.zopc, |token| {
                    let zopc = Arc::clone(&state.zopc);
                    let bytes = Arc::clone(&png_bytes);
                    let version = fresh_version.clone();
                    async move {
                        zopc.upload_custom_avatar_png(&bytes, width, height, &version, &token)
                            .await
                    }
                })
                .await
                .map_err(format_zopc_error)?
        }
        Err(err) => return Err(format_zopc_error(err)),
    };

    let avatar_url = result.avatar_url();
    state
        .session
        .set_avatar_profile_version(result.profile_version.clone());

    Ok(UploadCustomAvatarResponse {
        profile_version: result.profile_version,
        avatar_ref: result.avatar_ref,
        avatar_url,
    })
}

#[tauri::command]
async fn open_dashboard_window(app: AppHandle) -> Result<(), String> {
    open_window_by_label(&app, DASHBOARD_LABEL)
}

#[tauri::command]
async fn open_leaderboard_window(app: AppHandle) -> Result<(), String> {
    open_window_by_label(&app, LEADERBOARD_LABEL)
}

pub(crate) async fn run_update_check(
    app: &AppHandle,
    state: &AppState,
    force: bool,
) -> Result<UpdateCheckResult, String> {
    if !force {
        let now = now_ms();
        if let Ok(guard) = state.update_cache.lock() {
            if let Some(cached) = guard.as_ref() {
                if now.saturating_sub(cached.checked_at_ms) < UPDATE_CACHE_TTL_MS {
                    return Ok(cached.clone());
                }
            }
        }
    }

    let result = check_for_update().await.map_err(|e| e.to_string())?;
    if let Ok(mut guard) = state.update_cache.lock() {
        *guard = Some(result.clone());
    }
    if result.update_available {
        if let Some(tray) = app.tray_by_id(TRAY_ID) {
            let _ = tray.set_tooltip(Some(format!(
                "TokenMini · 有新版本 v{}",
                result.latest_version
            )));
        }
        let _ = app.emit(EVENT_UPDATE_AVAILABLE, &result);
    }
    Ok(result)
}

#[tauri::command]
async fn check_app_update(
    app: AppHandle,
    state: State<'_, AppState>,
    force: Option<bool>,
) -> Result<UpdateCheckResult, String> {
    run_update_check(&app, &state, force.unwrap_or(false)).await
}

#[tauri::command]
async fn open_external_url(app: AppHandle, url: String) -> Result<(), String> {
    if !is_allowed_external_url(&url) {
        return Err("仅允许打开 TokenMini 官方链接".to_string());
    }
    app.opener()
        .open_url(url, None::<&str>)
        .map_err(|e| format!("无法打开浏览器链接: {e}"))
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    let state = AppState::new().expect("failed to initialize TokenMini application state");

    let app = tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_shell::init())
        .manage(state)
        .setup(|app| {
            windows::setup_tray(app)?;
            let app_handle = app.handle().clone();
            tauri::async_runtime::spawn(async move {
                tokio::time::sleep(Duration::from_secs(AUTO_SYNC_INITIAL_DELAY_SECS)).await;
                loop {
                    let state = app_handle.state::<AppState>();
                    if state.is_exiting() {
                        break;
                    }
                    if state.session.is_joined() {
                        if let Ok(snapshot) = scan_usage_blocking().await {
                            let _ = sync_snapshot_aggregates(&state, &snapshot, false).await;
                        }
                    }
                    tokio::time::sleep(Duration::from_secs(AUTO_SYNC_INTERVAL_SECS)).await;
                }
            });
            let update_handle = app.handle().clone();
            tauri::async_runtime::spawn(async move {
                tokio::time::sleep(Duration::from_secs(UPDATE_CHECK_INITIAL_DELAY_SECS)).await;
                loop {
                    let state = update_handle.state::<AppState>();
                    if state.is_exiting() {
                        break;
                    }
                    let _ = run_update_check(&update_handle, &state, true).await;
                    tokio::time::sleep(Duration::from_secs(UPDATE_CHECK_INTERVAL_SECS)).await;
                }
            });
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            scan_usage,
            get_session_status,
            zopc_send_otp,
            zopc_verify_otp,
            zopc_special_login,
            zopc_get_rankings,
            zopc_sync_usage,
            zopc_set_privacy,
            zopc_leave_ranking,
            zopc_update_nickname,
            zopc_select_builtin_avatar,
            zopc_upload_custom_avatar,
            open_dashboard_window,
            open_leaderboard_window,
            check_app_update,
            open_external_url,
        ])
        .build(tauri::generate_context!())
        .expect("error while building TokenMini Tauri application");

    app.run(|app_handle, event| match event {
        // Low-memory close-to-tray: closing all WebView windows destroys their renderer processes
        // while keeping the lightweight Rust tray process resident (~20 MB).
        RunEvent::ExitRequested { code, api, .. } => {
            let state = app_handle.state::<AppState>();
            if code.is_none() && !state.is_exiting() {
                api.prevent_exit();
            }
        }
        #[cfg(target_os = "macos")]
        RunEvent::Reopen {
            has_visible_windows: false,
            ..
        } => {
            let _ = open_window_by_label(app_handle, DASHBOARD_LABEL);
        }
        _ => {}
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_valid_png_ihdr_dimensions() {
        let mut png = Vec::new();
        png.extend_from_slice(b"\x89PNG\r\n\x1a\n");
        png.extend_from_slice(&13u32.to_be_bytes());
        png.extend_from_slice(b"IHDR");
        png.extend_from_slice(&512u32.to_be_bytes());
        png.extend_from_slice(&512u32.to_be_bytes());
        assert_eq!(parse_png_dimensions(&png).unwrap(), (512, 512));
    }

    #[test]
    fn rejects_non_png_payloads() {
        assert!(parse_png_dimensions(b"not a png").is_err());
    }
}
