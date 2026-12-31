//! Interfaz C-ABI para conectar el motor Rust con Flutter/Dart mediante `dart:ffi`.
//! Todas las funciones devuelven un puntero `*mut c_char` con JSON UTF-8 que debe
//! liberarse desde Dart llamando a `nn_free_string`.
//! Se usa `catch_unwind` para impedir que cualquier panic cruce la frontera FFI.

use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::panic::{catch_unwind, AssertUnwindSafe};

use serde::Serialize;

use crate::models::ApiResponse;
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

/// Devuelve la versión actual del motor nativo Rust.
#[no_mangle]
pub extern "C" fn nn_engine_version() -> *mut c_char {
    guard(|| respond(Ok(ENGINE_VERSION.to_string())))
}

/// Lista los resúmenes de todas las notas almacenadas.
#[no_mangle]
pub unsafe extern "C" fn nn_list_notes(storage_dir: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(storage_dir, "storage_dir")
            .and_then(|dir| storage::list_notes(dir).map_err(|e| e.to_string()));
        respond(res)
    })
}

/// Carga una nota completa por ID.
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

/// Crea una nota nueva y la persiste en disco.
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

/// Actualiza título, contenido y fijado (`pinned`: -1 conservar, 0 desfijar, 1 fijar).
#[no_mangle]
pub unsafe extern "C" fn nn_update_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
    title: *const c_char,
    content: *const c_char,
    pinned: i32,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            let note_title = read_c_str(title, "title")?;
            let note_content = read_c_str(content, "content")?;
            let pin_opt = match pinned {
                0 => Some(false),
                1 => Some(true),
                _ => None,
            };
            storage::update_note(dir, id, note_title, note_content, pin_opt)
                .map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

/// Elimina una nota existente por ID.
#[no_mangle]
pub unsafe extern "C" fn nn_delete_note(
    storage_dir: *const c_char,
    note_id: *const c_char,
) -> *mut c_char {
    guard(|| {
        let res = (|| {
            let dir = read_c_str(storage_dir, "storage_dir")?;
            let id = read_c_str(note_id, "note_id")?;
            storage::delete_note(dir, id).map_err(|e| e.to_string())
        })();
        respond(res)
    })
}

/// Busca notas por coincidencia en título o cuerpo.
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

/// Calcula palabras, caracteres y líneas en vivo para el editor.
#[no_mangle]
pub unsafe extern "C" fn nn_compute_stats(content: *const c_char) -> *mut c_char {
    guard(|| {
        let res = read_c_str(content, "content").map(compute_stats);
        respond(res)
    })
}

/// Libera la memoria de cualquier cadena devuelta por este módulo FFI.
#[no_mangle]
pub unsafe extern "C" fn nn_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}
