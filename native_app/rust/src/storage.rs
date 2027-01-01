//! Persistencia local atómica en disco para notas activas y papelera.
//! - Notas activas: `<storage_dir>/notes/<id>.json`
//! - Papelera: `<storage_dir>/trash/<id>.json`
//! Todas las escrituras usan archivo temporal + `rename` atómico para evitar corrupción.

use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};

use chrono::Utc;
use thiserror::Error;
use uuid::Uuid;

use crate::models::{Note, NoteSummary, ALLOWED_FONTS};
use crate::text_engine::{build_excerpt, compute_stats};

const NOTES_SUBDIR: &str = "notes";
const TRASH_SUBDIR: &str = "trash";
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

fn ensure_subdir(storage_dir: &str, subdir: &str) -> Result<PathBuf, StorageError> {
    let trimmed = storage_dir.trim();
    if trimmed.is_empty() {
        return Err(StorageError::EmptyStorageDir);
    }
    let dir = Path::new(trimmed).join(subdir);
    fs::create_dir_all(&dir)?;
    Ok(dir)
}

fn notes_dir(storage_dir: &str) -> Result<PathBuf, StorageError> {
    ensure_subdir(storage_dir, NOTES_SUBDIR)
}

fn trash_dir(storage_dir: &str) -> Result<PathBuf, StorageError> {
    ensure_subdir(storage_dir, TRASH_SUBDIR)
}

/// Valida que el ID contenga únicamente caracteres seguros y evita traversal.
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

/// Filtra tipografías permitidas y descarta `sans` (valor por defecto) para ahorrar espacio.
fn sanitize_paragraph_fonts(raw: BTreeMap<usize, String>) -> BTreeMap<usize, String> {
    raw.into_iter()
        .filter_map(|(idx, font)| {
            let normalized = font.trim().to_lowercase();
            if normalized != "sans" && ALLOWED_FONTS.contains(&normalized.as_str()) {
                Some((idx, normalized))
            } else {
                None
            }
        })
        .collect()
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

    fs::rename(&temp, &target)?;
    Ok(())
}

/// Recalcula métricas derivadas y limpia tipografías inválidas antes de guardar/devolver.
fn hydrate_note(mut note: Note) -> Note {
    let stats = compute_stats(&note.content);
    note.word_count = stats.word_count;
    note.char_count = stats.char_count;
    note.line_count = stats.line_count;
    note.excerpt = build_excerpt(&note.content, MAX_EXCERPT_CHARS);
    note.paragraph_fonts = sanitize_paragraph_fonts(note.paragraph_fonts);
    note
}

fn load_notes_from_dir(dir: &Path) -> Result<Vec<Note>, StorageError> {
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
    Ok(notes)
}

fn load_all_active(dir: &Path) -> Result<Vec<Note>, StorageError> {
    let mut notes = load_notes_from_dir(dir)?;
    notes.sort_by(|a, b| {
        b.pinned
            .cmp(&a.pinned)
            .then_with(|| b.updated_at.cmp(&a.updated_at))
            .then_with(|| a.title.to_lowercase().cmp(&b.title.to_lowercase()))
    });
    Ok(notes)
}

/// Lista resúmenes de todas las notas activas.
pub fn list_notes(storage_dir: &str) -> Result<Vec<NoteSummary>, StorageError> {
    let dir = notes_dir(storage_dir)?;
    let notes = load_all_active(&dir)?;
    Ok(notes.iter().map(NoteSummary::from).collect())
}

/// Obtiene una nota activa completa por ID.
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
        deleted_at: None,
        word_count: 0,
        char_count: 0,
        line_count: 0,
        excerpt: String::new(),
        paragraph_fonts: BTreeMap::new(),
    });
    write_note_atomic(&dir, &note)?;
    Ok(note)
}

