// Implementación en memoria exclusivamente para pruebas unitarias y de widgets.
// No se usa en la app de producción; en Android siempre se ejecuta el motor Rust.

import 'package:native_notes/models/note.dart';
import 'package:native_notes/services/native_rust_bridge.dart';

class InMemoryTestEngine implements NotesEngine {
  final Map<String, Note> _store = <String, Note>{};
  final Map<String, Note> _trash = <String, Note>{};
  int _counter = 0;

  @override
  Future<BootstrapResult> bootstrap() async {
    return BootstrapResult(
      engineVersion: await getEngineVersion(),
      storagePath: await getStoragePath(),
      notes: await listNotes(),
      trash: await listTrash(),
    );
  }

  @override
  Future<String> getEngineVersion() async => '0.1.0-test';

  @override
  Future<String> getStoragePath() async => '/tmp/test_vault';

  @override
  Future<TextStats> computeStats(String content) async {
    final words = content.trim().isEmpty
        ? 0
        : content.trim().split(RegExp(r'\s+')).length;
    final lines = content.isEmpty ? 0 : content.split('\n').length;
    return TextStats(
      wordCount: words,
      charCount: content.runes.length,
      lineCount: lines,
    );
  }

  @override
  Future<List<FormatSpan>> parseMarkdown(String content) async {
    final spans = <FormatSpan>[];
    final boldRegex = RegExp(r'\*\*(.+?)\*\*');
    for (final m in boldRegex.allMatches(content)) {
      spans.add(FormatSpan(start: m.start, end: m.start + 2, kind: SpanKind.marker));
      spans.add(FormatSpan(start: m.start + 2, end: m.end - 2, kind: SpanKind.bold));
      spans.add(FormatSpan(start: m.end - 2, end: m.end, kind: SpanKind.marker));
    }
    final strikeRegex = RegExp(r'~~(.+?)~~');
    for (final m in strikeRegex.allMatches(content)) {
      spans.add(FormatSpan(start: m.start, end: m.start + 2, kind: SpanKind.marker));
      spans.add(FormatSpan(start: m.start + 2, end: m.end - 2, kind: SpanKind.strikethrough));
      spans.add(FormatSpan(start: m.end - 2, end: m.end, kind: SpanKind.marker));
    }
    return spans;
  }

  String _excerpt(String content) {
    final collapsed = content
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join(' ');
    if (collapsed.length <= 140) return collapsed;
    return '${collapsed.substring(0, 140).trimRight()}…';
  }

  @override
  Future<Note> createNote({
    required String title,
    required String content,
  }) async {
    _counter += 1;
    final now = DateTime.now();
    final stats = await computeStats(content);
    final note = Note(
      id: 'note-$_counter',
      title: title.trim(),
      content: content,
      pinned: false,
      createdAt: now,
      updatedAt: now,
      wordCount: stats.wordCount,
      charCount: stats.charCount,
      lineCount: stats.lineCount,
      excerpt: _excerpt(content),
    );
    _store[note.id] = note;
    return note;
  }

  @override
  Future<void> trashNote(String id) async {
    final note = _store.remove(id);
    if (note == null) {
      throw NotesEngineException('No existe la nota $id');
    }
    _trash[id] = note.copyWith(deletedAt: DateTime.now(), pinned: false);
  }

  @override
  Future<List<NoteSummary>> listTrash() async {
    final items = _trash.values.toList()
      ..sort((a, b) => (b.deletedAt ?? b.updatedAt)
          .compareTo(a.deletedAt ?? a.updatedAt));
    return items.map((n) => n.toSummary()).toList();
  }

  @override
  Future<Note> restoreNote(String id) async {
    final note = _trash.remove(id);
    if (note == null) {
      throw NotesEngineException('No existe la nota $id en papelera');
    }
    final restored = Note(
      id: note.id,
      title: note.title,
      content: note.content,
      pinned: note.pinned,
      createdAt: note.createdAt,
      updatedAt: DateTime.now(),
      wordCount: note.wordCount,
      charCount: note.charCount,
      lineCount: note.lineCount,
      excerpt: note.excerpt,
      paragraphFonts: note.paragraphFonts,
    );
    _store[id] = restored;
    return restored;
  }

  @override
  Future<void> permanentlyDeleteNote(String id) async {
    if (_trash.remove(id) == null) {
      throw NotesEngineException('No existe la nota $id en papelera');
    }
  }

  @override
  Future<int> emptyTrash() async {
    final count = _trash.length;
    _trash.clear();
    return count;
  }

  @override
  Future<Note> getNote(String id) async {
    final note = _store[id];
    if (note == null) {
      throw NotesEngineException('No existe la nota $id');
    }
    return note;
  }

  @override
  Future<List<NoteSummary>> listNotes() async {
    final items = _store.values.toList()
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return items.map((n) => n.toSummary()).toList();
  }

  @override
  Future<List<NoteSummary>> searchNotes(String query) async {
    final needle = query.trim().toLowerCase();
    final all = await listNotes();
    if (needle.isEmpty) return all;
    return all.where((summary) {
      final full = _store[summary.id]!;
      return full.title.toLowerCase().contains(needle) ||
          full.content.toLowerCase().contains(needle);
    }).toList();
  }

  @override
  Future<Note> updateNote({
    required String id,
    required String title,
    required String content,
    bool? pinned,
    Map<int, String>? paragraphFonts,
  }) async {
    final existing = _store[id];
    if (existing == null) {
      throw NotesEngineException('No existe la nota $id');
    }
    final stats = await computeStats(content);
    final updated = existing.copyWith(
      title: title.trim(),
      content: content,
      pinned: pinned ?? existing.pinned,
      updatedAt: DateTime.now(),
      wordCount: stats.wordCount,
      charCount: stats.charCount,
      lineCount: stats.lineCount,
      excerpt: _excerpt(content),
      paragraphFonts: paragraphFonts != null
          ? Map<int, String>.from(paragraphFonts)
          : existing.paragraphFonts,
    );
    _store[id] = updated;
    return updated;
  }
}
