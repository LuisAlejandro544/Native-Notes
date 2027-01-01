// Pruebas unitarias del modelo y formato del reporte de tiempos de arranque.

import 'package:flutter_test/flutter_test.dart';
import 'package:native_notes/services/startup_metrics.dart';

void main() {
  test('StartupReport serializa, restaura y formatea reporte compartible', () {
    final original = StartupReport(
      recordedAt: DateTime(2026, 12, 31, 20, 46, 0),
      settingsLoadMs: 12,
      rustInitMs: 48,
      firstFrameMs: 190,
      totalMs: 420,
      notesCount: 7,
      engineVersion: '0.1.0',
      androidProcessMs: 230,
      androidSdkInt: 34,
      deviceLabel: 'TestPhone X',
      primaryAbi: 'arm64-v8a',
    );

    final restored = StartupReport.fromJson(original.toJson());
    expect(restored.totalMs, 420);
    expect(restored.androidProcessMs, 230);
    expect(restored.rustInitMs, 48);
    expect(restored.primaryAbi, 'arm64-v8a');

    final shareable = restored.toShareableText();
    expect(shareable, contains('420 ms'));
    expect(shareable, contains('Android (proceso -> actividad): 230 ms'));
    expect(shareable, contains('Motor Rust (init + notas + papelera): 48 ms'));
    expect(shareable, contains('arm64-v8a'));
  });
}
