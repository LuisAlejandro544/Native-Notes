// Pruebas unitarias del modelo y formato del reporte de tiempos de arranque.

import 'package:flutter_test/flutter_test.dart';
import 'package:native_notes/services/startup_metrics.dart';

void main() {
  test('StartupReport serializa, restaura y formatea reporte compartible', () {
    final original = StartupReport(
      recordedAt: DateTime(2026, 12, 31, 20, 46, 0),
      settingsLoadMs: 12,
      rustInitMs: 48,
      firstFrameMs: 110,
      totalMs: 420,
      notesCount: 7,
      engineVersion: '0.1.0',
      androidProcessMs: 108,
      flutterEngineInitMs: 202,
      dataReadyMs: 465,
      androidSdkInt: 34,
      deviceLabel: 'TECNO KL5',
      primaryAbi: 'arm64-v8a',
    );

    final restored = StartupReport.fromJson(original.toJson());
    expect(restored.totalMs, 420);
    expect(restored.androidProcessMs, 108);
    expect(restored.flutterEngineInitMs, 202);
    expect(restored.dataReadyMs, 465);
    expect(restored.rustInitMs, 48);
    expect(restored.deviceLabel, 'TECNO KL5');
    expect(restored.primaryAbi, 'arm64-v8a');

    final shareable = restored.toShareableText();
    expect(shareable, contains('Primer frame visible (TTID): 420 ms'));
    expect(shareable, contains('Datos listos (TTFD): 465 ms'));
    expect(shareable, contains('Android (proceso -> actividad): 108 ms'));
    expect(shareable, contains('Motor Flutter (actividad -> main): 202 ms'));
    expect(shareable, contains('Motor Rust (bootstrap): 48 ms'));
    expect(shareable, contains('TECNO KL5'));
    expect(shareable, contains('arm64-v8a'));
  });
}
