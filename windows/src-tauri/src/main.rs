//! kopi for Windows: a see-through window over the desktop that ignores the mouse, and a tray menu.

// No console window beside the app.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use tauri::menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem};
use tauri::tray::TrayIconBuilder;
use tauri::{Emitter, Manager};

#[tauri::command(async)]
fn now_playing() -> Result<Option<kopi_media::Track>, String> {
    kopi_media::now_playing()
}

const STYLES: [(&str, &str); 3] = [("messages", "Messages"), ("cut", "Cut sheet"), ("rings", "Ring around")];

fn main() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![now_playing])
        .setup(|app| {
            let window = app.get_webview_window("overlay").expect("the overlay window");
            if let Some(monitor) = window.primary_monitor()? {
                window.set_position(*monitor.position())?;
                // One pixel short of full height: a window covering the whole screen is treated as a
                // full-screen app, which hides the taskbar and silences notifications.
                let mut size = *monitor.size();
                size.height = size.height.saturating_sub(1);
                window.set_size(size)?;
            }
            window.set_ignore_cursor_events(true)?;
            window.show()?;

            let show = CheckMenuItem::with_id(app, "show", "Show lyrics", true, true, None::<&str>)?;
            let mut styles = Vec::new();
            for (id, name) in STYLES {
                styles.push(MenuItem::with_id(app, id, name, true, None::<&str>)?);
            }
            let quit = MenuItem::with_id(app, "quit", "Quit kopi", true, None::<&str>)?;
            let menu = Menu::with_items(
                app,
                &[
                    &show,
                    &PredefinedMenuItem::separator(app)?,
                    &styles[0],
                    &styles[1],
                    &styles[2],
                    &PredefinedMenuItem::separator(app)?,
                    &quit,
                ],
            )?;
            TrayIconBuilder::new()
                .icon(app.default_window_icon().expect("an app icon").clone())
                .tooltip("kopi")
                .menu(&menu)
                .on_menu_event(move |app, event| {
                    let Some(window) = app.get_webview_window("overlay") else { return };
                    match event.id().as_ref() {
                        "quit" => app.exit(0),
                        "show" => {
                            let wanted = show.is_checked().unwrap_or(true);
                            let _ = if wanted { window.show() } else { window.hide() };
                        }
                        style => {
                            let _ = app.emit("style", style);
                        }
                    }
                })
                .build(app)?;
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("kopi could not start");
}
