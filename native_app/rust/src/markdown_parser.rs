//! Parser ligero en Rust para formato en vivo tipo Markdown.
//! Produce rangos `FormatSpan` con índices UTF-16 exactos para que Flutter
//! estilice cada token dentro de `TextEditingController.buildTextSpan` sin
//! ocultar caracteres ni desalinear el cursor en Android.

use crate::models::{FormatSpan, SpanKind};

/// Convierte un desplazamiento de bytes UTF-8 de una línea en unidades UTF-16.
fn utf16_len(s: &str) -> usize {
    s.encode_utf16().count()
}

/// Analiza el documento completo y devuelve todos los rangos de formato en vivo.
pub fn parse_markdown_spans(text: &str) -> Vec<FormatSpan> {
    let mut spans = Vec::new();
    let mut line_start_u16 = 0usize;
    let mut in_code_fence = false;

    for raw_segment in text.split('\n') {
        let seg_u16 = utf16_len(raw_segment);
        let line = raw_segment.strip_suffix('\r').unwrap_or(raw_segment);
        let line_u16 = utf16_len(line);
        let trimmed = line.trim_start();

        // Bloque de código cercado con ```
        if trimmed.starts_with("```") {
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + line_u16,
                kind: SpanKind::Marker,
            });
            in_code_fence = !in_code_fence;
            line_start_u16 += seg_u16 + 1;
            continue;
        }

        if in_code_fence {
            if line_u16 > 0 {
                spans.push(FormatSpan {
                    start: line_start_u16,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::CodeBlock,
                });
            }
            line_start_u16 += seg_u16 + 1;
            continue;
        }

        // Prefijos de bloque (títulos, citas, tareas y listas).
        let content_offset_u16 = if let Some(rest) = line.strip_prefix("### ") {
            let marker = utf16_len("### ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::Marker,
            });
            if !rest.is_empty() {
                spans.push(FormatSpan {
                    start: line_start_u16 + marker,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::Heading3,
                });
            }
            marker
        } else if let Some(rest) = line.strip_prefix("## ") {
            let marker = utf16_len("## ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::Marker,
            });
            if !rest.is_empty() {
                spans.push(FormatSpan {
                    start: line_start_u16 + marker,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::Heading2,
                });
            }
            marker
        } else if let Some(rest) = line.strip_prefix("# ") {
            let marker = utf16_len("# ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::Marker,
            });
            if !rest.is_empty() {
                spans.push(FormatSpan {
                    start: line_start_u16 + marker,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::Heading1,
                });
            }
            marker
        } else if let Some(rest) = line.strip_prefix("> ") {
            let marker = utf16_len("> ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::Marker,
            });
            if !rest.is_empty() {
                spans.push(FormatSpan {
                    start: line_start_u16 + marker,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::Blockquote,
                });
            }
            marker
        } else if line.starts_with("- [x] ") || line.starts_with("- [X] ") {
            let marker = utf16_len("- [x] ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::Marker,
            });
            if line_u16 > marker {
                spans.push(FormatSpan {
                    start: line_start_u16 + marker,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::TaskChecked,
                });
            }
            marker
        } else if let Some(rest) = line.strip_prefix("- [ ] ") {
            let marker = utf16_len("- [ ] ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::Marker,
            });
            if !rest.is_empty() {
                spans.push(FormatSpan {
                    start: line_start_u16 + marker,
                    end: line_start_u16 + line_u16,
                    kind: SpanKind::TaskUnchecked,
                });
            }
            marker
        } else if line.starts_with("- ") || line.starts_with("* ") {
            let marker = utf16_len("- ");
            spans.push(FormatSpan {
                start: line_start_u16,
                end: line_start_u16 + marker,
                kind: SpanKind::BulletList,
            });
            marker
        } else {
            0
        };

        // Analiza estilos inline sobre el resto de la línea (respetando offset UTF-16).
        let inline_byte_start = line
            .char_indices()
            .scan(0usize, |acc, (idx, ch)| {
                let current = *acc;
                *acc += ch.len_utf16();
                Some((idx, current))
            })
            .find(|(_, u16_pos)| *u16_pos == content_offset_u16)
            .map(|(idx, _)| idx)
            .unwrap_or(line.len());

        parse_inline_spans(
            &line[inline_byte_start..],
            line_start_u16 + content_offset_u16,
            &mut spans,
        );

        line_start_u16 += seg_u16 + 1;
    }

    spans.sort_by_key(|s| (s.start, s.end));
    spans
}

