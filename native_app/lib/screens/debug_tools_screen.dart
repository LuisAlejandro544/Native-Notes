// Pantalla de Herramientas de depuración accesible desde Ajustes.
// Muestra el desglose real del arranque en tres segmentos exactos
// (Android, motor Flutter y app hasta primer frame), más el tiempo hasta que
// los datos y el bootstrap de Rust quedan listos (TTFD).

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/startup_metrics.dart';
import '../theme/app_theme.dart';

class DebugToolsScreen extends StatelessWidget {
  const DebugToolsScreen({super.key});

  Future<void> _copyReport(BuildContext context, StartupReport report) async {
    await Clipboard.setData(ClipboardData(text: report.toShareableText()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reporte de arranque copiado.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final metrics = context.watch<StartupMetricsService>();
    final latest = metrics.latest;
    final history = metrics.history;
    final dateFmt = DateFormat('dd/MM · HH:mm:ss');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Herramientas de depuración'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          const _SectionHeader(title: 'Tiempo de arranque'),
          if (latest == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Todavía se están registrando las métricas de este arranque.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            )
          else ...<Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Última apertura real (primer frame)',
                      style: AppTheme.monoCounter(context),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      latest.formattedTotal,
                      key: const Key('debug_total_startup_text'),
                      style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                            color: p.accent,
                            fontSize: 34,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      latest.androidProcessMs != null
                          ? 'Medido desde que Android creó el proceso hasta el primer fotograma visible.'
                          : 'Medido desde el inicio de Dart hasta el primer fotograma visible.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    _PhaseBreakdownBar(report: latest),
                    const SizedBox(height: 16),
                    if (latest.androidProcessMs != null) ...<Widget>[
                      _MetricRow(
                        color: p.accent,
                        label: 'Android (proceso → actividad)',
                        value: '${latest.androidProcessMs} ms',
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (latest.flutterEngineInitMs != null) ...<Widget>[
                      _MetricRow(
                        color: p.mutedInk,
                        label: 'Motor Flutter (actividad → main)',
                        value: '${latest.flutterEngineInitMs} ms',
                      ),
                      const SizedBox(height: 10),
                    ],
                    _MetricRow(
                      color: p.saved,
                      label: 'App (main → primer frame)',
                      value: '${latest.firstFrameMs} ms',
                    ),
                    if (latest.dataReadyMs != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Divider(color: p.border),
                      const SizedBox(height: 10),
                      _MetricRow(
                        color: p.accent,
                        label: 'Datos listos (TTFD)',
                        value: '${latest.dataReadyMs} ms',
                      ),
                    ],
                    const SizedBox(height: 10),
                    _MetricRow(
                      color: p.ink,
                      label: 'Motor Rust (bootstrap)',
                      value: '${latest.rustInitMs} ms',
                    ),
                    const SizedBox(height: 10),
                    _MetricRow(
                      color: p.mutedInk,
                      label: 'Carga de ajustes',
                      value: '${latest.settingsLoadMs} ms',
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('copy_startup_report_button'),
                        onPressed: () => _copyReport(context, latest),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copiar reporte'),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionHeader(title: 'Entorno detectado'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: <Widget>[
                    _InfoRow(
                      label: 'Notas cargadas',
                      value: '${latest.notesCount}',
                    ),
                    const SizedBox(height: 10),
                    Divider(color: p.border),
                    const SizedBox(height: 10),
                    _InfoRow(
                      label: 'Motor Rust',
                      value: 'v${latest.engineVersion}',
                    ),
                    if (latest.deviceLabel != null &&
                        latest.deviceLabel!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Divider(color: p.border),
                      const SizedBox(height: 10),
                      _InfoRow(
                        label: 'Dispositivo',
                        value: latest.deviceLabel!,
                      ),
                    ],
                    if (latest.androidSdkInt != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Divider(color: p.border),
                      const SizedBox(height: 10),
                      _InfoRow(
                        label: 'Android SDK',
                        value: 'API ${latest.androidSdkInt}',
                      ),
                    ],
                    if (latest.primaryAbi != null &&
                        latest.primaryAbi!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Divider(color: p.border),
                      const SizedBox(height: 10),
                      _InfoRow(
                        label: 'Arquitectura',
                        value: latest.primaryAbi!,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (history.isNotEmpty) ...<Widget>[
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                const _SectionHeader(title: 'Historial reciente'),
                if (history.length > 1)
                  TextButton(
                    onPressed: metrics.clearHistory,
                    child: Text(
                      'Limpiar',
                      style: TextStyle(color: p.danger),
                    ),
                  ),
              ],
            ),
            Card(
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < history.length; i++) ...<Widget>[
                    if (i > 0) Divider(color: p.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  dateFmt.format(history[i].recordedAt),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  history[i].flutterEngineInitMs != null
                                      ? 'Motor ${history[i].flutterEngineInitMs} ms · Rust ${history[i].rustInitMs} ms'
                                      : history[i].androidProcessMs != null
                                          ? 'Android ${history[i].androidProcessMs} ms · Rust ${history[i].rustInitMs} ms'
                                          : 'App ${history[i].firstFrameMs} ms · Rust ${history[i].rustInitMs} ms',
                                  style: AppTheme.monoCounter(context),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${history[i].totalMs} ms',
                            style: AppTheme.monoCounter(
                              context,
                              color: i == 0 ? p.accent : p.ink,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhaseBreakdownBar extends StatelessWidget {
  const _PhaseBreakdownBar({required this.report});

  final StartupReport report;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final android = (report.androidProcessMs ?? 0).clamp(0, 100000);
    final engine = (report.flutterEngineInitMs ?? 0).clamp(0, 100000);
    final app = report.firstFrameMs.clamp(1, 100000);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 10,
        child: Row(
          children: <Widget>[
            if (android > 0)
              Expanded(
                flex: android,
                child: Container(color: p.accent),
              ),
            if (engine > 0)
              Expanded(
                flex: engine,
                child: Container(color: p.mutedInk),
              ),
            Expanded(
              flex: app,
              child: Container(color: p.saved),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 13.5, color: p.ink),
          ),
        ),
        Text(
          value,
          style: AppTheme.monoCounter(context, color: p.ink),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: AppTheme.monoCounter(context, color: p.accent),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: AppTheme.monoCounter(
          context,
          color: context.palette.mutedInk,
        ).copyWith(letterSpacing: 1.1),
      ),
    );
  }
}
