// Puente FFI entre Flutter/Dart y la biblioteca nativa Rust (`libnative_notes_core.so`).
// Incluye notas activas, papelera, tipografías por párrafo y parser Markdown en vivo.
// Todas las operaciones se ejecutan en un Isolate secundario para no frenar la UI.

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path_provider/path_provider.dart';

import '../models/note.dart';

/// Error tipado devuelto cuando el motor Rust responde con `ok: false`.
class NotesEngineException implements Exception {
  const NotesEngineException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Contrato abstracto del motor de notas.
abstract class NotesEngine {
  Future<String> getEngineVersion();
  Future<String> getStoragePath();
  Future<List<NoteSummary>> listNotes();
  Future<Note> getNote(String id);
  Future<Note> createNote({required String title, required String content});
  Future<Note> updateNote({
    required String id,
    required String title,
    required String content,
    bool? pinned,
    Map<int, String>? paragraphFonts,
  });
  Future<void> trashNote(String id);
  Future<List<NoteSummary>> listTrash();
  Future<Note> restoreNote(String id);
  Future<void> permanentlyDeleteNote(String id);
  Future<int> emptyTrash();
  Future<List<NoteSummary>> searchNotes(String query);
  Future<TextStats> computeStats(String content);
  Future<List<FormatSpan>> parseMarkdown(String content);
}

// Firmas nativas C-ABI de `libnative_notes_core.so`.
typedef _EngineVersionNative = Pointer<Utf8> Function();
typedef _EngineVersionDart = Pointer<Utf8> Function();

typedef _OneArgNative = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _OneArgDart = Pointer<Utf8> Function(Pointer<Utf8>);

typedef _TwoArgsNative = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _TwoArgsDart = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);

typedef _ThreeArgsNative = Pointer<Utf8> Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);
typedef _ThreeArgsDart = Pointer<Utf8> Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);

typedef _UpdateNative = Pointer<Utf8> Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Int32,
  Pointer<Utf8>,
);
typedef _UpdateDart = Pointer<Utf8> Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  int,
  Pointer<Utf8>,
);

typedef _FreeNative = Void Function(Pointer<Utf8>);
typedef _FreeDart = void Function(Pointer<Utf8>);

const String _androidLibName = 'libnative_notes_core.so';

DynamicLibrary _openLibrary() {
  if (Platform.isAndroid || Platform.isLinux) {
    return DynamicLibrary.open(_androidLibName);
  }
  return DynamicLibrary.process();
}

String _consumeCString(DynamicLibrary lib, Pointer<Utf8> ptr) {
  final freeFn = lib.lookupFunction<_FreeNative, _FreeDart>('nn_free_string');
  try {
    return ptr.toDartString();
  } finally {
    freeFn(ptr);
  }
}

Map<String, dynamic> _decodeEnvelope(String rawJson) {
  final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
  if (decoded['ok'] != true) {
    throw NotesEngineException(
      decoded['error'] as String? ?? 'Error desconocido en el motor Rust.',
    );
  }
  return decoded;
}

/// Implementación real respaldada por el motor nativo en Rust.
class RustNotesEngine implements NotesEngine {
  RustNotesEngine({this._overrideStorageDir});

  final String? _overrideStorageDir;
  String? _cachedStorageDir;

  @override
  Future<String> getStoragePath() async {
    if (_overrideStorageDir != null) return _overrideStorageDir;
    if (_cachedStorageDir != null) return _cachedStorageDir!;
    final docsDir = await getApplicationDocumentsDirectory();
    final path = '${docsDir.path}/native_notes_vault';
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cachedStorageDir = path;
    return path;
  }

