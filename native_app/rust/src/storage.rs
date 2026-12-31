//! Persistencia local atómica en disco para las notas.
//! Cada nota se guarda como un archivo JSON independiente dentro de `<storage_dir>/notes/`.
//! Para evitar archivos corruptos si la app se cierra durante una escritura, primero
//! se escribe en un archivo temporal y luego se reemplaza de forma atómica con `rename`.

use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};

use chrono::Utc;
use thiserror::Error;
use uuid::Uuid;

use crate::models::{Note, NoteSummary};
use crate::text_engine::{build_excerpt, compute_stats};

const NOTES_SUBDIR: &str = "notes";
const MAX_EXCERPT_CHARS: usize = 140;

#[derive(Debug, Error)]
pub enum StorageError {
    #[error("La ruta de almacenamiento no puede estar vacía.")]
    EmptyStorageDir,
    #[error("El identificador de nota no es válido: {0}")]
    InvalidNoteId(String),
    #[error("No se encontró la nota solicitada: {0}")]
    NotFound(String),
    #[error("Error de entrada/salida: {0}")]
    Io(#[from] std::io::Error),
    #[error("Error serializando o leyendo datos JSON: {0}")]
    Json(#[from] serde_json::Error),
}

/// Resuelve y crea si hace falta el directorio interno donde viven las notas.
fn notes_dir(storage_dir: &str) -> Result<PathBuf, StorageError> {
    let trimmed = storage_dir.trim();
    if trimmed.is_empty() {
        return Err(StorageError::EmptyStorageDir);
    }
    let dir = Path::new(trimmed).join(NOTES_SUBDIR);
    fs::create_dir_all(&dir)?;
    Ok(dir)
}

/// Valida que el ID contenga únicamente caracteres seguros para nombres de archivo
/// y bloquea cualquier intento de traversal (`..`, `/`, `\`).
fn validate_note_id(note_id: &str) -> Result<&str, StorageError> {
    let id = note_id.trim();
    if id.is_empty()
        || id.len() > 128
        || !id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
    {
        return Err(StorageError::InvalidNoteId(note_id.to_string()));
    }
    Ok(id)
}

fn note_path(dir: &Path, note_id: &str) -> PathBuf {
    dir.join(format!("{note_id}.json"))
}

/// Escribe la nota de forma atómica usando un archivo temporal hermano.
fn write_note_atomic(dir: &Path, note: &Note) -> Result<(), StorageError> {
    let target = note_path(dir, &note.id);
    let temp = dir.join(format!(".{}.{}.tmp", note.id, Uuid::new_v4()));
    let payload = serde_json::to_vec_pretty(note)?;

    let mut file = File::create(&temp)?;
    file.write_all(&payload)?;
    file.sync_all()?;
    drop(file);

    // En Linux/Android rename sobrescribe el archivo destino de manera atómica.
    fs::rename(&temp, &target)?;
    Ok(())
}

/// Recalcula métricas derivadas antes de guardar o devolver una nota.
fn hydrate_note(mut note: Note) -> Note {
    let stats = compute_stats(&note.content);
    note.word_count = stats.word_count;
    note.char_count = stats.char_count;
    note.line_count = stats.line_count;
    note.excerpt = build_excerpt(&note.content, MAX_EXCERPT_CHARS);
    note
}

/// Carga todas las notas válidas del directorio y las ordena: fijadas primero,
/// luego por fecha de actualización descendente.
fn load_all_notes(dir: &Path) -> Result<Vec<Note>, StorageError> {
    let mut notes = Vec::new();
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.extension().and_then(|s| s.to_str()) != Some("json") {
            continue;
        }
        if let Ok(raw) = fs::read_to_string(&path) {
            if let Ok(parsed) = serde_json::from_str::<Note>(&raw) {
                notes.push(hydrate_note(parsed));
            }
        }
    }

    notes.sort_by(|a, b| {
        b.pinned
            .cmp(&a.pinned)
            .then_with(|| b.updated_at.cmp(&a.updated_at))
            .then_with(|| a.title.to_lowercase().cmp(&b.title.to_lowercase()))
    });

    Ok(notes)
}

/// Lista resúmenes de todas las notas creadas.
pub fn list_notes(storage_dir: &str) -> Result<Vec<NoteSummary>, StorageError> {
    let dir = notes_dir(storage_dir)?;
    let notes = load_all_notes(&dir)?;
    Ok(notes.iter().map(NoteSummary::from).collect())
}

/// Obtiene una nota completa por su identificador.
pub fn get_note(storage_dir: &str, note_id: &str) -> Result<Note, StorageError> {
    let id = validate_note_id(note_id)?;
    let dir = notes_dir(storage_dir)?;
    let path = note_path(&dir, id);
    if !path.exists() {
        return Err(StorageError::NotFound(id.to_string()));
    }
    let raw = fs::read_to_string(path)?;
    let note: Note = serde_json::from_str(&raw)?;
    Ok(hydrate_note(note))
}

/// Crea una nueva nota en disco y devuelve el registro completo.
pub fn create_note(
    storage_dir: &str,
    title: &str,
    content: &str,
) -> Result<Note, StorageError> {
    let dir = notes_dir(storage_dir)?;
    let now = Utc::now().to_rfc3339();
    let note = hydrate_note(Note {
        id: Uuid::new_v4().to_string(),
        title: title.trim().to_string(),
        content: content.to_string(),
        pinned: false,
        created_at: now.clone(),
        updated_at: now,
        word_count: 0,
        char_count: 0,
        line_count: 0,
        excerpt: String::new(),
    });
    write_note_atomic(&dir, &note)?;
    Ok(note)
}

/// Actualiza título, contenido y/o estado de fijado de una nota existente.
/// `pinned`: `Some(true/false)` para modificarlo, `None` para conservar el valor actual.
pub fn update_note(
    storage_dir: &str,
    note_id: &str,
    title: &str,
    content: &str,
    pinned: Option<bool>,
) -> Result<Note, StorageError> {
    let id = validate_note_id(note_id)?;
    let dir = notes_dir(storage_dir)?;
    let mut existing = get_note(storage_dir, id)?;

    existing.title = title.trim().to_string();
    existing.content = content.to_string();
    if let Some(pin_value) = pinned {
        existing.pinned = pin_value;
    }
    existing.updated_at = Utc::now().to_rfc3339();

    let updated = hydrate_note(existing);
    write_note_atomic(&dir, &updated)?;
    Ok(updated)
}

/// Elimina definitivamente el archivo de una nota del disco.
pub fn delete_note(storage_dir: &str, note_id: &str) -> Result<bool, StorageError> {
    let id = validate_note_id(note_id)?;
    let dir = notes_dir(storage_dir)?;
    let path = note_path(&dir, id);
    if !path.exists() {
        return Err(StorageError::NotFound(id.to_string()));
    }
    fs::remove_file(path)?;
    Ok(true)
}

/// Busca notas por coincidencia insensible a mayúsculas en título o contenido.
/// Prioriza coincidencias en el título y notas fijadas.
pub fn search_notes(storage_dir: &str, query: &str) -> Result<Vec<NoteSummary>, StorageError> {
    let dir = notes_dir(storage_dir)?;
    let all = load_all_notes(&dir)?;
    let needle = query.trim().to_lowercase();

    if needle.is_empty() {
        return Ok(all.iter().map(NoteSummary::from).collect());
    }

    let mut ranked: Vec<(u8, Note)> = all
        .into_iter()
        .filter_map(|note| {
            let title_match = note.title.to_lowercase().contains(&needle);
            let content_match = note.content.to_lowercase().contains(&needle);
            if title_match || content_match {
                let rank = if title_match { 2 } else { 1 };
                Some((rank, note))
            } else {
                None
            }
        })
        .collect();

    ranked.sort_by(|(rank_a, a), (rank_b, b)| {
        b.pinned
            .cmp(&a.pinned)
            .then_with(|| rank_b.cmp(rank_a))
            .then_with(|| b.updated_at.cmp(&a.updated_at))
    });

    Ok(ranked.into_iter().map(|(_, n)| NoteSummary::from(&n)).collect())
}
