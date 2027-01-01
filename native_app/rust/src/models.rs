//! Modelos de datos compartidos entre el motor Rust y la interfaz Flutter.
//! Todos los tipos derivan Serialize/Deserialize para cruzar la frontera FFI
//! en formato JSON tipado y predecible.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

/// Identificadores de tipografía permitidos por párrafo.
pub const ALLOWED_FONTS: &[&str] = &["sans", "serif", "lora", "mono", "hand"];

/// Representación completa de una nota almacenada en disco.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct Note {
    pub id: String,
    pub title: String,
    pub content: String,
    pub pinned: bool,
    pub created_at: String,
    pub updated_at: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub deleted_at: Option<String>,
    pub word_count: usize,
    pub char_count: usize,
    pub line_count: usize,
    pub excerpt: String,
    /// Tipografía elegida por índice de párrafo (0-based).
    /// Si un índice no existe, la interfaz usa `sans` por defecto.
    #[serde(default)]
    pub paragraph_fonts: BTreeMap<usize, String>,
}

/// Versión resumida para listas, cuadrículas, búsqueda y papelera.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct NoteSummary {
    pub id: String,
    pub title: String,
    pub excerpt: String,
    pub pinned: bool,
    pub created_at: String,
    pub updated_at: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub deleted_at: Option<String>,
    pub word_count: usize,
    pub char_count: usize,
    pub line_count: usize,
}

impl From<&Note> for NoteSummary {
    fn from(note: &Note) -> Self {
        Self {
            id: note.id.clone(),
            title: note.title.clone(),
            excerpt: note.excerpt.clone(),
            pinned: note.pinned,
            created_at: note.created_at.clone(),
            updated_at: note.updated_at.clone(),
            deleted_at: note.deleted_at.clone(),
            word_count: note.word_count,
            char_count: note.char_count,
            line_count: note.line_count,
        }
    }
}

/// Estadísticas editoriales calculadas a partir del texto de una nota.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct TextStats {
    pub word_count: usize,
    pub char_count: usize,
    pub line_count: usize,
}

/// Tipos de formato en vivo detectados por el parser de Rust.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub enum SpanKind {
    Heading1,
    Heading2,
    Heading3,
    Bold,
    Italic,
    Strikethrough,
    InlineCode,
    CodeBlock,
    Blockquote,
    BulletList,
    TaskUnchecked,
    TaskChecked,
    Marker,
}

/// Rango de estilo expresado en unidades UTF-16 para alinearse de forma
/// exacta con `String` y `TextSpan` en Dart/Flutter (incluso con emojis y tildes).
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct FormatSpan {
    pub start: usize,
    pub end: usize,
    pub kind: SpanKind,
}


/// Carga inicial agrupada devuelta por `nn_bootstrap` en una sola llamada FFI.
/// Evita abrir múltiples isolates y consultar disco varias veces al arrancar.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct BootstrapPayload {
    pub engine_version: String,
    pub notes: Vec<NoteSummary>,
    pub trash: Vec<NoteSummary>,
}

/// Envoltorio estándar para respuestas FFI hacia Dart.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ApiResponse<T> {
    pub ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub data: Option<T>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
}

impl<T> ApiResponse<T> {
    pub fn success(data: T) -> Self {
        Self {
            ok: true,
            data: Some(data),
            error: None,
        }
    }

    pub fn failure(message: impl Into<String>) -> Self {
        Self {
            ok: false,
            data: None,
            error: Some(message.into()),
        }
    }
}
