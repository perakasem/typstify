use base64::Engine;
use serde::Serialize;
use typst::diag::SourceDiagnostic;
use typst::syntax::Source;
use typst::World;

use crate::world::TypstWorld;

#[derive(Serialize)]
pub struct RenderResult {
    /// Base64-encoded PNG data URIs for each page.
    pub pages: Vec<String>,
    /// Compilation warnings/errors as human-readable strings.
    pub diagnostics: Vec<DiagnosticMsg>,
    pub success: bool,
}

#[derive(Serialize)]
pub struct DiagnosticMsg {
    pub severity: String, // "error" | "warning"
    pub message: String,
    pub span: Option<String>,
}

fn format_diagnostic(d: &SourceDiagnostic, world: &TypstWorld) -> DiagnosticMsg {
    let severity = match d.severity {
        typst::diag::Severity::Error => "error",
        typst::diag::Severity::Warning => "warning",
    }
    .to_string();

    let message = d.message.to_string();

    let span = d.span.id().and_then(|id| {
        world.source(id).ok().map(|src: Source| {
            let line = src.range(d.span)
                .and_then(|r| src.byte_to_line(r.start))
                .unwrap_or(0);
            format!("line {}", line + 1)
        })
    });

    DiagnosticMsg {
        severity,
        message,
        span,
    }
}

/// Compile a Typst snippet and render all pages as base64 PNG strings.
pub fn compile_and_render(
    world: &TypstWorld,
    source: &str,
    pixel_per_pt: f32,
) -> RenderResult {
    world.set_source(source);

    let compiled = typst::compile(world);
    let (doc_opt, diagnostics_raw) = match compiled {
        typst::diag::Warned { output, warnings } => match output {
            Ok(doc) => (Some(doc), warnings),
            Err(errors) => {
                let mut diags: Vec<DiagnosticMsg> = errors
                    .iter()
                    .map(|e| format_diagnostic(e, world))
                    .collect();
                let warn_diags: Vec<DiagnosticMsg> = warnings
                    .iter()
                    .map(|w| format_diagnostic(w, world))
                    .collect();
                diags.extend(warn_diags);
                return RenderResult {
                    pages: vec![],
                    diagnostics: diags,
                    success: false,
                };
            }
        },
    };

    let doc: typst::layout::PagedDocument = doc_opt.unwrap();

    let warnings: Vec<DiagnosticMsg> = diagnostics_raw
        .iter()
        .map(|w| format_diagnostic(w, world))
        .collect();

    let mut pages = Vec::new();

    for page in &doc.pages {
        let pixmap = typst_render::render(page, pixel_per_pt);
        let png_bytes = pixmap
            .encode_png()
            .unwrap_or_default();
        let b64 = base64::engine::general_purpose::STANDARD.encode(&png_bytes);
        pages.push(format!("data:image/png;base64,{b64}"));
    }

    RenderResult {
        pages,
        diagnostics: warnings,
        success: true,
    }
}
