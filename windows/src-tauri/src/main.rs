//! kopi for Windows: a see-through window over the desktop that ignores the mouse, an app window for
//! choosing styles and settings, and a tray menu.

// No console window beside the app.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use std::sync::Mutex;
use std::time::Duration;

use tauri::menu::{Menu, MenuItem, PredefinedMenuItem, Submenu};
use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};
use tauri::{AppHandle, Emitter, Manager, WebviewWindow, WindowEvent};
use tauri_plugin_autostart::ManagerExt as _;
use tauri_plugin_global_shortcut::{GlobalShortcutExt as _, ShortcutState};
use tauri_plugin_opener::OpenerExt as _;

/// Passed by the sign-in entry, so kopi starts quietly in the tray.
const HIDDEN: &str = "--hidden";

const STYLES: [(&str, &str); 10] = [
    ("automatic", "Automatic"),
    ("messages", "Messages"),
    ("river", "Lotus river"),
    ("constellation", "Constellation"),
    ("flight", "Fly-through"),
    ("orbit", "Orbit"),
    ("cut", "Cut sheet"),
    ("rings", "Ring around"),
    ("lens", "Lens stack"),
    ("wall", "Word wall"),
];

/// What each shortcut asks the overlay to do.
const SHORTCUTS: [(&str, &str); 3] =
    [("ctrl+alt+l", "toggle"), ("ctrl+alt+n", "next"), ("ctrl+alt+e", "edge")];

/// The display chosen for the lyrics. Empty means the main one.
#[derive(Default)]
struct Display(Mutex<String>);

/// How often the app window is checked for being in front.
const FRONT_CHECK: Duration = Duration::from_millis(250);
/// Every so many of those, the overlay is also checked against the displays and the taskbar.
const CHECKS_PER_PLACEMENT: u32 = 8;

#[tauri::command(async)]
fn now_playing() -> Result<Option<kopi_media::Track>, String> {
    kopi_media::now_playing()
}

#[tauri::command(async)]
fn cover(title: String) -> Result<tauri::ipc::Response, String> {
    kopi_media::cover(&title).map(tauri::ipc::Response::new)
}

#[tauri::command(async)]
fn control(action: String) -> Result<(), String> {
    kopi_media::control(&action)
}

#[tauri::command]
fn monitors(app: AppHandle) -> Result<Vec<String>, String> {
    let list = app.available_monitors().map_err(|error| error.to_string())?;
    Ok(list.iter().filter_map(|monitor| monitor.name().cloned()).collect())
}

/// Puts the overlay on the named display, or the main one.
#[tauri::command]
fn set_display(app: AppHandle, name: String) -> Result<(), String> {
    *app.state::<Display>().0.lock().expect("the display name") = name;
    place_overlay(&app).map_err(|error| error.to_string())
}

fn place_overlay(app: &AppHandle) -> tauri::Result<()> {
    let name = app.state::<Display>().0.lock().expect("the display name").clone();
    let Some(window) = app.get_webview_window("overlay") else { return Ok(()) };
    let named = app
        .available_monitors()?
        .into_iter()
        .find(|monitor| monitor.name().is_some_and(|n| *n == name));
    let monitor = match named {
        Some(monitor) => Some(monitor),
        None => app.primary_monitor()?,
    };
    if let Some(monitor) = monitor {
        // Only the working area: the taskbar and kopi's tray icon always stay in view, so there
        // is always a way to turn lyrics off.
        let area = monitor.work_area();
        if window.outer_position()? != area.position {
            window.set_position(area.position)?;
        }
        // One pixel short, in case the area is the whole screen: a window covering all of it is
        // treated as a full-screen app, which silences notifications.
        let mut size = area.size;
        size.height = size.height.saturating_sub(1);
        if window.inner_size()? != size {
            window.set_size(size)?;
        }
    }
    Ok(())
}

/// Turns the keyboard shortcuts on or off. Says which could not be taken by kopi.
#[tauri::command]
fn set_shortcuts(app: AppHandle, on: bool) -> Result<(), String> {
    let shortcuts = app.global_shortcut();
    shortcuts.unregister_all().map_err(|error| error.to_string())?;
    if !on {
        return Ok(());
    }
    let mut taken = Vec::new();
    for (keys, action) in SHORTCUTS {
        let registered = shortcuts.on_shortcut(keys, move |app, _, event| {
            if event.state == ShortcutState::Pressed {
                let _ = app.emit_to("overlay", "action", action);
            }
        });
        if registered.is_err() {
            taken.push(keys);
        }
    }
    if taken.is_empty() {
        Ok(())
    } else {
        Err(format!("Another app is already using {}.", taken.join(", ")))
    }
}

#[tauri::command]
fn autostart(app: AppHandle) -> Result<bool, String> {
    app.autolaunch().is_enabled().map_err(|error| error.to_string())
}

#[tauri::command]
fn set_autostart(app: AppHandle, on: bool) -> Result<(), String> {
    let launcher = app.autolaunch();
    if on { launcher.enable() } else { launcher.disable() }.map_err(|error| error.to_string())
}

#[tauri::command]
fn version(app: AppHandle) -> String {
    app.package_info().version.to_string()
}

