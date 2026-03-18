use std::collections::HashMap;
use std::path::PathBuf;

use chrono::Datelike;
use parking_lot::Mutex;
use typst::diag::{FileError, FileResult, PackageError, PackageResult};
use typst::foundations::{eco_format, Bytes, Datetime};
use typst::syntax::package::PackageSpec;
use typst::syntax::{FileId, Source, VirtualPath};
use typst::text::{Font, FontBook};
use typst::utils::LazyHash;
use typst::{Library, World};

/// Packages that are pre-warmed / advertised as built-in.
/// They download transparently on first import.
pub const BUNDLED_PACKAGES: &[(&str, &str)] = &[
    ("cetz", "0.3.2"),
    ("fletcher", "0.5.7"),
    ("plotst", "0.2.0"),
    ("tablex", "0.0.9"),
    ("codelst", "2.0.2"),
    ("showybox", "2.0.4"),
    ("codly", "1.2.0"),
    ("algo", "0.3.4"),
    ("diagraph", "0.3.2"),
];

fn cache_dir() -> PathBuf {
    dirs::cache_dir()
        .unwrap_or_else(|| PathBuf::from("."))
        .join("typstify")
        .join("packages")
}

/// Downloads and extracts a package to the cache directory, returns the package root path.
fn fetch_package(spec: &PackageSpec) -> PackageResult<PathBuf> {
    let dest = cache_dir()
        .join("preview")
        .join(spec.name.as_str())
        .join(spec.version.to_string());

    if dest.exists() {
        return Ok(dest);
    }

    // Construct the tarball URL.
    let url = format!(
        "https://packages.typst.org/preview/{}-{}.tar.gz",
        spec.name, spec.version
    );

    let resp = ureq::get(&url)
        .call()
        .map_err(|e| PackageError::NetworkFailed(Some(eco_format!("{e}"))))?;

    if resp.status() != 200 {
        return Err(PackageError::NotFound(spec.clone()));
    }

    let mut bytes = Vec::new();
    resp.into_reader()
        .read_to_end(&mut bytes)
        .map_err(|e| PackageError::NetworkFailed(Some(eco_format!("{e}"))))?;

    // Decompress and extract.
    std::fs::create_dir_all(&dest)
        .map_err(|e| PackageError::Other(Some(eco_format!("{e}"))))?;

    let cursor = std::io::Cursor::new(bytes);
    let gz = flate2::read::GzDecoder::new(cursor);
    let mut archive = tar::Archive::new(gz);

    archive
        .unpack(&dest)
        .map_err(|e| PackageError::MalformedArchive(Some(eco_format!("{e}"))))?;

    Ok(dest)
}

pub struct TypstWorld {
    library: LazyHash<Library>,
    book: LazyHash<FontBook>,
    fonts: Vec<Font>,
    /// The current source snippet (always the "main" file).
    source: Mutex<Source>,
    /// Cache of resolved package paths.
    pkg_cache: Mutex<HashMap<String, PathBuf>>,
}

impl TypstWorld {
    pub fn new() -> Self {
        let mut book = FontBook::new();
        let mut fonts = Vec::new();

        // Load embedded Typst fonts (Latin Modern, DejaVu, etc.)
        for data in typst_assets::fonts() {
            let buffer = Bytes::new(data);
            for font in Font::iter(buffer) {
                book.push(font.info().clone());
                fonts.push(font);
            }
        }

        // Also load macOS system fonts so user fonts are available.
        let font_dirs = [
            "/System/Library/Fonts",
            "/Library/Fonts",
        ];
        for dir in &font_dirs {
            if let Ok(entries) = std::fs::read_dir(dir) {
                for entry in entries.flatten() {
                    let path = entry.path();
                    let ext = path.extension().and_then(|e| e.to_str()).unwrap_or("");
                    if matches!(ext, "ttf" | "otf" | "ttc" | "otc") {
                        if let Ok(data) = std::fs::read(&path) {
                            let buffer = Bytes::new(data);
                            for font in Font::iter(buffer) {
                                book.push(font.info().clone());
                                fonts.push(font);
                            }
                        }
                    }
                }
            }
        }

        let main_id = FileId::new(None, VirtualPath::new("/main.typ"));
        let source = Source::new(main_id, String::new());

        Self {
            library: LazyHash::new(Library::default()),
            book: LazyHash::new(book),
            fonts,
            source: Mutex::new(source),
            pkg_cache: Mutex::new(HashMap::new()),
        }
    }

    /// Replace the current snippet source.
    pub fn set_source(&self, text: &str) {
        let main_id = FileId::new(None, VirtualPath::new("/main.typ"));
        *self.source.lock() = Source::new(main_id, text.to_string());
    }

    fn main_id(&self) -> FileId {
        self.source.lock().id()
    }

    fn resolve_package(&self, spec: &PackageSpec) -> PackageResult<PathBuf> {
        let key = format!("{}/{}/{}", spec.namespace, spec.name, spec.version);
        {
            let cache = self.pkg_cache.lock();
            if let Some(path) = cache.get(&key) {
                return Ok(path.clone());
            }
        }
        let path = fetch_package(spec)?;
        self.pkg_cache.lock().insert(key, path.clone());
        Ok(path)
    }
}

impl World for TypstWorld {
    fn library(&self) -> &LazyHash<Library> {
        &self.library
    }

    fn book(&self) -> &LazyHash<FontBook> {
        &self.book
    }

    fn main(&self) -> FileId {
        self.main_id()
    }

    fn source(&self, id: FileId) -> FileResult<Source> {
        if id == self.main_id() {
            return Ok(self.source.lock().clone());
        }

        if let Some(spec) = id.package() {
            let pkg_dir = self
                .resolve_package(spec)
                .map_err(|e| FileError::Package(e))?;
            let path = pkg_dir.join(id.vpath().as_rootless_path());
            let text = std::fs::read_to_string(&path).map_err(|e| {
                if e.kind() == std::io::ErrorKind::NotFound {
                    FileError::NotFound(path.clone())
                } else {
                    FileError::AccessDenied
                }
            })?;
            return Ok(Source::new(id, text));
        }

        Err(FileError::NotFound(id.vpath().as_rootless_path().into()))
    }

    fn file(&self, id: FileId) -> FileResult<Bytes> {
        if let Some(spec) = id.package() {
            let pkg_dir = self
                .resolve_package(spec)
                .map_err(|e| FileError::Package(e))?;
            let path = pkg_dir.join(id.vpath().as_rootless_path());
            let data = std::fs::read(&path).map_err(|e| {
                if e.kind() == std::io::ErrorKind::NotFound {
                    FileError::NotFound(path.clone())
                } else {
                    FileError::AccessDenied
                }
            })?;
            return Ok(Bytes::new(data));
        }

        Err(FileError::NotFound(id.vpath().as_rootless_path().into()))
    }

    fn font(&self, index: usize) -> Option<Font> {
        self.fonts.get(index).cloned()
    }

    fn today(&self, offset: Option<i64>) -> Option<Datetime> {
        let now = chrono::Local::now();
        let adjusted = match offset {
            Some(h) => {
                let utc = now.with_timezone(&chrono::Utc);
                let offset_dur = chrono::Duration::hours(h);
                (utc + offset_dur).naive_local()
            }
            None => now.naive_local(),
        };
        Datetime::from_ymd(
            adjusted.year(),
            adjusted.month() as u8,
            adjusted.day() as u8,
        )
    }
}
