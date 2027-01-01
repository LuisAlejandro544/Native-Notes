// Servicio de medición real de tiempos de arranque de Native Notes.
// Combina la marca de inicio del proceso de Android (vía MethodChannel nativo
// usando `Process.getStartElapsedRealtime()`) con cronómetros reales en Dart
// para separar: Android (proceso -> actividad), motor Flutter (actividad -> main),
// primer fotograma visible (TTID) y carga completa de ajustes + Rust (TTFD).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Registro individual de un arranque de la aplicación.
class StartupReport {
  const StartupReport({
    required this.recordedAt,
    required this.settingsLoadMs,
    required this.rustInitMs,
    required this.firstFrameMs,
    required this.totalMs,
    required this.notesCount,
    required this.engineVersion,
    this.androidProcessMs,
    this.flutterEngineInitMs,
    this.dataReadyMs,
    this.androidSdkInt,
    this.deviceLabel,
    this.primaryAbi,
  });

  final DateTime recordedAt;
  final int settingsLoadMs;
  final int rustInitMs;
  final int firstFrameMs;
  final int totalMs;
  final int notesCount;
  final String engineVersion;

  /// Milisegundos desde que Android creó el proceso hasta `MainActivity.onCreate`.
  final int? androidProcessMs;

  /// Milisegundos entre `MainActivity.onCreate` y la entrada a `main()` de Dart.
  final int? flutterEngineInitMs;

  /// Tiempo total (TTFD) hasta que ajustes y el bootstrap de Rust terminan de cargar.
  final int? dataReadyMs;

  final int? androidSdkInt;
  final String? deviceLabel;
  final String? primaryAbi;

  String get formattedTotal {
    if (totalMs >= 1000) {
      return '${(totalMs / 1000).toStringAsFixed(2)} s ($totalMs ms)';
    }
    return '$totalMs ms';
  }

  StartupReport copyWith({
    int? settingsLoadMs,
    int? rustInitMs,
    int? notesCount,
    String? engineVersion,
    int? dataReadyMs,
  }) {
    return StartupReport(
      recordedAt: recordedAt,
      settingsLoadMs: settingsLoadMs ?? this.settingsLoadMs,
      rustInitMs: rustInitMs ?? this.rustInitMs,
      firstFrameMs: firstFrameMs,
      totalMs: totalMs,
      notesCount: notesCount ?? this.notesCount,
      engineVersion: engineVersion ?? this.engineVersion,
      androidProcessMs: androidProcessMs,
      flutterEngineInitMs: flutterEngineInitMs,
      dataReadyMs: dataReadyMs ?? this.dataReadyMs,
      androidSdkInt: androidSdkInt,
      deviceLabel: deviceLabel,
      primaryAbi: primaryAbi,
    );
  }