  @override
  Future<String> getEngineVersion() {
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_EngineVersionNative, _EngineVersionDart>(
        'nn_engine_version',
      );
      final envelope = _decodeEnvelope(_consumeCString(lib, fn()));
      return envelope['data'] as String? ?? '0.1.0';
    });
  }

  @override
  Future<List<NoteSummary>> listNotes() async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_OneArgNative, _OneArgDart>('nn_list_notes');
      final dirPtr = storageDir.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(_consumeCString(lib, fn(dirPtr)));
        final items = (envelope['data'] as List<dynamic>? ?? <dynamic>[]);
        return items
            .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      } finally {
        calloc.free(dirPtr);
      }
    });
  }

  @override
  Future<Note> getNote(String id) async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>('nn_get_note');
      final dirPtr = storageDir.toNativeUtf8();
      final idPtr = id.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(
          _consumeCString(lib, fn(dirPtr, idPtr)),
        );
        return Note.fromJson(envelope['data'] as Map<String, dynamic>);
      } finally {
        calloc.free(dirPtr);
        calloc.free(idPtr);
      }
    });
  }

  @override
  Future<Note> createNote({
    required String title,
    required String content,
  }) async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_ThreeArgsNative, _ThreeArgsDart>(
        'nn_create_note',
      );
      final dirPtr = storageDir.toNativeUtf8();
      final titlePtr = title.toNativeUtf8();
      final contentPtr = content.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(
          _consumeCString(lib, fn(dirPtr, titlePtr, contentPtr)),
        );
        return Note.fromJson(envelope['data'] as Map<String, dynamic>);
      } finally {
        calloc.free(dirPtr);
        calloc.free(titlePtr);
        calloc.free(contentPtr);
      }
    });
  }

  @override
  Future<Note> updateNote({
    required String id,
    required String title,
    required String content,
    bool? pinned,
    Map<int, String>? paragraphFonts,
  }) async {
    final storageDir = await getStoragePath();
    final pinFlag = pinned == null ? -1 : (pinned ? 1 : 0);
    String fontsJson = '';
    if (paragraphFonts != null) {
      final map = <String, String>{};
      paragraphFonts.forEach((key, value) {
        if (value != 'sans') {
          map[key.toString()] = value;
        }
      });
      fontsJson = jsonEncode(map);
    }

    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_UpdateNative, _UpdateDart>(
        'nn_update_note',
      );
      final dirPtr = storageDir.toNativeUtf8();
      final idPtr = id.toNativeUtf8();
      final titlePtr = title.toNativeUtf8();
      final contentPtr = content.toNativeUtf8();
      final fontsPtr = fontsJson.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(
          _consumeCString(
            lib,
            fn(dirPtr, idPtr, titlePtr, contentPtr, pinFlag, fontsPtr),
          ),
        );
        return Note.fromJson(envelope['data'] as Map<String, dynamic>);
      } finally {
        calloc.free(dirPtr);
        calloc.free(idPtr);
        calloc.free(titlePtr);
        calloc.free(contentPtr);
        calloc.free(fontsPtr);
      }
    });
  }

  @override
  Future<void> trashNote(String id) async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
        'nn_trash_note',
      );
      final dirPtr = storageDir.toNativeUtf8();
      final idPtr = id.toNativeUtf8();
      try {
        _decodeEnvelope(_consumeCString(lib, fn(dirPtr, idPtr)));
      } finally {
        calloc.free(dirPtr);
        calloc.free(idPtr);
      }
    });
  }

  @override
  Future<List<NoteSummary>> listTrash() async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_OneArgNative, _OneArgDart>('nn_list_trash');
      final dirPtr = storageDir.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(_consumeCString(lib, fn(dirPtr)));
        final items = (envelope['data'] as List<dynamic>? ?? <dynamic>[]);
        return items
            .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      } finally {
        calloc.free(dirPtr);
      }
    });
  }

  @override
  Future<Note> restoreNote(String id) async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
        'nn_restore_note',
      );
      final dirPtr = storageDir.toNativeUtf8();
      final idPtr = id.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(
          _consumeCString(lib, fn(dirPtr, idPtr)),
        );
        return Note.fromJson(envelope['data'] as Map<String, dynamic>);
      } finally {
        calloc.free(dirPtr);
        calloc.free(idPtr);
      }
    });
  }

  @override
  Future<void> permanentlyDeleteNote(String id) async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
        'nn_permanently_delete_note',
      );
      final dirPtr = storageDir.toNativeUtf8();
      final idPtr = id.toNativeUtf8();
      try {
        _decodeEnvelope(_consumeCString(lib, fn(dirPtr, idPtr)));
      } finally {
        calloc.free(dirPtr);
        calloc.free(idPtr);
      }
    });
  }

  @override
  Future<int> emptyTrash() async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_OneArgNative, _OneArgDart>('nn_empty_trash');
      final dirPtr = storageDir.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(_consumeCString(lib, fn(dirPtr)));
        return (envelope['data'] as num?)?.toInt() ?? 0;
      } finally {
        calloc.free(dirPtr);
      }
    });
  }

  @override
  Future<List<NoteSummary>> searchNotes(String query) async {
    final storageDir = await getStoragePath();
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
        'nn_search_notes',
      );
      final dirPtr = storageDir.toNativeUtf8();
      final queryPtr = query.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(
          _consumeCString(lib, fn(dirPtr, queryPtr)),
        );
        final items = (envelope['data'] as List<dynamic>? ?? <dynamic>[]);
        return items
            .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      } finally {
        calloc.free(dirPtr);
        calloc.free(queryPtr);
      }
    });
  }

  @override
  Future<TextStats> computeStats(String content) {
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_OneArgNative, _OneArgDart>(
        'nn_compute_stats',
      );
      final contentPtr = content.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(_consumeCString(lib, fn(contentPtr)));
        return TextStats.fromJson(envelope['data'] as Map<String, dynamic>);
      } finally {
        calloc.free(contentPtr);
      }
    });
  }

  @override
  Future<List<FormatSpan>> parseMarkdown(String content) {
    return Isolate.run(() {
      final lib = _openLibrary();
      final fn = lib.lookupFunction<_OneArgNative, _OneArgDart>(
        'nn_parse_markdown',
      );
      final contentPtr = content.toNativeUtf8();
      try {
        final envelope = _decodeEnvelope(_consumeCString(lib, fn(contentPtr)));
        final items = (envelope['data'] as List<dynamic>? ?? <dynamic>[]);
        return items
            .map((e) => FormatSpan.fromJson(e as Map<String, dynamic>))
            .toList();
      } finally {
        calloc.free(contentPtr);
      }
    });
  }
}
