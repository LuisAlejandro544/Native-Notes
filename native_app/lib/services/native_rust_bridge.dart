// Puente FFI entre Flutter/Dart y la biblioteca nativa Rust (`libnative_notes_core.so`).
// Incluye carga inicial agrupada (`nn_bootstrap`), notas activas, papelera,
// tipografías por párrafo y parser Markdown en vivo.
// Todas las operaciones se despachan a un único Isolate persistente que abre
// la biblioteca nativa y resuelve sus símbolos una sola vez.

import 'dart:async';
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

/// Resultado de la carga inicial agrupada desde Rust.
class BootstrapResult {
  const BootstrapResult({
    required this.engineVersion,
    required this.storagePath,
    required this.notes,
    required this.trash,
  });

  final String engineVersion;
  final String storagePath;
  final List<NoteSummary> notes;
  final List<NoteSummary> trash;
}

/// Contrato abstracto del motor de notas.
abstract class NotesEngine {
  Future<BootstrapResult> bootstrap();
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

/// Caché de símbolos FFI dentro del Isolate secundario de Rust.
class _NativeSymbols {
  _NativeSymbols() : lib = _openLibrary() {
    freeString = lib.lookupFunction<_FreeNative, _FreeDart>('nn_free_string');
    bootstrap = lib.lookupFunction<_OneArgNative, _OneArgDart>('nn_bootstrap');
    engineVersion = lib.lookupFunction<_EngineVersionNative, _EngineVersionDart>(
      'nn_engine_version',
    );
    listNotes = lib.lookupFunction<_OneArgNative, _OneArgDart>('nn_list_notes');
    getNote = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>('nn_get_note');
    createNote = lib.lookupFunction<_ThreeArgsNative, _ThreeArgsDart>(
      'nn_create_note',
    );
    updateNote = lib.lookupFunction<_UpdateNative, _UpdateDart>(
      'nn_update_note',
    );
    trashNote = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
      'nn_trash_note',
    );
    listTrash = lib.lookupFunction<_OneArgNative, _OneArgDart>('nn_list_trash');
    restoreNote = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
      'nn_restore_note',
    );
    permanentlyDeleteNote = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
      'nn_permanently_delete_note',
    );
    emptyTrash = lib.lookupFunction<_OneArgNative, _OneArgDart>(
      'nn_empty_trash',
    );
    searchNotes = lib.lookupFunction<_TwoArgsNative, _TwoArgsDart>(
      'nn_search_notes',
    );
    computeStats = lib.lookupFunction<_OneArgNative, _OneArgDart>(
      'nn_compute_stats',
    );
    parseMarkdown = lib.lookupFunction<_OneArgNative, _OneArgDart>(
      'nn_parse_markdown',
    );
  }

  final DynamicLibrary lib;
  late final _FreeDart freeString;
  late final _OneArgDart bootstrap;
  late final _EngineVersionDart engineVersion;
  late final _OneArgDart listNotes;
  late final _TwoArgsDart getNote;
  late final _ThreeArgsDart createNote;
  late final _UpdateDart updateNote;
  late final _TwoArgsDart trashNote;
  late final _OneArgDart listTrash;
  late final _TwoArgsDart restoreNote;
  late final _TwoArgsDart permanentlyDeleteNote;
  late final _OneArgDart emptyTrash;
  late final _TwoArgsDart searchNotes;
  late final _OneArgDart computeStats;
  late final _OneArgDart parseMarkdown;

  static DynamicLibrary _openLibrary() {
    if (Platform.isAndroid || Platform.isLinux) {
      return DynamicLibrary.open(_androidLibName);
    }
    return DynamicLibrary.process();
  }

  String consume(Pointer<Utf8> ptr) {
    try {
      return ptr.toDartString();
    } finally {
      freeString(ptr);
    }
  }

  Map<String, dynamic> decodeEnvelope(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    if (decoded['ok'] != true) {
      throw NotesEngineException(
        decoded['error'] as String? ?? 'Error desconocido en el motor Rust.',
      );
    }
    return decoded;
  }

  Object? dispatch(String op, List<Object?> args) {
    switch (op) {
      case 'bootstrap':
        final dirPtr = (args[0] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(bootstrap(dirPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
        }
      case 'engineVersion':
        return decodeEnvelope(consume(engineVersion()))['data'];
      case 'listNotes':
        final dirPtr = (args[0] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(listNotes(dirPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
        }
      case 'getNote':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final idPtr = (args[1] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(getNote(dirPtr, idPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(idPtr);
        }
      case 'createNote':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final titlePtr = (args[1] as String).toNativeUtf8();
        final contentPtr = (args[2] as String).toNativeUtf8();
        try {
          return decodeEnvelope(
            consume(createNote(dirPtr, titlePtr, contentPtr)),
          )['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(titlePtr);
          calloc.free(contentPtr);
        }
      case 'updateNote':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final idPtr = (args[1] as String).toNativeUtf8();
        final titlePtr = (args[2] as String).toNativeUtf8();
        final contentPtr = (args[3] as String).toNativeUtf8();
        final pinFlag = args[4] as int;
        final fontsPtr = (args[5] as String).toNativeUtf8();
        try {
          return decodeEnvelope(
            consume(
              updateNote(dirPtr, idPtr, titlePtr, contentPtr, pinFlag, fontsPtr),
            ),
          )['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(idPtr);
          calloc.free(titlePtr);
          calloc.free(contentPtr);
          calloc.free(fontsPtr);
        }
      case 'trashNote':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final idPtr = (args[1] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(trashNote(dirPtr, idPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(idPtr);
        }
      case 'listTrash':
        final dirPtr = (args[0] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(listTrash(dirPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
        }
      case 'restoreNote':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final idPtr = (args[1] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(restoreNote(dirPtr, idPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(idPtr);
        }
      case 'permanentlyDeleteNote':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final idPtr = (args[1] as String).toNativeUtf8();
        try {
          return decodeEnvelope(
            consume(permanentlyDeleteNote(dirPtr, idPtr)),
          )['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(idPtr);
        }
      case 'emptyTrash':
        final dirPtr = (args[0] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(emptyTrash(dirPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
        }
      case 'searchNotes':
        final dirPtr = (args[0] as String).toNativeUtf8();
        final queryPtr = (args[1] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(searchNotes(dirPtr, queryPtr)))['data'];
        } finally {
          calloc.free(dirPtr);
          calloc.free(queryPtr);
        }
      case 'computeStats':
        final contentPtr = (args[0] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(computeStats(contentPtr)))['data'];
        } finally {
          calloc.free(contentPtr);
        }
      case 'parseMarkdown':
        final contentPtr = (args[0] as String).toNativeUtf8();
        try {
          return decodeEnvelope(consume(parseMarkdown(contentPtr)))['data'];
        } finally {
          calloc.free(contentPtr);
        }
      default:
        throw NotesEngineException('Operación FFI no soportada: $op');
    }
  }
}

/// Isolate persistente único que atiende todas las solicitudes FFI en cola.
/// Evita el alto coste de `Isolate.run()` + `dlopen()` en cada operación.
class _RustWorker {
  SendPort? _sendPort;
  Future<SendPort>? _initFuture;
  ReceivePort? _responsesPort;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};

  Future<SendPort> _ensureStarted() {
    final existing = _sendPort;
    if (existing != null) {
      return Future<SendPort>.value(existing);
    }
    return _initFuture ??= _spawn();
  }

  Future<SendPort> _spawn() async {
    final handshake = ReceivePort();
    _responsesPort = ReceivePort();
    await Isolate.spawn<_WorkerBootstrap>(
      _workerEntry,
      _WorkerBootstrap(
        handshakePort: handshake.sendPort,
        replyPort: _responsesPort!.sendPort,
      ),
      debugName: 'native_notes_rust_worker',
    );
    _responsesPort!.listen(_onResponse);
    final port = await handshake.first as SendPort;
    handshake.close();
    _sendPort = port;
    return port;
  }

  void _onResponse(dynamic message) {
    final map = message as Map<Object?, Object?>;
    final id = map['id'] as int;
    final completer = _pending.remove(id);
    if (completer == null) return;
    if (map['ok'] == true) {
      completer.complete(map['data']);
    } else {
      completer.completeError(
        NotesEngineException(
          map['error'] as String? ?? 'Error desconocido en el motor Rust.',
        ),
      );
    }
  }

  Future<Object?> invoke(String op, List<Object?> args) async {
    final port = await _ensureStarted();
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    port.send(<String, Object?>{
      'id': id,
      'op': op,
      'args': args,
    });
    return completer.future;
  }
}

class _WorkerBootstrap {
  const _WorkerBootstrap({
    required this.handshakePort,
    required this.replyPort,
  });

  final SendPort handshakePort;
  final SendPort replyPort;
}

void _workerEntry(_WorkerBootstrap config) {
  final inbox = ReceivePort();
  _NativeSymbols? symbols;
  Object? loadError;

  // Cargamos la biblioteca nativa y símbolos al nacer el worker una sola vez.
  try {
    symbols = _NativeSymbols();
  } catch (error) {
    loadError = error;
  }

  config.handshakePort.send(inbox.sendPort);

  inbox.listen((dynamic message) {
    final req = message as Map<Object?, Object?>;
    final id = req['id'] as int;
    if (symbols == null) {
      config.replyPort.send(<String, Object?>{
        'id': id,
        'ok': false,
        'error': 'No se pudo cargar el motor Rust: $loadError',
      });
      return;
    }
    final op = req['op'] as String;
    final args = (req['args'] as List<Object?>?) ?? const <Object?>[];
    try {
      final data = symbols.dispatch(op, args);
      config.replyPort.send(<String, Object?>{
        'id': id,
        'ok': true,
        'data': data,
      });
    } catch (error) {
      config.replyPort.send(<String, Object?>{
        'id': id,
        'ok': false,
        'error': error.toString(),
      });
    }
  });
}

/// Implementación real respaldada por el motor nativo en Rust.
class RustNotesEngine implements NotesEngine {
  RustNotesEngine({this._overrideStorageDir});

  final String? _overrideStorageDir;
  final _RustWorker _worker = _RustWorker();
  String? _cachedStorageDir;

  @override
  Future<String> getStoragePath() async {
    if (_overrideStorageDir != null) return _overrideStorageDir;
    if (_cachedStorageDir != null) return _cachedStorageDir!;
    final docsDir = await getApplicationDocumentsDirectory();
    final vault = Directory('${docsDir.path}/native_notes_vault');
    if (!await vault.exists()) {
      await vault.create(recursive: true);
    }
    _cachedStorageDir = vault.path;
    return vault.path;
  }

  @override
  Future<BootstrapResult> bootstrap() async {
    final storageDir = await getStoragePath();
    final raw = await _worker.invoke('bootstrap', <Object?>[storageDir])
        as Map<String, dynamic>;
    final rawNotes = raw['notes'] as List<dynamic>? ?? <dynamic>[];
    final rawTrash = raw['trash'] as List<dynamic>? ?? <dynamic>[];
    return BootstrapResult(
      engineVersion: raw['engineVersion'] as String? ?? '0.1.0',
      storagePath: storageDir,
      notes: rawNotes
          .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
      trash: rawTrash
          .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<String> getEngineVersion() async {
    final raw = await _worker.invoke('engineVersion', const <Object?>[]);
    return raw as String? ?? '0.1.0';
  }

  @override
  Future<List<NoteSummary>> listNotes() async {
    final storageDir = await getStoragePath();
    final items = await _worker.invoke('listNotes', <Object?>[storageDir])
            as List<dynamic>? ??
        <dynamic>[];
    return items
        .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Note> getNote(String id) async {
    final storageDir = await getStoragePath();
    final raw = await _worker.invoke('getNote', <Object?>[storageDir, id])
        as Map<String, dynamic>;
    return Note.fromJson(raw);
  }

  @override
  Future<Note> createNote({
    required String title,
    required String content,
  }) async {
    final storageDir = await getStoragePath();
    final raw = await _worker.invoke(
      'createNote',
      <Object?>[storageDir, title, content],
    ) as Map<String, dynamic>;
    return Note.fromJson(raw);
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
    final raw = await _worker.invoke(
      'updateNote',
      <Object?>[storageDir, id, title, content, pinFlag, fontsJson],
    ) as Map<String, dynamic>;
    return Note.fromJson(raw);
  }

  @override
  Future<void> trashNote(String id) async {
    final storageDir = await getStoragePath();
    await _worker.invoke('trashNote', <Object?>[storageDir, id]);
  }

  @override
  Future<List<NoteSummary>> listTrash() async {
    final storageDir = await getStoragePath();
    final items = await _worker.invoke('listTrash', <Object?>[storageDir])
            as List<dynamic>? ??
        <dynamic>[];
    return items
        .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Note> restoreNote(String id) async {
    final storageDir = await getStoragePath();
    final raw = await _worker.invoke('restoreNote', <Object?>[storageDir, id])
        as Map<String, dynamic>;
    return Note.fromJson(raw);
  }

  @override
  Future<void> permanentlyDeleteNote(String id) async {
    final storageDir = await getStoragePath();
    await _worker.invoke('permanentlyDeleteNote', <Object?>[storageDir, id]);
  }

  @override
  Future<int> emptyTrash() async {
    final storageDir = await getStoragePath();
    final raw = await _worker.invoke('emptyTrash', <Object?>[storageDir]);
    return (raw as num?)?.toInt() ?? 0;
  }

  @override
  Future<List<NoteSummary>> searchNotes(String query) async {
    final storageDir = await getStoragePath();
    final items = await _worker.invoke(
          'searchNotes',
          <Object?>[storageDir, query],
        ) as List<dynamic>? ??
        <dynamic>[];
    return items
        .map((e) => NoteSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<TextStats> computeStats(String content) async {
    final raw = await _worker.invoke('computeStats', <Object?>[content])
        as Map<String, dynamic>;
    return TextStats.fromJson(raw);
  }

  @override
  Future<List<FormatSpan>> parseMarkdown(String content) async {
    final items = await _worker.invoke('parseMarkdown', <Object?>[content])
            as List<dynamic>? ??
        <dynamic>[];
    return items
        .map((e) => FormatSpan.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
