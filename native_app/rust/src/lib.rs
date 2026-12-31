//! Biblioteca principal del motor nativo de Native Notes.
//! Organiza modelos, cálculo de texto, almacenamiento atómico y capa FFI
//! para Android (ARM 32 y 64 bits).

pub mod ffi;
pub mod models;
pub mod storage;
pub mod text_engine;

pub const ENGINE_VERSION: &str = env!("CARGO_PKG_VERSION");

#[cfg(test)]
mod tests {
    use super::storage;
    use super::text_engine::{build_excerpt, compute_stats};
    use std::ffi::{CStr, CString};
    use std::fs;
    use std::path::PathBuf;
    use uuid::Uuid;

    fn temp_vault_dir() -> PathBuf {
        let dir = std::env::temp_dir().join(format!("native_notes_test_{}", Uuid::new_v4()));
        fs::create_dir_all(&dir).expect("crear carpeta temporal");
        dir
    }

    #[test]
    fn estadisticas_texto_basico_y_unicode() {
        let stats = compute_stats("Hola mundo\nCafé y código ✨");
        assert_eq!(stats.word_count, 6);
        assert_eq!(stats.line_count, 2);
        assert_eq!(stats.char_count, "Hola mundo\nCafé y código ✨".chars().count());
    }

    #[test]
    fn estadisticas_texto_vacio() {
        let stats = compute_stats("");
        assert_eq!(stats.word_count, 0);
        assert_eq!(stats.char_count, 0);
        assert_eq!(stats.line_count, 0);
    }

    #[test]
    fn extracto_recorta_sin_romper_unicode() {
        let largo = "ñandú ".repeat(40);
        let excerpt = build_excerpt(&largo, 30);
        assert!(excerpt.ends_with('…'));
        assert!(excerpt.chars().count() <= 31);
    }

    #[test]
    fn flujo_crud_y_fijado_completo() {
        let dir = temp_vault_dir();
        let dir_str = dir.to_str().unwrap();

        let n1 = storage::create_note(dir_str, "Primera idea", "Escribir rápido").unwrap();
        let n2 = storage::create_note(dir_str, "Lista diaria", "Comprar cuaderno").unwrap();

        let actual = storage::update_note(
            dir_str,
            &n1.id,
            "Primera idea editada",
            "Escribir rápido y fluido en Rust",
            Some(true),
        )
        .unwrap();
        assert!(actual.pinned);
        assert_eq!(actual.word_count, 6);

        let list = storage::list_notes(dir_str).unwrap();
        assert_eq!(list.len(), 2);
        assert_eq!(list[0].id, n1.id);

        let fetched = storage::get_note(dir_str, &n2.id).unwrap();
        assert_eq!(fetched.title, "Lista diaria");

        assert!(storage::delete_note(dir_str, &n2.id).unwrap());
        assert_eq!(storage::list_notes(dir_str).unwrap().len(), 1);

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn busqueda_prioriza_titulo_y_es_insensible_a_mayusculas() {
        let dir = temp_vault_dir();
        let dir_str = dir.to_str().unwrap();

        storage::create_note(dir_str, "Apuntes varios", "Menciona arquitectura limpia").unwrap();
        let title_hit =
            storage::create_note(dir_str, "Arquitectura móvil", "Resumen inicial").unwrap();

        let results = storage::search_notes(dir_str, "ARQUITECTURA").unwrap();
        assert_eq!(results.len(), 2);
        assert_eq!(results[0].id, title_hit.id);

        let empty = storage::search_notes(dir_str, "inexistente_xyz").unwrap();
        assert!(empty.is_empty());

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn rechaza_id_malicioso_y_nota_inexistente() {
        let dir = temp_vault_dir();
        let dir_str = dir.to_str().unwrap();

        assert!(storage::get_note(dir_str, "../secret").is_err());
        assert!(storage::get_note(dir_str, "no-existe").is_err());
        assert!(storage::delete_note(dir_str, "no-existe").is_err());
        assert!(storage::list_notes("   ").is_err());

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn capa_ffi_devuelve_json_valido_y_libera_memoria() {
        let dir = temp_vault_dir();
        let c_dir = CString::new(dir.to_str().unwrap()).unwrap();
        let c_title = CString::new("Desde FFI").unwrap();
        let c_content = CString::new("Probando el puente nativo").unwrap();

        unsafe {
            let ver_ptr = super::ffi::nn_engine_version();
            let ver_json = CStr::from_ptr(ver_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(ver_ptr);
            assert!(ver_json.contains(r#""ok":true"#));

            let created_ptr =
                super::ffi::nn_create_note(c_dir.as_ptr(), c_title.as_ptr(), c_content.as_ptr());
            let created_json = CStr::from_ptr(created_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(created_ptr);
            assert!(created_json.contains("Desde FFI"));

            let null_ptr = super::ffi::nn_get_note(std::ptr::null(), c_title.as_ptr());
            let null_json = CStr::from_ptr(null_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(null_ptr);
            assert!(null_json.contains(r#""ok":false"#));
        }

        let _ = fs::remove_dir_all(&dir);
    }
}
