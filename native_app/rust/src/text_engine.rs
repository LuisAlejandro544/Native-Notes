//! Utilidades puras de análisis de texto.
//! Calcula palabras, caracteres, líneas y genera extractos limpios
//! respetando caracteres Unicode (tildes, ñ, emojis).

use crate::models::TextStats;

/// Calcula estadísticas básicas del contenido textual en tiempo O(n).
pub fn compute_stats(text: &str) -> TextStats {
    let word_count = text.split_whitespace().count();
    let char_count = text.chars().count();
    let line_count = if text.is_empty() {
        0
    } else {
        text.split('\n').count()
    };

    TextStats {
        word_count,
        char_count,
        line_count,
    }
}

/// Genera un resumen breve de una sola línea a partir del cuerpo de la nota.
/// Si el texto supera `max_chars` caracteres Unicode, se recorta añadiendo "…".
pub fn build_excerpt(content: &str, max_chars: usize) -> String {
    let collapsed = content
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join(" ");

    if collapsed.is_empty() {
        return String::new();
    }

    let mut chars = collapsed.chars();
    let preview: String = chars.by_ref().take(max_chars).collect();
    if chars.next().is_some() {
        format!("{}…", preview.trim_end())
    } else {
        preview
    }
}