  /// Genera un resumen listo para copiar y compartir.
  String toShareableText() {
    final buf = StringBuffer()
      ..writeln('Reporte de arranque — Native Notes')
      ..writeln('Primer frame visible (TTID): $formattedTotal');
    if (dataReadyMs != null) {
      buf.writeln('Datos listos (TTFD): $dataReadyMs ms');
    }
    if (androidProcessMs != null) {
      buf.writeln('Android (proceso -> actividad): $androidProcessMs ms');
    }
    if (flutterEngineInitMs != null) {
      buf.writeln('Motor Flutter (actividad -> main): $flutterEngineInitMs ms');
    }
    buf
      ..writeln('App (main -> primer fotograma): $firstFrameMs ms')
      ..writeln('Motor Rust (bootstrap): $rustInitMs ms')
      ..writeln('Carga de ajustes: $settingsLoadMs ms')
      ..writeln('Notas cargadas: $notesCount')
      ..writeln('Motor Rust: v$engineVersion');
    if (deviceLabel != null && deviceLabel!.isNotEmpty) {
      buf.writeln('Dispositivo: $deviceLabel');
    }
    if (androidSdkInt != null) {
      buf.writeln('Android SDK: API $androidSdkInt');
    }
    if (primaryAbi != null && primaryAbi!.isNotEmpty) {
      buf.writeln('ABI principal: $primaryAbi');
    }
    return buf.toString().trim();
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'recordedAt': recordedAt.toUtc().toIso8601String(),
      'settingsLoadMs': settingsLoadMs,
      'rustInitMs': rustInitMs,
      'firstFrameMs': firstFrameMs,
      'totalMs': totalMs,
      'notesCount': notesCount,
      'engineVersion': engineVersion,
      if (androidProcessMs != null) 'androidProcessMs': androidProcessMs,
      if (flutterEngineInitMs != null)
        'flutterEngineInitMs': flutterEngineInitMs,
      if (dataReadyMs != null) 'dataReadyMs': dataReadyMs,
      if (androidSdkInt != null) 'androidSdkInt': androidSdkInt,
      if (deviceLabel != null) 'deviceLabel': deviceLabel,
      if (primaryAbi != null) 'primaryAbi': primaryAbi,
    };
  }

  factory StartupReport.fromJson(Map<String, dynamic> json) {
    return StartupReport(
      recordedAt:
          DateTime.tryParse(json['recordedAt'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      settingsLoadMs: (json['settingsLoadMs'] as num?)?.toInt() ?? 0,
      rustInitMs: (json['rustInitMs'] as num?)?.toInt() ?? 0,
      firstFrameMs: (json['firstFrameMs'] as num?)?.toInt() ?? 0,
      totalMs: (json['totalMs'] as num?)?.toInt() ?? 0,
      notesCount: (json['notesCount'] as num?)?.toInt() ?? 0,
      engineVersion: json['engineVersion'] as String? ?? '—',
      androidProcessMs: (json['androidProcessMs'] as num?)?.toInt(),
      flutterEngineInitMs: (json['flutterEngineInitMs'] as num?)?.toInt(),
      dataReadyMs: (json['dataReadyMs'] as num?)?.toInt(),
      androidSdkInt: (json['androidSdkInt'] as num?)?.toInt(),
      deviceLabel: json['deviceLabel'] as String?,
      primaryAbi: json['primaryAbi'] as String?,
    );
  }
}

class StartupMetricsService extends ChangeNotifier {
  StartupMetricsService({this._enableDiskPersistence = true});

  static const MethodChannel _channel =
      MethodChannel('com.nativenotes.app/startup_metrics');
  static const int _maxHistoryItems = 10;

  final bool _enableDiskPersistence;
  final Stopwatch _mainStopwatch = Stopwatch();

  int _settingsLoadMs = 0;
  int _rustInitMs = 0;
  int _notesCount = 0;
  String _engineVersion = '—';
  int? _dataReadyFromMainMs;
  bool _captured = false;
  bool _dataReady = false;
  StartupReport? _latest;
  List<StartupReport> _history = <StartupReport>[];

  StartupReport? get latest => _latest;
  List<StartupReport> get history => List<StartupReport>.unmodifiable(_history);

  void startMainClock() {
    if (!_mainStopwatch.isRunning) {
      _mainStopwatch.start();
    }
  }

  void recordSettingsLoad(int ms) {
    _settingsLoadMs = ms;
  }

  void recordRustInit(
    int ms, {
    required int notesCount,
    required String engineVersion,
  }) {
    _rustInitMs = ms;
    _notesCount = notesCount;
    _engineVersion = engineVersion;
  }

  /// Carga historial previo y registra el primer fotograma visible (TTID).
  Future<void> captureFirstFrame() async {
    if (_captured) return;
    _captured = true;
    final firstFrameMs = _mainStopwatch.elapsedMilliseconds;

    await _loadHistory();

    int? androidProcessMs;
    int? totalFromProcessMs;
    int? flutterEngineInitMs;
    int? androidSdkInt;
    String? deviceLabel;
    String? primaryAbi;

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getStartupTimings',
      );
      if (raw != null) {
        final processToActivity = (raw['processToActivityMs'] as num?)?.toInt();
        final processToNow = (raw['processToNowMs'] as num?)?.toInt();
        if (processToActivity != null && processToActivity >= 0) {
          androidProcessMs = processToActivity;
        }
        if (processToNow != null && processToNow >= firstFrameMs) {
          totalFromProcessMs = processToNow;
        }
        if (androidProcessMs != null && totalFromProcessMs != null) {
          final gap = totalFromProcessMs - androidProcessMs - firstFrameMs;
          flutterEngineInitMs = gap > 0 ? gap : 0;
        }
        androidSdkInt = (raw['sdkInt'] as num?)?.toInt();
        deviceLabel = raw['deviceLabel'] as String?;
        primaryAbi = raw['primaryAbi'] as String?;
      }
    } on MissingPluginException {
      // En tests unitarios/desktop no existe el canal nativo de Android.
    } catch (_) {
      // Conservamos al menos las métricas reales de Dart y Rust.
    }

    final totalMs = totalFromProcessMs ??
        (androidProcessMs != null
            ? androidProcessMs + firstFrameMs
            : firstFrameMs);

    final preDataReady = _dataReadyFromMainMs;
    final int? dataReadyMs = preDataReady != null
        ? _computeDataReadyTotal(
            totalMs: totalMs,
            firstFrameMs: firstFrameMs,
            dataReadyFromMainMs: preDataReady,
          )
        : null;

    final report = StartupReport(
      recordedAt: DateTime.now(),
      settingsLoadMs: _settingsLoadMs,
      rustInitMs: _rustInitMs,
      firstFrameMs: firstFrameMs,
      totalMs: totalMs,
      notesCount: _notesCount,
      engineVersion: _engineVersion,
      androidProcessMs: androidProcessMs,
      flutterEngineInitMs: flutterEngineInitMs,
      dataReadyMs: dataReadyMs,
      androidSdkInt: androidSdkInt,
      deviceLabel: deviceLabel,
      primaryAbi: primaryAbi,
    );

    _latest = report;
    _history =
        <StartupReport>[report, ..._history].take(_maxHistoryItems).toList();
    notifyListeners();
    await _saveHistory();
  }

  /// Actualiza el reporte actual cuando ajustes y el bootstrap Rust finalizan (TTFD).
  Future<void> markDataReady({
    required int notesCount,
    required String engineVersion,
  }) async {
    if (_dataReady) return;
    _dataReady = true;
    _notesCount = notesCount;
    _engineVersion = engineVersion;
    _dataReadyFromMainMs = _mainStopwatch.elapsedMilliseconds;
    _mainStopwatch.stop();

    final current = _latest;
    if (current == null) {
      // Si los datos terminaron antes que el MethodChannel del primer frame,
      // `captureFirstFrame()` aplicará `_dataReadyFromMainMs` al crear el reporte.
      return;
    }

    final updated = current.copyWith(
      settingsLoadMs: _settingsLoadMs,
      rustInitMs: _rustInitMs,
      notesCount: _notesCount,
      engineVersion: _engineVersion,
      dataReadyMs: _computeDataReadyTotal(
        totalMs: current.totalMs,
        firstFrameMs: current.firstFrameMs,
        dataReadyFromMainMs: _dataReadyFromMainMs!,
      ),
    );
    _latest = updated;
    if (_history.isNotEmpty) {
      _history = <StartupReport>[updated, ..._history.skip(1)];
    } else {
      _history = <StartupReport>[updated];
    }
    notifyListeners();
    await _saveHistory();
  }

  int _computeDataReadyTotal({
    required int totalMs,
    required int firstFrameMs,
    required int dataReadyFromMainMs,
  }) {
    final preMainOffset = totalMs - firstFrameMs;
    final candidate = preMainOffset + dataReadyFromMainMs;
    return candidate >= 0 ? candidate : totalMs;
  }

  /// Permite precargar un reporte en pruebas de interfaz.
  @visibleForTesting
  void seedReportForTest(StartupReport report) {
    _latest = report;
    _history = <StartupReport>[report];
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _history = _latest != null ? <StartupReport>[_latest!] : <StartupReport>[];
    notifyListeners();
    await _saveHistory();
  }

  Future<File> _historyFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/native_notes_startup_history.json');
  }

  Future<void> _loadHistory() async {
    if (!_enableDiskPersistence) return;
    try {
      final file = await _historyFile();
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as List<dynamic>;
      _history = decoded
          .whereType<Map<String, dynamic>>()
          .map(StartupReport.fromJson)
          .toList();
    } catch (_) {
      _history = <StartupReport>[];
    }
  }

  Future<void> _saveHistory() async {
    if (!_enableDiskPersistence) return;
    try {
      final file = await _historyFile();
      final encoded = jsonEncode(_history.map((e) => e.toJson()).toList());
      await file.writeAsString(encoded, flush: true);
    } catch (_) {
      // No interrumpir el arranque si falla la escritura del historial.
    }
  }
}
