// Lógica pura del editor: pila de deshacer/rehacer, remapeo de tipografías
// por párrafo al insertar/borrar saltos de línea y aplicación de formato rápido.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Instantánea inmutable del estado editable de una nota.
@immutable
class EditorSnapshot {
  EditorSnapshot({
    required this.title,
    required this.content,
    required Map<int, String> paragraphFonts,
    this.contentSelectionOffset = 0,
  }) : paragraphFonts = Map<int, String>.unmodifiable(paragraphFonts);

  final String title;
  final String content;
  final Map<int, String> paragraphFonts;
  final int contentSelectionOffset;

  bool hasSameDocument(EditorSnapshot other) {
    return title == other.title &&
        content == other.content &&
        mapEquals(paragraphFonts, other.paragraphFonts);
  }
}

/// Pila de historial con agrupación inteligente de tecleo para Deshacer/Rehacer.
class EditorHistory {
  EditorHistory({
    required EditorSnapshot initial,
    this.maxDepth = 120,
    this.coalesceWindow = const Duration(milliseconds: 800),
  })  : _undoStack = <EditorSnapshot>[initial],
        _lastPushAt = DateTime.now();

  final int maxDepth;
  final Duration coalesceWindow;
  final List<EditorSnapshot> _undoStack;
  final List<EditorSnapshot> _redoStack = <EditorSnapshot>[];
  DateTime _lastPushAt;

  bool get canUndo => _undoStack.length > 1;
  bool get canRedo => _redoStack.isNotEmpty;
  EditorSnapshot get current => _undoStack.last;

  /// Registra un nuevo estado. Si `forceCheckpoint` es falso y el cambio ocurre
  /// muy seguido (sin saltos de línea ni cambio de tipografía), agrupa el paso.
  void push(
    EditorSnapshot next, {
    bool forceCheckpoint = false,
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    final prev = _undoStack.last;
    if (next.hasSameDocument(prev)) return;

    _redoStack.clear();

    final elapsed = timestamp.difference(_lastPushAt);
    final newlineChanged =
        _countNewlines(prev.content) != _countNewlines(next.content);
    final fontChanged = !mapEquals(prev.paragraphFonts, next.paragraphFonts);
    final largeJump = (next.content.length - prev.content.length).abs() > 2;

    final shouldCoalesce = !forceCheckpoint &&
        _undoStack.length > 1 &&
        elapsed < coalesceWindow &&
        !newlineChanged &&
        !fontChanged &&
        !largeJump &&
        prev.title == next.title;

    if (shouldCoalesce) {
      _undoStack[_undoStack.length - 1] = next;
    } else {
      _undoStack.add(next);
      if (_undoStack.length > maxDepth) {
        _undoStack.removeAt(0);
      }
    }
    _lastPushAt = timestamp;
  }

  EditorSnapshot? undo() {
    if (!canUndo) return null;
    final popped = _undoStack.removeLast();
    _redoStack.add(popped);
    _lastPushAt = DateTime.fromMillisecondsSinceEpoch(0);
    return _undoStack.last;
  }

  EditorSnapshot? redo() {
    if (!canRedo) return null;
    final restored = _redoStack.removeLast();
    _undoStack.add(restored);
    _lastPushAt = DateTime.fromMillisecondsSinceEpoch(0);
    return restored;
  }
}

/// Devuelve el índice de párrafo (0-based) correspondiente a un offset UTF-16.
int paragraphIndexAtOffset(String text, int offset) {
  final clamped = offset.clamp(0, text.length);
  var index = 0;
  for (var i = 0; i < clamped; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      index += 1;
    }
  }
  return index;
}

/// Ajusta los índices de tipografía por párrafo cuando se insertan o eliminan
/// saltos de línea, para que cada párrafo conserve su tipografía elegida.
Map<int, String> remapParagraphFonts(
  String oldText,
  String newText,
  Map<int, String> oldFonts,
) {
  if (oldFonts.isEmpty || oldText == newText) {
    return Map<int, String>.from(oldFonts);
  }

  final oldLines = _countNewlines(oldText);
  final newLines = _countNewlines(newText);
  final delta = newLines - oldLines;
  if (delta == 0) {
    return Map<int, String>.from(oldFonts);
  }

  // Encuentra el primer carácter distinto para localizar el párrafo editado.
  final minLen = oldText.length < newText.length ? oldText.length : newText.length;
  var diffPos = 0;
  while (diffPos < minLen &&
      oldText.codeUnitAt(diffPos) == newText.codeUnitAt(diffPos)) {
    diffPos += 1;
  }

  final editedParagraph = paragraphIndexAtOffset(oldText, diffPos);
  final remapped = <int, String>{};

  if (delta > 0) {
    final atParagraphStart =
        diffPos == 0 || oldText.codeUnitAt(diffPos - 1) == 0x0A;
    oldFonts.forEach((index, fontId) {
      final shouldShift = atParagraphStart
          ? index >= editedParagraph
          : index > editedParagraph;
      if (shouldShift) {
        remapped[index + delta] = fontId;
      } else {
        remapped[index] = fontId;
      }
    });
  } else {
    final removedCount = -delta;
    final lastRemoved = editedParagraph + removedCount;
    oldFonts.forEach((index, fontId) {
      if (index <= editedParagraph) {
        remapped[index] = fontId;
      } else if (index > lastRemoved) {
        remapped[index - removedCount] = fontId;
      }
    });
  }

  // Descarta índices que ya no existan tras el cambio.
  final maxIndex = newLines;
  remapped.removeWhere((index, font) => index > maxIndex || font == 'sans');
  return remapped;
}

