// Pantalla de ajustes de apariencia, vista de biblioteca, tipografía del editor,
// acceso a la papelera y detalles reales del motor nativo Rust.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/note.dart';
import '../services/notes_controller.dart';
import '../services/settings_controller.dart';
import '../services/startup_metrics.dart';
import '../theme/app_theme.dart';
import 'debug_tools_screen.dart';
import 'trash_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settingsCtrl = context.watch<SettingsController>();
    final notesCtrl = context.watch<NotesController>();
    final startupMetrics = context.watch<StartupMetricsService>();
    final settings = settingsCtrl.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajustes'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          const _SectionHeader(title: 'Apariencia'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Tema de lectura',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<AppThemePreference>(
                    segments: const <ButtonSegment<AppThemePreference>>[
                      ButtonSegment<AppThemePreference>(
                        value: AppThemePreference.light,
                        label: Text('Claro'),
                        icon: Icon(Icons.light_mode_outlined, size: 18),
                      ),
                      ButtonSegment<AppThemePreference>(
                        value: AppThemePreference.dark,
                        label: Text('Oscuro'),
                        icon: Icon(Icons.dark_mode_outlined, size: 18),
                      ),
                      ButtonSegment<AppThemePreference>(
                        value: AppThemePreference.system,
                        label: Text('Auto'),
                        icon: Icon(Icons.brightness_auto_outlined, size: 18),
                      ),
                    ],
                    selected: <AppThemePreference>{settings.themePreference},
                    onSelectionChanged: (selection) {
                      settingsCtrl.setThemePreference(selection.first);
                    },
                  ),
                  const SizedBox(height: 20),
                  Divider(color: p.border),
                  const SizedBox(height: 16),
                  Text(
                    'Vista de la biblioteca',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<LibraryLayout>(
                    segments: const <ButtonSegment<LibraryLayout>>[
                      ButtonSegment<LibraryLayout>(
                        value: LibraryLayout.list,
                        label: Text('Lista'),
                        icon: Icon(Icons.view_agenda_outlined, size: 18),
                      ),
                      ButtonSegment<LibraryLayout>(
                        value: LibraryLayout.grid,
                        label: Text('Cuadrícula'),
                        icon: Icon(Icons.grid_view_rounded, size: 18),
                      ),
                    ],
                    selected: <LibraryLayout>{settings.libraryLayout},
                    onSelectionChanged: (selection) {
                      settingsCtrl.setLibraryLayout(selection.first);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Editor'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Tamaño del texto',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${settings.editorFontSize.round()} pt',
                        style: AppTheme.monoCounter(context, color: p.accent),
                      ),
                    ],
                  ),
                  Slider(
                    value: settings.editorFontSize,
                    min: 14,
                    max: 24,
                    divisions: 10,
                    activeColor: p.accent,
                    onChanged: settingsCtrl.setEditorFontSize,
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surfaceSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      'Así se verá el texto mientras escribes en vivo.',
                      style: AppTheme.editorBody(
                        context,
                        settings.editorFontSize,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Papelera y datos'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: Icon(Icons.delete_outline_rounded, color: p.accent),
                  title: const Text('Papelera de reciclaje'),
                  subtitle: Text(
                    notesCtrl.trashCount == 0
                        ? 'No hay notas eliminadas'
                        : '${notesCtrl.trashCount} ${notesCtrl.trashCount == 1 ? 'nota recuperable' : 'notas recuperables'}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const TrashScreen(),
                      ),
                    );
                  },
                ),
                Divider(color: p.border),
                ListTile(
                  key: const Key('open_debug_tools_tile'),
                  leading: Icon(Icons.bug_report_outlined, color: p.accent),
                  title: const Text('Herramientas de depuración'),
                  subtitle: Text(
                    startupMetrics.latest != null
                        ? 'Último arranque: ${startupMetrics.latest!.formattedTotal}'
                        : 'Medición de arranque y diagnóstico',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const DebugToolsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const _SectionHeader(title: 'Almacenamiento y motor'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: <Widget>[
                  _InfoRow(
                    label: 'Motor nativo',
                    value: 'Rust core v${notesCtrl.engineVersion}',
                  ),
                  const SizedBox(height: 12),
                  Divider(color: p.border),
                  const SizedBox(height: 12),
                  _InfoRow(
                    label: 'Notas guardadas',
                    value: '${notesCtrl.allNotes.length}',
                  ),
                  const SizedBox(height: 12),
                  Divider(color: p.border),
                  const SizedBox(height: 12),
                  _InfoRow(
                    label: 'Palabras totales',
                    value: '${notesCtrl.totalWordCount}',
                  ),
                  if (notesCtrl.storagePath.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Divider(color: p.border),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Carpeta local',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.mutedInk,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            notesCtrl.storagePath,
                            style: AppTheme.monoCounter(context, color: p.ink),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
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
            fontSize: 14.5,
            fontWeight: FontWeight.w500,
            color: p.ink,
          ),
        ),
        Text(
          value,
          style: AppTheme.monoCounter(context, color: p.accent),
        ),
      ],
    );
  }
}