fn parse_inline_spans(slice: &str, base_u16: usize, spans: &mut Vec<FormatSpan>) {
    let bytes = slice.as_bytes();
    let mut i = 0usize;
    let mut u16_pos = base_u16;

    while i < bytes.len() {
        let b = bytes[i];

        // Código en línea: `...`
        if b == b'`' {
            if let Some(rel_end) = slice[i + 1..].find('`') {
                if rel_end > 0 {
                    let close_byte = i + 1 + rel_end;
                    let inner_u16 = utf16_len(&slice[i + 1..close_byte]);
                    spans.push(FormatSpan {
                        start: u16_pos,
                        end: u16_pos + 1,
                        kind: SpanKind::Marker,
                    });
                    spans.push(FormatSpan {
                        start: u16_pos + 1,
                        end: u16_pos + 1 + inner_u16,
                        kind: SpanKind::InlineCode,
                    });
                    spans.push(FormatSpan {
                        start: u16_pos + 1 + inner_u16,
                        end: u16_pos + 2 + inner_u16,
                        kind: SpanKind::Marker,
                    });
                    i = close_byte + 1;
                    u16_pos += inner_u16 + 2;
                    continue;
                }
            }
        }

        // Negrita: **...**
        if b == b'*' && i + 1 < bytes.len() && bytes[i + 1] == b'*' {
            if let Some(rel_end) = slice[i + 2..].find("**") {
                if rel_end > 0 {
                    let close_byte = i + 2 + rel_end;
                    let inner_u16 = utf16_len(&slice[i + 2..close_byte]);
                    spans.push(FormatSpan {
                        start: u16_pos,
                        end: u16_pos + 2,
                        kind: SpanKind::Marker,
                    });
                    spans.push(FormatSpan {
                        start: u16_pos + 2,
                        end: u16_pos + 2 + inner_u16,
                        kind: SpanKind::Bold,
                    });
                    spans.push(FormatSpan {
                        start: u16_pos + 2 + inner_u16,
                        end: u16_pos + 4 + inner_u16,
                        kind: SpanKind::Marker,
                    });
                    i = close_byte + 2;
                    u16_pos += inner_u16 + 4;
                    continue;
                }
            }
        }

        // Tachado: ~~...~~
        if b == b'~' && i + 1 < bytes.len() && bytes[i + 1] == b'~' {
            if let Some(rel_end) = slice[i + 2..].find("~~") {
                if rel_end > 0 {
                    let close_byte = i + 2 + rel_end;
                    let inner_u16 = utf16_len(&slice[i + 2..close_byte]);
                    spans.push(FormatSpan {
                        start: u16_pos,
                        end: u16_pos + 2,
                        kind: SpanKind::Marker,
                    });
                    spans.push(FormatSpan {
                        start: u16_pos + 2,
                        end: u16_pos + 2 + inner_u16,
                        kind: SpanKind::Strikethrough,
                    });
                    spans.push(FormatSpan {
                        start: u16_pos + 2 + inner_u16,
                        end: u16_pos + 4 + inner_u16,
                        kind: SpanKind::Marker,
                    });
                    i = close_byte + 2;
                    u16_pos += inner_u16 + 4;
                    continue;
                }
            }
        }

        // Cursiva: *...* o _..._ (evitando coincidir con ** o guiones internos de palabras).
        if b == b'*' || (b == b'_' && is_word_boundary_before(slice, i)) {
            let delim = b as char;
            if let Some(rel_end) = find_closing_single(slice, i + 1, delim) {
                let close_byte = i + 1 + rel_end;
                let inner_u16 = utf16_len(&slice[i + 1..close_byte]);
                spans.push(FormatSpan {
                    start: u16_pos,
                    end: u16_pos + 1,
                    kind: SpanKind::Marker,
                });
                spans.push(FormatSpan {
                    start: u16_pos + 1,
                    end: u16_pos + 1 + inner_u16,
                    kind: SpanKind::Italic,
                });
                spans.push(FormatSpan {
                    start: u16_pos + 1 + inner_u16,
                    end: u16_pos + 2 + inner_u16,
                    kind: SpanKind::Marker,
                });
                i = close_byte + 1;
                u16_pos += inner_u16 + 2;
                continue;
            }
        }

        // Avanza exactamente un carácter Unicode válido.
        let ch = slice[i..].chars().next().unwrap();
        i += ch.len_utf8();
        u16_pos += ch.len_utf16();
    }
}

fn is_word_boundary_before(slice: &str, byte_idx: usize) -> bool {
    if byte_idx == 0 {
        return true;
    }
    slice[..byte_idx]
        .chars()
        .next_back()
        .map(|c| !c.is_alphanumeric())
        .unwrap_or(true)
}

fn find_closing_single(slice: &str, start: usize, delim: char) -> Option<usize> {
    if start >= slice.len() {
        return None;
    }
    let bytes = slice.as_bytes();
    let mut i = start;
    while i < bytes.len() {
        let ch = slice[i..].chars().next()?;
        if ch == delim && i > start {
            // Evita cerrar en `**` o espacios justo antes del delimitador.
            let prev = slice[..i].chars().next_back();
            let next = slice[i + ch.len_utf8()..].chars().next();
            let double_delim = next == Some(delim);
            if !double_delim && prev.map(|c| !c.is_whitespace()).unwrap_or(false) {
                return Some(i - start);
            }
        }
        i += ch.len_utf8();
    }
    None
}
