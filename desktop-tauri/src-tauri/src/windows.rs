use std::sync::atomic::Ordering;
use std::time::{SystemTime, UNIX_EPOCH};

use tauri::image::Image;
use tauri::menu::{Menu, MenuItem, PredefinedMenuItem};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::{App, AppHandle, Emitter, Manager, PhysicalPosition, Rect, WebviewWindow, WebviewWindowBuilder, WindowEvent};

use crate::{run_update_check, AppState, EVENT_UPDATE_CHECK_RESULT};

pub const DASHBOARD_LABEL: &str = "dashboard";
pub const POPOVER_LABEL: &str = "popover";
pub const LEADERBOARD_LABEL: &str = "leaderboard";

pub const TRAY_ID: &str = "tokenmini-tray";
const MENU_OPEN_DASHBOARD: &str = "open-dashboard";
const MENU_OPEN_LEADERBOARD: &str = "open-leaderboard";
const MENU_CHECK_UPDATE: &str = "check-update";
const MENU_QUIT: &str = "quit";

/// Debounce window (ms) preventing tray click from immediately reopening a popover
/// that was just closed by focus-loss from that same click.
const POPOVER_BLUR_DEBOUNCE_MS: i64 = 240;

pub fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

/// Configure the persistent system tray icon and context menu.
pub fn setup_tray(app: &App) -> tauri::Result<()> {
    let open_dashboard = MenuItem::with_id(app, MENU_OPEN_DASHBOARD, "打开中控台", true, None::<&str>)?;
    let open_leaderboard = MenuItem::with_id(app, MENU_OPEN_LEADERBOARD, "消耗排行", true, None::<&str>)?;
    let check_update = MenuItem::with_id(app, MENU_CHECK_UPDATE, "检查更新", true, None::<&str>)?;
    let separator = PredefinedMenuItem::separator(app)?;
    let quit = MenuItem::with_id(app, MENU_QUIT, "退出 TokenMini", true, None::<&str>)?;

    let menu = Menu::with_items(
        app,
        &[&open_dashboard, &open_leaderboard, &check_update, &separator, &quit],
    )?;

    let tray_icon = Image::from_bytes(include_bytes!("../icons/tray.png"))
        .or_else(|_| {
            app.default_window_icon()
                .cloned()
                .ok_or_else(|| tauri::Error::AssetNotFound("icons/tray.png".into()))
        })?;

    TrayIconBuilder::with_id(TRAY_ID)
        .icon(tray_icon)
        .tooltip("TokenMini")
        .menu(&menu)
        .show_menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id().as_ref() {
            MENU_OPEN_DASHBOARD => {
                let _ = open_window_by_label(app, DASHBOARD_LABEL);
            }
            MENU_OPEN_LEADERBOARD => {
                let _ = open_window_by_label(app, LEADERBOARD_LABEL);
            }
            MENU_CHECK_UPDATE => {
                let _ = open_window_by_label(app, DASHBOARD_LABEL);
                let handle = app.clone();
                tauri::async_runtime::spawn(async move {
                    let state = handle.state::<AppState>();
                    if let Ok(result) = run_update_check(&handle, &state, true).await {
                        let _ = handle.emit(EVENT_UPDATE_CHECK_RESULT, &result);
                    }
                });
            }
            MENU_QUIT => {
                let state = app.state::<AppState>();
                state.mark_exiting();
                app.exit(0);
            }
            _ => {}
        })
        .on_tray_icon_event(|tray, event| match event {
            TrayIconEvent::Click {
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                rect,
                ..
            } => {
                let app = tray.app_handle();
                let _ = toggle_popover(app, Some(rect));
            }
            TrayIconEvent::DoubleClick {
                button: MouseButton::Left,
                ..
            } => {
                let app = tray.app_handle();
                let _ = open_window_by_label(app, DASHBOARD_LABEL);
            }
            _ => {}
        })
        .build(app)?;

    Ok(())
}

/// Show an existing window or recreate it lazily from `tauri.conf.json`.
/// Closing Dashboard or Leaderboard destroys its WebView completely so idle tray memory stays minimal.
pub fn open_window_by_label(app: &AppHandle, label: &str) -> Result<(), String> {
    if label != POPOVER_LABEL {
        close_popover_if_open(app);
    }

    if let Some(window) = app.get_webview_window(label) {
        let _ = window.unminimize();
        let _ = window.show();
        let _ = window.set_focus();
        return Ok(());
    }

    let config = app
        .config()
        .app
        .windows
        .iter()
        .find(|w| w.label == label)
        .cloned()
        .ok_or_else(|| format!("未找到窗口配置: {label}"))?;

    let window = WebviewWindowBuilder::from_config(app, &config)
        .map_err(|e| format!("初始化窗口失败 ({label}): {e}"))?
        .visible(true)
        .build()
        .map_err(|e| format!("创建窗口失败 ({label}): {e}"))?;

    let _ = window.set_focus();
    Ok(())
}