/// Puts the app window away, to show the lyrics on the desktop.
#[tauri::command]
fn step_aside(app: AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.minimize();
        let _ = app.emit_to("overlay", "browsing", false);
    }
}

/// Opens kopi's releases page. The address is fixed here, so the page cannot ask for another.
#[tauri::command]
fn open_downloads(app: AppHandle) -> Result<(), String> {
    app.opener()
        .open_url("https://github.com/amnotpopichu/kopi/releases", None::<&str>)
        .map_err(|error| error.to_string())
}

/// Whether the app window is the one being used.
///
/// Asked of Windows itself: its focus events are unreliable for a window holding a web view, and
/// one missed event would leave the lyrics hidden.
fn app_in_front(app: &AppHandle) -> bool {
    app.get_webview_window("main").is_some_and(|window| {
        window.is_visible().unwrap_or(false)
            && !window.is_minimized().unwrap_or(false)
            && is_foreground(&window)
    })
}

#[cfg(windows)]
fn is_foreground(window: &WebviewWindow) -> bool {
    #[link(name = "user32")]
    extern "system" {
        fn GetForegroundWindow() -> *mut std::ffi::c_void;
    }
    // SAFETY: it takes nothing and only returns a handle, which is compared and never used.
    window.hwnd().is_ok_and(|own| own.0 == unsafe { GetForegroundWindow() })
}

#[cfg(not(windows))]
fn is_foreground(window: &WebviewWindow) -> bool {
    window.is_focused().unwrap_or(false)
}

fn show_app(app: &AppHandle) {
    if let Some(window) = app.get_webview_window("main") {
        let _ = window.unminimize();
        let _ = window.show();
        let _ = window.set_focus();
    }
}

fn main() {
    tauri::Builder::default()
        // Opening kopi again brings up the window of the copy already running.
        .plugin(tauri_plugin_single_instance::init(|app, _, _| show_app(app)))
        .plugin(tauri_plugin_autostart::Builder::new().args([HIDDEN]).build())
        .plugin(tauri_plugin_global_shortcut::Builder::new().build())
        .plugin(tauri_plugin_opener::init())
        .manage(Display::default())
        .invoke_handler(tauri::generate_handler![
            now_playing, cover, control, monitors, set_display, set_shortcuts, autostart, set_autostart,
            version, open_downloads, step_aside
        ])
        .on_window_event(|window, event| {
            if window.label() != "main" {
                return;
            }
            // Closing the app window leaves kopi running in the tray.
            if let WindowEvent::CloseRequested { api, .. } = event {
                api.prevent_close();
                let _ = window.hide();
                let _ = window.app_handle().emit_to("overlay", "browsing", false);
            }
        })
        .setup(|app| {
            let handle = app.handle().clone();
            place_overlay(&handle)?;
            let overlay = app.get_webview_window("overlay").expect("the overlay window");
            overlay.set_ignore_cursor_events(true)?;
            overlay.show()?;

            let watched = handle.clone();
            std::thread::spawn(move || {
                for check in 1u32.. {
                    std::thread::sleep(FRONT_CHECK);
                    // The lyrics step aside while the app window is being used, so they never
                    // cover it. Said every time, so the overlay cannot miss it.
                    let _ = watched.emit_to("overlay", "browsing", app_in_front(&watched));
                    // Displays are unplugged and resized, and the taskbar moves, with no event to
                    // say so. A display caught mid-change is tried again at the next check.
                    if check % CHECKS_PER_PLACEMENT == 0 {
                        let _ = place_overlay(&watched);
                    }
                }
            });

            let mut styles = Vec::new();
            for (id, name) in STYLES {
                styles.push(MenuItem::with_id(app, id, name, true, None::<&str>)?);
            }
            let styles: Vec<&dyn tauri::menu::IsMenuItem<_>> =
                styles.iter().map(|item| item as &dyn tauri::menu::IsMenuItem<_>).collect();
            let menu = Menu::with_items(
                app,
                &[
                    &MenuItem::with_id(app, "open", "Open kopi", true, None::<&str>)?,
                    &MenuItem::with_id(app, "toggle", "Show or hide lyrics", true, None::<&str>)?,
                    &Submenu::with_items(app, "Style", true, &styles)?,
                    &PredefinedMenuItem::separator(app)?,
                    &MenuItem::with_id(app, "quit", "Quit kopi", true, None::<&str>)?,
                ],
            )?;
            TrayIconBuilder::new()
                .icon(app.default_window_icon().expect("an app icon").clone())
                .tooltip("kopi")
                .menu(&menu)
                .show_menu_on_left_click(false)
                .on_tray_icon_event(|tray, event| {
                    if let TrayIconEvent::Click {
                        button: MouseButton::Left,
                        button_state: MouseButtonState::Up,
                        ..
                    } = event
                    {
                        show_app(tray.app_handle());
                    }
                })
                .on_menu_event(|app, event| match event.id().as_ref() {
                    "open" => show_app(app),
                    "quit" => app.exit(0),
                    action => {
                        let _ = app.emit_to("overlay", "action", action);
                    }
                })
                .build(app)?;

            if !std::env::args().any(|argument| argument == HIDDEN) {
                show_app(&handle);
            }
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("kopi could not start");
}
