use std::io::{self, BufRead, Write};

fn main() {
    let world = typstify_lib::world::TypstWorld::new();
    let stdin = io::stdin();
    let mut stdout = io::stdout();

    for line in stdin.lock().lines() {
        let line = match line {
            Ok(l) => l,
            Err(_) => break,
        };
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }

        let req: serde_json::Value = match serde_json::from_str(trimmed) {
            Ok(v) => v,
            Err(e) => {
                let err = serde_json::json!({
                    "success": false,
                    "pages": [],
                    "diagnostics": [{"severity": "error", "message": format!("Bad request: {e}"), "span": null}]
                });
                writeln!(stdout, "{err}").ok();
                stdout.flush().ok();
                continue;
            }
        };

        let source = req["source"].as_str().unwrap_or("").to_string();
        let pixel_per_pt = req["pixel_per_pt"].as_f64().unwrap_or(2.0) as f32;

        let result = typstify_lib::render::compile_and_render(&world, &source, pixel_per_pt);
        match serde_json::to_string(&result) {
            Ok(json) => {
                writeln!(stdout, "{json}").ok();
                stdout.flush().ok();
            }
            Err(e) => eprintln!("Serialization error: {e}"),
        }
    }
}
