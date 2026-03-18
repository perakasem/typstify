pub mod render;
pub mod world;

// The Tauri command handlers and app entry point are only compiled when the
// "tauri-app" feature is enabled.  Building with --no-default-features lets
// the typstify-server binary compile without the Tauri build machinery.
#[cfg(feature = "tauri-app")]
mod tauri_app {
    use base64::Engine;
    use once_cell::sync::Lazy;
    use parking_lot::Mutex;

    use super::render::{compile_and_render, RenderResult};
    use super::world::{TypstWorld, BUNDLED_PACKAGES};

    /// Global world — reused across renders to benefit from font caching.
    static WORLD: Lazy<Mutex<TypstWorld>> = Lazy::new(|| Mutex::new(TypstWorld::new()));

    #[tauri::command]
    pub fn render_typst(source: String, pixel_per_pt: Option<f32>) -> RenderResult {
        let ppi = pixel_per_pt.unwrap_or(144.0);
        let world = WORLD.lock();
        compile_and_render(&world, &source, ppi)
    }

    #[tauri::command]
    pub fn save_png(path: String, data_url: String) -> Result<(), String> {
        let b64 = data_url
            .split_once(",")
            .map(|(_, b)| b)
            .ok_or("Invalid data URL")?;
        let bytes = base64::engine::general_purpose::STANDARD
            .decode(b64)
            .map_err(|e| e.to_string())?;
        std::fs::write(&path, &bytes).map_err(|e| e.to_string())
    }

    #[tauri::command]
    pub fn bundled_packages() -> Vec<(String, String)> {
        BUNDLED_PACKAGES
            .iter()
            .map(|(n, v)| (n.to_string(), v.to_string()))
            .collect()
    }

    #[cfg_attr(mobile, tauri::mobile_entry_point)]
    pub fn run() {
        tauri::Builder::default()
            .plugin(tauri_plugin_dialog::init())
            .plugin(tauri_plugin_clipboard_manager::init())
            .invoke_handler(tauri::generate_handler![
                render_typst,
                save_png,
                bundled_packages,
            ])
            .run(tauri::generate_context!())
            .expect("error while running typstify");
    }
}

#[cfg(feature = "tauri-app")]
pub use tauri_app::run;