/// Toggle the lightweight 360x600 tray popover window anchored near the system tray icon.
pub fn toggle_popover(app: &AppHandle, tray_rect: Option<Rect>) -> Result<(), String> {
    if let Some(existing) = app.get_webview_window(POPOVER_LABEL) {
        let _ = existing.close();
        return Ok(());
    }

    let state = app.state::<AppState>();
    let last_blur = state.last_popover_blur_ms.load(Ordering::Relaxed);
    if now_ms().saturating_sub(last_blur) < POPOVER_BLUR_DEBOUNCE_MS {
        return Ok(());
    }

    let config = app
        .config()
        .app
        .windows
        .iter()
        .find(|w| w.label == POPOVER_LABEL)
        .cloned()
        .ok_or_else(|| "未找到托盘弹窗配置".to_string())?;

    let window = WebviewWindowBuilder::from_config(app, &config)
        .map_err(|e| format!("初始化托盘弹窗失败: {e}"))?
        .visible(false)
        .build()
        .map_err(|e| format!("创建托盘弹窗失败: {e}"))?;

    position_popover_near_tray(&window, tray_rect);

    let app_handle = app.clone();
    let weak_label = POPOVER_LABEL.to_string();
    window.on_window_event(move |event| {
        if let WindowEvent::Focused(false) = event {
            let state = app_handle.state::<AppState>();
            state.last_popover_blur_ms.store(now_ms(), Ordering::Relaxed);
            if let Some(win) = app_handle.get_webview_window(&weak_label) {
                let _ = win.close();
            }
        }
    });

    let _ = window.show();
    let _ = window.set_focus();
    Ok(())
}

fn close_popover_if_open(app: &AppHandle) {
    if let Some(popover) = app.get_webview_window(POPOVER_LABEL) {
        let _ = popover.close();
    }
}

/// Anchor the 360x600 popover near the clicked tray icon while clamping to the monitor work area.
fn position_popover_near_tray(window: &WebviewWindow, tray_rect: Option<Rect>) {
    let scale = window.scale_factor().unwrap_or(1.0);
    let win_size = window
        .outer_size()
        .unwrap_or(tauri::PhysicalSize::new((360.0 * scale) as u32, (600.0 * scale) as u32));
    let win_w = win_size.width as i32;
    let win_h = win_size.height as i32;
    let margin = (8.0 * scale).round() as i32;

    let Some(rect) = tray_rect else {
        let _ = window.center();
        return;
    };

    let tray_pos = rect.position.to_physical::<i32>(scale);
    let tray_size = rect.size.to_physical::<u32>(scale);
    let tray_center_x = tray_pos.x + (tray_size.width as i32 / 2);
    let tray_center_y = tray_pos.y + (tray_size.height as i32 / 2);

    let monitor = window
        .available_monitors()
        .ok()
        .and_then(|monitors| {
            monitors.into_iter().find(|m| {
                let pos = m.position();
                let size = m.size();
                tray_center_x >= pos.x
                    && tray_center_x < pos.x + size.width as i32
                    && tray_center_y >= pos.y
                    && tray_center_y < pos.y + size.height as i32
            })
        })
        .or_else(|| window.primary_monitor().ok().flatten());

    let Some(monitor) = monitor else {
        let _ = window.center();
        return;
    };

    let work = monitor.work_area();
    let work_left = work.position.x;
    let work_top = work.position.y;
    let work_right = work_left + work.size.width as i32;
    let work_bottom = work_top + work.size.height as i32;
    let work_mid_y = work_top + (work.size.height as i32 / 2);

    // Center horizontally over the tray icon and clamp inside the work area.
    let desired_x = tray_center_x - (win_w / 2);
    let max_x = (work_right - win_w - margin).max(work_left + margin);
    let x = desired_x.clamp(work_left + margin, max_x);

    // Place below top menubar (macOS / top taskbar) or above bottom taskbar (Windows default).
    let desired_y = if tray_center_y < work_mid_y {
        (tray_pos.y + tray_size.height as i32 + margin).max(work_top + margin)
    } else {
        (tray_pos.y - win_h - margin).min(work_bottom - win_h - margin)
    };
    let max_y = (work_bottom - win_h - margin).max(work_top + margin);
    let y = desired_y.clamp(work_top + margin, max_y);

    let _ = window.set_position(PhysicalPosition::new(x, y));
}