/// Acciones rápidas disponibles en la barra de formato del editor.
enum FormatAction {
  heading1,
  heading2,
  bold,
  italic,
  strikethrough,
  bulletList,
  task,
  blockquote,
  inlineCode,
}

/// Aplica o alterna una acción de formato Markdown sobre la selección actual.
TextEditingValue applyMarkdownFormat(
  TextEditingValue value,
  FormatAction action,
) {
  final text = value.text;
  final start = value.selection.isValid
      ? value.selection.start.clamp(0, text.length)
      : text.length;
  final end = value.selection.isValid
      ? value.selection.end.clamp(0, text.length)
      : text.length;
  final selStart = start <= end ? start : end;
  final selEnd = start <= end ? end : start;

  switch (action) {
    case FormatAction.bold:
      return _wrapSelection(text, selStart, selEnd, '**', '**');
    case FormatAction.italic:
      return _wrapSelection(text, selStart, selEnd, '*', '*');
    case FormatAction.strikethrough:
      return _wrapSelection(text, selStart, selEnd, '~~', '~~');
    case FormatAction.inlineCode:
      return _wrapSelection(text, selStart, selEnd, '`', '`');
    case FormatAction.heading1:
      return _toggleLinePrefix(text, selStart, '# ');
    case FormatAction.heading2:
      return _toggleLinePrefix(text, selStart, '## ');
    case FormatAction.bulletList:
      return _toggleLinePrefix(text, selStart, '- ');
    case FormatAction.task:
      return _toggleLinePrefix(text, selStart, '- [ ] ');
    case FormatAction.blockquote:
      return _toggleLinePrefix(text, selStart, '> ');
  }
}

TextEditingValue _wrapSelection(
  String text,
  int start,
  int end,
  String prefix,
  String suffix,
) {
  final selected = text.substring(start, end);

  // Si ya está envuelto con el mismo delimitador, lo quita.
  final hasBefore =
      start >= prefix.length && text.substring(start - prefix.length, start) == prefix;
  final hasAfter = end + suffix.length <= text.length &&
      text.substring(end, end + suffix.length) == suffix;

  if (hasBefore && hasAfter) {
    final updated = text.replaceRange(end, end + suffix.length, '').replaceRange(
          start - prefix.length,
          start,
          '',
        );
    return TextEditingValue(
      text: updated,
      selection: TextSelection(
        baseOffset: start - prefix.length,
        extentOffset: end - prefix.length,
      ),
    );
  }

  final updated = text.replaceRange(start, end, '$prefix$selected$suffix');
  if (selected.isEmpty) {
    final cursor = start + prefix.length;
    return TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
  return TextEditingValue(
    text: updated,
    selection: TextSelection(
      baseOffset: start + prefix.length,
      extentOffset: end + prefix.length,
    ),
  );
}

TextEditingValue _toggleLinePrefix(String text, int cursor, String prefix) {
  var lineStart = cursor;
  while (lineStart > 0 && text.codeUnitAt(lineStart - 1) != 0x0A) {
    lineStart -= 1;
  }
  var lineEnd = cursor;
  while (lineEnd < text.length && text.codeUnitAt(lineEnd) != 0x0A) {
    lineEnd += 1;
  }

  final line = text.substring(lineStart, lineEnd);
  if (line.startsWith(prefix)) {
    final updated = text.replaceRange(lineStart, lineStart + prefix.length, '');
    final nextCursor = (cursor - prefix.length).clamp(lineStart, updated.length);
    return TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
  }

  // Reemplaza prefijos de título/lista incompatibles si ya existen.
  const replaceable = <String>['### ', '## ', '# ', '- [x] ', '- [X] ', '- [ ] ', '- ', '> '];
  for (final existing in replaceable) {
    if (line.startsWith(existing)) {
      final updated =
          text.replaceRange(lineStart, lineStart + existing.length, prefix);
      final delta = prefix.length - existing.length;
      final nextCursor = (cursor + delta).clamp(lineStart, updated.length);
      return TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: nextCursor),
      );
    }
  }

  final updated = text.replaceRange(lineStart, lineStart, prefix);
  return TextEditingValue(
    text: updated,
    selection: TextSelection.collapsed(offset: cursor + prefix.length),
  );
}

int _countNewlines(String text) {
  var count = 0;
  for (var i = 0; i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      count += 1;
    }
  }
  return count;
}

/// Alterna una casilla de tarea Markdown (`- [ ] ` <-> `- [x] `) en el índice
/// de línea indicado (0-based). Si la línea no es una tarea, devuelve el texto igual.
String toggleTaskAtLine(String text, int lineIndex) {
  final lines = text.split('\n');
  if (lineIndex < 0 || lineIndex >= lines.length) {
    return text;
  }

  final raw = lines[lineIndex];
  final hasCr = raw.endsWith('\r');
  final line = hasCr ? raw.substring(0, raw.length - 1) : raw;

  String updatedLine;
  if (line.startsWith('- [ ] ')) {
    updatedLine = '- [x] ${line.substring(6)}';
  } else if (line.startsWith('- [x] ') || line.startsWith('- [X] ')) {
    updatedLine = '- [ ] ${line.substring(6)}';
  } else {
    return text;
  }

  lines[lineIndex] = hasCr ? '$updatedLine\r' : updatedLine;
  return lines.join('\n');
}
