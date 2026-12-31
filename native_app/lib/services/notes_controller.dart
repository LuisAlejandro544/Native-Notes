// Controlador reactivo de notas para toda la app.
// Coordina la carga desde Rust, filtros, búsqueda, creación, edición en vivo,
// fijado y eliminación, manteniendo la interfaz sincronizada en tiempo real.

import 'package:flutter/foundation.dart';

import '../models/note.dart';
import 'native_rust_bridge.dart';

class NotesController extends ChangeNotifier {
  NotesController({required NotesEngine engine}) : _engine = engine;

  final NotesEngine _engine;

  List<NoteSummary> _notes = <NoteSummary>[];
  NotesFilter _activeFilter = NotesFilter.all;
  bool _isLoading = false;
  String? _errorMessage;
  String _engineVersion = '—';
  String _storagePath = '';

  List<NoteSummary> get allNotes => List<NoteSummary>.unmodifiable(_notes);
  NotesFilter get activeFilter => _activeFilter;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get engineVersion => _engineVersion;
  String get storagePath => _storagePath;

  int get totalWordCount =>
      _notes.fold<int>(0, (sum, note) => sum + note.wordCount);

  int get pinnedCount => _notes.where((note) => note.pinned).length;

  /// Notas filtradas según la pestaña activa en la biblioteca principal.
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

  /// Carga inicial de metadatos del motor Rust y biblioteca de notas.
  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _engine.getEngineVersion(),
        _engine.getStoragePath(),
        _engine.listNotes(),
      ]);
      _engineVersion = results[0] as String;
      _storagePath = results[1] as String;
      _notes = results[2] as List<NoteSummary>;
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Recarga la lista completa desde el motor Rust.
  Future<void> refreshNotes() async {
    try {
      _errorMessage = null;
      _notes = await _engine.listNotes();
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

  /// Crea una nueva nota en disco y la inserta al inicio de la lista.
  Future<Note> createNote({String title = '', String content = ''}) async {
    final created = await _engine.createNote(title: title, content: content);
    _upsertSummary(created.toSummary());
    notifyListeners();
    return created;
  }

  /// Persiste una edición en vivo y mantiene el resumen actualizado en memoria.
  Future<Note> saveLiveEdit({
    required String id,
    required String title,
    required String content,
    bool? pinned,
  }) async {
    final updated = await _engine.updateNote(
      id: id,
      title: title,
      content: content,
      pinned: pinned,
    );
    _upsertSummary(updated.toSummary());
    notifyListeners();
    return updated;
  }

  /// Alterna el estado fijado de una nota existente.
  Future<void> togglePin(NoteSummary summary) async {
    final full = await _engine.getNote(summary.id);
    await saveLiveEdit(
      id: full.id,
      title: full.title,
      content: full.content,
      pinned: !full.pinned,
    );
  }

  /// Elimina una nota del disco y de la lista reactiva.
  Future<void> deleteNote(String id) async {
    await _engine.deleteNote(id);
    _notes = _notes.where((n) => n.id != id).toList();
    notifyListeners();
  }

  Future<List<NoteSummary>> searchNotes(String query) {
    return _engine.searchNotes(query);
  }

  Future<TextStats> computeStats(String content) {
    return _engine.computeStats(content);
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
