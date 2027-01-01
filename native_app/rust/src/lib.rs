//! Biblioteca principal del motor nativo de Native Notes.
//! Incluye modelos, parser Markdown en vivo (UTF-16), cálculo de texto,
//! almacenamiento atómico con papelera y capa FFI para Android (ARM32 y ARM64).

pub mod ffi;
pub mod markdown_parser;
pub mod models;
pub mod storage;
pub mod text_engine;

pub const ENGINE_VERSION: &str = env!("CARGO_PKG_VERSION");

#[cfg(test)]
mod tests {
    use super::markdown_parser::parse_markdown_spans;
    use super::models::SpanKind;
    use super::storage;
    use super::text_engine::{build_excerpt, compute_stats};
    use std::collections::BTreeMap;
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
        assert_eq!(
            stats.char_count,
            "Hola mundo\nCafé y código ✨".chars().count()
        );
    }

    #[test]
    fn extracto_recorta_sin_romper_unicode() {
        let largo = "ñandú ".repeat(40);
        let excerpt = build_excerpt(&largo, 30);
        assert!(excerpt.ends_with('…'));
        assert!(excerpt.chars().count() <= 31);
    }

    #[test]
    fn parser_markdown_detecta_bloques_y_estilos_inline_utf16() {
        let text = "# Título ✨\nTexto **negrita** y *cursiva* con ~~tache~~ y `código`\n- [x] Hecha\n- [ ] Pendiente\n> Cita\n```\nlet x = 1;\n```";
        let spans = parse_markdown_spans(text);

        assert!(spans.iter().any(|s| s.kind == SpanKind::Heading1));
        assert!(spans.iter().any(|s| s.kind == SpanKind::Bold));
        assert!(spans.iter().any(|s| s.kind == SpanKind::Italic));
        assert!(spans.iter().any(|s| s.kind == SpanKind::Strikethrough));
        assert!(spans.iter().any(|s| s.kind == SpanKind::InlineCode));
        assert!(spans.iter().any(|s| s.kind == SpanKind::TaskChecked));
        assert!(spans.iter().any(|s| s.kind == SpanKind::TaskUnchecked));
        assert!(spans.iter().any(|s| s.kind == SpanKind::Blockquote));
        assert!(spans.iter().any(|s| s.kind == SpanKind::CodeBlock));

        // Verifica que cada rango esté dentro de la longitud UTF-16 exacta.
        let total_u16 = text.encode_utf16().count();
        for span in &spans {
            assert!(span.start <= span.end && span.end <= total_u16);
        }
    }

    #[test]
    fn parser_markdown_respeta_offset_con_emojis() {
        let text = "🔥 **fuego**";
        let utf16: Vec<u16> = text.encode_utf16().collect();
        let spans = parse_markdown_spans(text);
        let bold = spans.iter().find(|s| s.kind == SpanKind::Bold).unwrap();
        let extracted = String::from_utf16(&utf16[bold.start..bold.end]).unwrap();
        assert_eq!(extracted, "fuego");
    }

    #[test]
    fn flujo_crud_tipografias_y_papelera_completo() {
        let dir = temp_vault_dir();
        let dir_str = dir.to_str().unwrap();

        let n1 = storage::create_note(dir_str, "Primera idea", "Párrafo uno\nPárrafo dos").unwrap();
        let mut fonts = BTreeMap::new();
        fonts.insert(0, "serif".to_string());
        fonts.insert(1, "mono".to_string());
        fonts.insert(2, "no_existe".to_string());
        fonts.insert(3, "sans".to_string());

        let actual = storage::update_note(
            dir_str,
            &n1.id,
            "Primera idea editada",
            "Párrafo uno\nPárrafo dos",
            Some(true),
            Some(fonts),
        )
        .unwrap();
        assert!(actual.pinned);
        assert_eq!(actual.paragraph_fonts.get(&0).map(String::as_str), Some("serif"));
        assert_eq!(actual.paragraph_fonts.get(&1).map(String::as_str), Some("mono"));
        assert!(!actual.paragraph_fonts.contains_key(&2));
        assert!(!actual.paragraph_fonts.contains_key(&3));

        // Enviar a papelera -> desaparece de activas y aparece en papelera.
        assert!(storage::trash_note(dir_str, &n1.id).unwrap());
        assert!(storage::list_notes(dir_str).unwrap().is_empty());
        assert!(storage::search_notes(dir_str, "Primera").unwrap().is_empty());
        let trashed = storage::list_trash(dir_str).unwrap();
        assert_eq!(trashed.len(), 1);
        assert!(trashed[0].deleted_at.is_some());

        // Restaurar -> vuelve a activas conservando tipografías.
        let restored = storage::restore_note(dir_str, &n1.id).unwrap();
        assert!(restored.deleted_at.is_none());
        assert_eq!(restored.paragraph_fonts.get(&1).map(String::as_str), Some("mono"));
        assert_eq!(storage::list_notes(dir_str).unwrap().len(), 1);
        assert!(storage::list_trash(dir_str).unwrap().is_empty());

        // Volver a enviar a papelera y vaciar definitivamente.
        assert!(storage::trash_note(dir_str, &n1.id).unwrap());
        assert_eq!(storage::empty_trash(dir_str).unwrap(), 1);
        assert!(storage::list_trash(dir_str).unwrap().is_empty());

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn capa_ffi_parser_y_papelera_funcionan_correctamente() {
        let dir = temp_vault_dir();
        let c_dir = CString::new(dir.to_str().unwrap()).unwrap();
        let c_title = CString::new("Desde FFI").unwrap();
        let c_content = CString::new("Probando **negrita**").unwrap();

        unsafe {
            let parsed_ptr = super::ffi::nn_parse_markdown(c_content.as_ptr());
            let parsed_json = CStr::from_ptr(parsed_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(parsed_ptr);
            assert!(parsed_json.contains(r#""kind":"bold""#));

            let created_ptr =
                super::ffi::nn_create_note(c_dir.as_ptr(), c_title.as_ptr(), c_content.as_ptr());
            let created_json = CStr::from_ptr(created_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(created_ptr);
            let parsed: serde_json::Value = serde_json::from_str(&created_json).unwrap();
            let note_id = parsed["data"]["id"].as_str().unwrap().to_string();
            let c_id = CString::new(note_id).unwrap();

            let trash_ptr = super::ffi::nn_trash_note(c_dir.as_ptr(), c_id.as_ptr());
            let trash_json = CStr::from_ptr(trash_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(trash_ptr);
            assert!(trash_json.contains(r#""ok":true"#));

            let list_trash_ptr = super::ffi::nn_list_trash(c_dir.as_ptr());
            let list_trash_json = CStr::from_ptr(list_trash_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(list_trash_ptr);
            assert!(list_trash_json.contains("Desde FFI"));

            let boot_ptr = super::ffi::nn_bootstrap(c_dir.as_ptr());
            let boot_json = CStr::from_ptr(boot_ptr).to_str().unwrap().to_string();
            super::ffi::nn_free_string(boot_ptr);
            let boot_val: serde_json::Value = serde_json::from_str(&boot_json).unwrap();
            assert_eq!(boot_val["ok"], true);
            assert_eq!(boot_val["data"]["engineVersion"], super::ENGINE_VERSION);
            assert_eq!(boot_val["data"]["notes"].as_array().unwrap().len(), 0);
            assert_eq!(boot_val["data"]["trash"].as_array().unwrap().len(), 1);
        }

        let _ = fs::remove_dir_all(&dir);
    }
}