/// Actualiza título, contenido, fijado y/o tipografías por párrafo.
pub fn update_note(
    storage_dir: &str,
    note_id: &str,
    title: &str,
    content: &str,
    pinned: Option<bool>,
    paragraph_fonts: Option<BTreeMap<usize, String>>,
) -> Result<Note, StorageError> {
    let id = validate_note_id(note_id)?;
    let dir = notes_dir(storage_dir)?;
    let mut existing = get_note(storage_dir, id)?;

    existing.title = title.trim().to_string();
    existing.content = content.to_string();
    if let Some(pin_value) = pinned {
        existing.pinned = pin_value;
    }
    if let Some(fonts) = paragraph_fonts {
        existing.paragraph_fonts = sanitize_paragraph_fonts(fonts);
    }
    existing.updated_at = Utc::now().to_rfc3339();

    let updated = hydrate_note(existing);
    write_note_atomic(&dir, &updated)?;
    Ok(updated)
}

/// Mueve una nota activa a la papelera conservando su contenido y tipografías.
pub fn trash_note(storage_dir: &str, note_id: &str) -> Result<bool, StorageError> {
    let id = validate_note_id(note_id)?;
    let active_dir = notes_dir(storage_dir)?;
    let bin_dir = trash_dir(storage_dir)?;
    let active_path = note_path(&active_dir, id);
    if !active_path.exists() {
        return Err(StorageError::NotFound(id.to_string()));
    }

    let raw = fs::read_to_string(&active_path)?;
    let mut note: Note = serde_json::from_str(&raw)?;
    note.deleted_at = Some(Utc::now().to_rfc3339());
    note.pinned = false;
    let hydrated = hydrate_note(note);

    write_note_atomic(&bin_dir, &hydrated)?;
    fs::remove_file(active_path)?;
    Ok(true)
}

/// Lista notas actualmente en la papelera ordenadas de la más reciente a la más antigua.
pub fn list_trash(storage_dir: &str) -> Result<Vec<NoteSummary>, StorageError> {
    let bin_dir = trash_dir(storage_dir)?;
    let mut notes = load_notes_from_dir(&bin_dir)?;
    notes.sort_by(|a, b| b.deleted_at.cmp(&a.deleted_at));
    Ok(notes.iter().map(NoteSummary::from).collect())
}

/// Restaura una nota desde la papelera a la biblioteca activa.
pub fn restore_note(storage_dir: &str, note_id: &str) -> Result<Note, StorageError> {
    let id = validate_note_id(note_id)?;
    let active_dir = notes_dir(storage_dir)?;
    let bin_dir = trash_dir(storage_dir)?;
    let trash_path = note_path(&bin_dir, id);
    if !trash_path.exists() {
        return Err(StorageError::NotFound(id.to_string()));
    }

    let raw = fs::read_to_string(&trash_path)?;
    let mut note: Note = serde_json::from_str(&raw)?;
    note.deleted_at = None;
    note.updated_at = Utc::now().to_rfc3339();
    let hydrated = hydrate_note(note);

    write_note_atomic(&active_dir, &hydrated)?;
    fs::remove_file(trash_path)?;
    Ok(hydrated)
}

/// Elimina definitivamente una nota de la papelera (sin recuperación).
pub fn permanently_delete_note(storage_dir: &str, note_id: &str) -> Result<bool, StorageError> {
    let id = validate_note_id(note_id)?;
    let bin_dir = trash_dir(storage_dir)?;
    let path = note_path(&bin_dir, id);
    if !path.exists() {
        return Err(StorageError::NotFound(id.to_string()));
    }
    fs::remove_file(path)?;
    Ok(true)
}

/// Vacía por completo la papelera y devuelve la cantidad de notas eliminadas.
pub fn empty_trash(storage_dir: &str) -> Result<usize, StorageError> {
    let bin_dir = trash_dir(storage_dir)?;
    let mut removed = 0usize;
    for entry in fs::read_dir(&bin_dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.extension().and_then(|s| s.to_str()) == Some("json") {
            fs::remove_file(path)?;
            removed += 1;
        }
    }
    Ok(removed)
}

/// Alias seguro: eliminar desde la app siempre envía primero a papelera.
pub fn delete_note(storage_dir: &str, note_id: &str) -> Result<bool, StorageError> {
    trash_note(storage_dir, note_id)
}

/// Busca notas activas por coincidencia insensible a mayúsculas en título o contenido.
pub fn search_notes(storage_dir: &str, query: &str) -> Result<Vec<NoteSummary>, StorageError> {
    let dir = notes_dir(storage_dir)?;
    let all = load_all_active(&dir)?;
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
