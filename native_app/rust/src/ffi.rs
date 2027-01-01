//! Interfaz C-ABI para conectar el motor Rust con Flutter/Dart mediante `dart:ffi`.
//! Todas las funciones devuelven un puntero `*mut c_char` con JSON UTF-8 que debe
//! liberarse desde Dart llamando a `nn_free_string`.

use std::collections::BTreeMap;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::panic::{catch_unwind, AssertUnwindSafe};

use serde::Serialize;

use crate::markdown_parser::parse_markdown_spans;
use crate::models::{ApiResponse, BootstrapPayload};
use crate::storage;
use crate::text_engine::compute_stats;
use crate::ENGINE_VERSION;

fn to_c_string(json: String) -> *mut c_char {
    CString::new(json)
        .unwrap_or_else(|_| {
            CString::new(r#"{"ok":false,"error":"Cadena JSON inválida."}"#)
                .expect("JSON estático válido")
        })
        .into_raw()
}

fn respond<T: Serialize>(result: Result<T, String>) -> *mut c_char {
    let envelope = match result {
        Ok(data) => ApiResponse::success(data),
        Err(message) => ApiResponse::failure(message),
    };
    let json = serde_json::to_string(&envelope)
        .unwrap_or_else(|e| format!(r#"{{"ok":false,"error":"{e}"}}"#));
    to_c_string(json)
}

unsafe fn read_c_str<'a>(ptr: *const c_char, field: &str) -> Result<&'a str, String> {
    if ptr.is_null() {
        return Err(format!("El parámetro '{field}' llegó nulo."));
    }
    CStr::from_ptr(ptr)
        .to_str()
        .map_err(|_| format!("El parámetro '{field}' no es UTF-8 válido."))
}

fn guard<F: FnOnce() -> *mut c_char>(f: F) -> *mut c_char {
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(ptr) => ptr,
        Err(_) => respond::<()>(Err("Fallo interno inesperado en el motor Rust.".into())),
    }
}

fn parse_paragraph_fonts(json_str: &str) -> Result<Option<BTreeMap<usize, String>>, String> {
    let trimmed = json_str.trim();
    if trimmed.is_empty() {
        return Ok(None);
    }
    let string_map: BTreeMap<String, String> = serde_json::from_str(trimmed)
        .map_err(|e| format!("Mapa de tipografías inválido: {e}"))?;
    let mut parsed = BTreeMap::new();
    for (key, value) in string_map {
        if let Ok(index) = key.parse::<usize>() {
            parsed.insert(index, value);
        }
    }
    Ok(Some(parsed))
}


/// Carga versión del motor, notas activas y papelera en una sola llamada FFI.
/// Reduce el coste de arranque eliminando llamadas paralelas e isolates extra.
#[no_mangle]
pub unsafe extern "C" fn nn_bootstrap(storage_dir: *const c_char) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let notes = storage::list_notes(dir).map_err(|e| e.to_string())?;
            let trash = storage::list_trash(dir).map_err(|e| e.to_string())?;
            Ok(BootstrapPayload {
                engine_version: ENGINE_VERSION.to_string(),
                notes,
                trash,
            })
        })();
        respond(res)
    })
}

#[no_mangle]
pub extern "C" fn nn_engine_version() -> *mut c_char {
    guard(|| respond(Ok(ENGINE_VERSION.to_string())))
}

#[no_mangle]
pub unsafe extern "C" fn nn_list_notes(storage_dir: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(storage_dir, "storage_dir")
            .and_then(|dir| storage::list_notes(dir).map_err(|e| e.to_string()));
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_get_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            storage::get_note(dir, id).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_create_note(
    storage_dir: *const c_char,
    title: *const c_char,
    content: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let note_title = read_c_str(title, "title")?;
            let note_content = read_c_str(content, "content")?;
            storage::create_note(dir, note_title, note_content).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

/// Actualiza título, contenido, fijado (-1 conservar, 0 desfijar, 1 fijar)
/// y tipografías por párrafo (`paragraph_fonts_json`: cadena vacía para conservar).
#[no_mangle]
pub unsafe extern "C" fn nn_update_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
    title: *const c_char,
    content: *const c_char,
    pinned: i32,
    paragraph_fonts_json: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            let note_title = read_c_str(title, "title")?;
            let note_content = read_c_str(content, "content")?;
            let fonts = if paragraph_fonts_json.is_null() {
                None
            } else {
                parse_paragraph_fonts(read_c_str(paragraph_fonts_json, "paragraph_fonts_json")?)?
            };
            let pin_opt = match pinned {
                0 => Some(false),
                1 => Some(true),
                _ => None,
            };
            storage::update_note(dir, id, note_title, note_content, pin_opt, fonts)
                .map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_delete_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
) -> *mut c_char {
    nn_trash_note(storage_dir, note_id)
}

#[no_mangle]
pub unsafe extern "C" fn nn_trash_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            storage::trash_note(dir, id).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_list_trash(storage_dir: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(storage_dir, "storage_dir")
            .and_then(|dir| storage::list_trash(dir).map_err(|e| e.to_string()));
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_restore_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            storage::restore_note(dir, id).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_permanently_delete_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            storage::permanently_delete_note(dir, id).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_empty_trash(storage_dir: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(storage_dir, "storage_dir")
            .and_then(|dir| storage::empty_trash(dir).map_err(|e| e.to_string()));
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_search_notes(
    storage_dir: *const c_char,
    query: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let q = read_c_str(query, "query")?;
            storage::search_notes(dir, q).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_compute_stats(content: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(content, "content").map(compute_stats);
        respond(res)
    })
}

/// Analiza Markdown en vivo y devuelve los rangos `FormatSpan` en unidades UTF-16.
#[no_mangle]
pub unsafe extern "C" fn nn_parse_markdown(content: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(content, "content").map(parse_markdown_spans);
        respond(res)
    })
}

#[no_mangle]
pub unsafe extern "C" fn nn_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}
