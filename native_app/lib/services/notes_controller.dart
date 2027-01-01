// Controlador reactivo de notas activas y papelera.
// Coordina la carga desde Rust, filtros, búsqueda, creación, edición en vivo,
// tipografías por párrafo, fijado, papelera y restauración.

import 'package:flutter/foundation.dart';

import '../models/note.dart';
import 'native_rust_bridge.dart';

class NotesController extends ChangeNotifier {
  NotesController({required this._engine});

  final NotesEngine _engine;

  List<NoteSummary> _notes = <NoteSummary>[];
  List<NoteSummary> _trash = <NoteSummary>[];
  NotesFilter _activeFilter = NotesFilter.all;
  bool _isLoading = false;
  String? _errorMessage;
  String _engineVersion = '—';
  String _storagePath = '';

  List<NoteSummary> get allNotes => List<NoteSummary>.unmodifiable(_notes);
  List<NoteSummary> get trashNotes => List<NoteSummary>.unmodifiable(_trash);
  NotesFilter get activeFilter => _activeFilter;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get engineVersion => _engineVersion;
  String get storagePath => _storagePath;

  int get totalWordCount =>
      _notes.fold<int>(0, (sum, note) => sum + note.wordCount);

  int get pinnedCount => _notes.where((note) => note.pinned).length;
  int get trashCount => _trash.length;

  List<NoteSummary> get visibleNotes {
    switch (_activeFilter) {
      case NotesFilter.all:
        return allNotes;
      case NotesFilter.pinned:
        return _notes.where((n) => n.pinned).toList(growable: false);
      case NotesFilter.recent:
        final sorted = List<NoteSummary>.from(_notes)
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return sorted.take(10).toList(growable: false);
    }
  }

  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _engine.getEngineVersion(),
        _engine.getStoragePath(),
        _engine.listNotes(),
        _engine.listTrash(),
      ]);
      _engineVersion = results[0] as String;
      _storagePath = results[1] as String;
      _notes = results[2] as List<NoteSummary>;
      _trash = results[3] as List<NoteSummary>;
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshNotes() async {
    try {
      _errorMessage = null;
      final results = await Future.wait<List<NoteSummary>>(<Future<List<NoteSummary>>>[
        _engine.listNotes(),
        _engine.listTrash(),
      ]);
      _notes = results[0];
      _trash = results[1];
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  void setFilter(NotesFilter filter) {
    if (_activeFilter == filter) return;
    _activeFilter = filter;
    notifyListeners();
  }

  Future<Note> getNote(String id) => _engine.getNote(id);

  Future<Note> createNote({String title = '', String content = ''}) async {
    final created = await _engine.createNote(title: title, content: content);
    _upsertSummary(created.toSummary());
    notifyListeners();
    return created;
  }

  Future<Note> saveLiveEdit({
    required String id,
    required String title,
    required String content,
    bool? pinned,
    Map<int, String>? paragraphFonts,
  }) async {
    final updated = await _engine.updateNote(
      id: id,
      title: title,
      content: content,
      pinned: pinned,
      paragraphFonts: paragraphFonts,
    );
    _upsertSummary(updated.toSummary());
    notifyListeners();
    return updated;
  }

  Future<void> togglePin(NoteSummary summary) async {
    final full = await _engine.getNote(summary.id);
    await saveLiveEdit(
      id: full.id,
      title: full.title,
      content: full.content,
      pinned: !full.pinned,
      paragraphFonts: full.paragraphFonts,
    );
  }

  /// Envía la nota a la papelera de reciclaje sin borrarla definitivamente.
  Future<void> deleteNote(String id) async {
    await _engine.trashNote(id);
    _notes = _notes.where((n) => n.id != id).toList();
    _trash = await _engine.listTrash();
    notifyListeners();
  }

  /// Restaura una nota desde la papelera a la biblioteca activa.
  Future<Note> restoreNote(String id) async {
    final restored = await _engine.restoreNote(id);
    _trash = _trash.where((n) => n.id != id).toList();
    _upsertSummary(restored.toSummary());
    notifyListeners();
    return restored;
  }

  /// Elimina definitivamente una nota de la papelera.
  Future<void> permanentlyDeleteNote(String id) async {
    await _engine.permanentlyDeleteNote(id);
    _trash = _trash.where((n) => n.id != id).toList();
    notifyListeners();
  }

  /// Vacía por completo la papelera.
  Future<int> emptyTrash() async {
    final removed = await _engine.emptyTrash();
    _trash = <NoteSummary>[];
    notifyListeners();
    return removed;
  }

  Future<List<NoteSummary>> searchNotes(String query) {
    return _engine.searchNotes(query);
  }

  Future<TextStats> computeStats(String content) {
    return _engine.computeStats(content);
  }

  Future<List<FormatSpan>> parseMarkdown(String content) {
    return _engine.parseMarkdown(content);
  }

  void _upsertSummary(NoteSummary summary) {
    final updated = _notes.where((n) => n.id != summary.id).toList();
    updated.add(summary);
    updated.sort((a, b) {
      if (a.pinned != b.pinned) {
        return a.pinned ? -1 : 1;
      }
      final dateCmp = b.updatedAt.compareTo(a.updatedAt);
      if (dateCmp != 0) return dateCmp;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    _notes = updated;
  }
}
