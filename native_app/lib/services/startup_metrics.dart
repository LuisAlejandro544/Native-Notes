// Servicio de medición real de tiempos de arranque de Native Notes.
// Combina la marca de inicio del proceso de Android (vía MethodChannel nativo
// usando `Process.getStartElapsedRealtime()`) con cronómetros reales en Dart
// para ajustes, motor Rust y primer fotograma dibujado.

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
  final int? androidSdkInt;
  final String? deviceLabel;
  final String? primaryAbi;

  String get formattedTotal {
    if (totalMs >= 1000) {
      return '${(totalMs / 1000).toStringAsFixed(2)} s ($totalMs ms)';
    }
    return '$totalMs ms';
  }

  /// Genera un resumen listo para copiar y compartir.
  String toShareableText() {
    final buf = StringBuffer()
      ..writeln('Reporte de arranque — Native Notes')
      ..writeln('Total real: $formattedTotal');
    if (androidProcessMs != null) {
      buf.writeln('Android (proceso -> actividad): $androidProcessMs ms');
    }
    buf
      ..writeln('Flutter (main -> primer fotograma): $firstFrameMs ms')
      ..writeln('Carga de ajustes: $settingsLoadMs ms')
      ..writeln('Motor Rust (init + notas + papelera): $rustInitMs ms')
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
      if (androidSdkInt != null) 'androidSdkInt': androidSdkInt,
      if (deviceLabel != null) 'deviceLabel': deviceLabel,
      if (primaryAbi != null) 'primaryAbi': primaryAbi,
    };
  }

  factory StartupReport.fromJson(Map<String, dynamic> json) {
    return StartupReport(
      recordedAt: DateTime.tryParse(json['recordedAt'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      settingsLoadMs: (json['settingsLoadMs'] as num?)?.toInt() ?? 0,
      rustInitMs: (json['rustInitMs'] as num?)?.toInt() ?? 0,
      firstFrameMs: (json['firstFrameMs'] as num?)?.toInt() ?? 0,
      totalMs: (json['totalMs'] as num?)?.toInt() ?? 0,
      notesCount: (json['notesCount'] as num?)?.toInt() ?? 0,
      engineVersion: json['engineVersion'] as String? ?? '—',
      androidProcessMs: (json['androidProcessMs'] as num?)?.toInt(),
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
  bool _captured = false;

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

  /// Carga historial previo y registra el arranque actual al dibujarse el primer frame.
  Future<void> captureFirstFrame() async {
    if (_captured) return;
    _captured = true;
    _mainStopwatch.stop();
    final firstFrameMs = _mainStopwatch.elapsedMilliseconds;

    await _loadHistory();

    int? androidProcessMs;
    int? totalFromProcessMs;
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
        androidSdkInt = (raw['sdkInt'] as num?)?.toInt();
        deviceLabel = raw['deviceLabel'] as String?;
        primaryAbi = raw['primaryAbi'] as String?;
      }
    } on MissingPluginException {
      // En tests unitarios/desktop no existe el canal nativo de Android.
    } catch (_) {
      // Conservamos al menos las métricas reales de Dart y Rust.
    }

    final report = StartupReport(
      recordedAt: DateTime.now(),
      settingsLoadMs: _settingsLoadMs,
      rustInitMs: _rustInitMs,
      firstFrameMs: firstFrameMs,
      totalMs: totalFromProcessMs ??
          (androidProcessMs != null ? androidProcessMs + firstFrameMs : firstFrameMs),
      notesCount: _notesCount,
      engineVersion: _engineVersion,
      androidProcessMs: androidProcessMs,
      androidSdkInt: androidSdkInt,
      deviceLabel: deviceLabel,
      primaryAbi: primaryAbi,
    );

    _latest = report;
    _history = <StartupReport>[report, ..._history].take(_maxHistoryItems).toList();
    notifyListeners();
    await _saveHistory();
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
