// Pruebas de interfaz de extremo a extremo:
// - Crear nota, usar formato rápido, cambiar tipografía de párrafo y Deshacer/Rehacer.
// - Navegar a búsqueda, papelera y ajustes.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:native_notes/main.dart';
import 'package:native_notes/services/notes_controller.dart';
import 'package:native_notes/services/settings_controller.dart';
import 'package:native_notes/services/startup_metrics.dart';

import 'in_memory_engine.dart';

void main() {
  testWidgets(
      'flujo principal: crear nota, formato rápido, tipografía por párrafo y undo/redo',
      (WidgetTester tester) async {
    final notesController = NotesController(engine: InMemoryTestEngine());
    final settingsController = SettingsController(enableDiskPersistence: false);
    await notesController.initialize();

    await tester.pumpWidget(
      NativeNotesApp(
        notesController: notesController,
        settingsController: settingsController,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Native Notes'), findsOneWidget);
    expect(find.text('Tu cuaderno está vacío'), findsOneWidget);

    await tester.tap(find.byKey(const Key('create_note_fab')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('editor_title_field')),
      'Nota con estilo',
    );
    await tester.enterText(
      find.byKey(const Key('editor_content_field')),
      'Escribiendo en vivo',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // Aplicar formato rápido H1 al párrafo actual.
    await tester.tap(find.byKey(const Key('fmt_h1')));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('editor_content_field'))).controller!.text,
      '# Escribiendo en vivo',
    );

    // Deshacer y rehacer.
    await tester.tap(find.byKey(const Key('editor_undo_button')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('editor_content_field'))).controller!.text,
      'Escribiendo en vivo',
    );

    await tester.tap(find.byKey(const Key('editor_redo_button')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('editor_content_field'))).controller!.text,
      '# Escribiendo en vivo',
    );

    // Cambiar tipografía del párrafo actual.
    await tester.tap(find.byKey(const Key('editor_font_picker_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('font_option_mono')));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(find.text('Mono'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver a notas'));
    await tester.pumpAndSettle();
    expect(find.text('Nota con estilo'), findsOneWidget);
  });

  testWidgets('navegación a búsqueda, papelera y ajustes',
      (WidgetTester tester) async {
    final notesController = NotesController(engine: InMemoryTestEngine());
    final settingsController = SettingsController(enableDiskPersistence: false);
    await notesController.initialize();
    final created = await notesController.createNote(
      title: 'Diario',
      content: 'Hoy avanzamos mucho',
    );

    await tester.pumpWidget(
      NativeNotesApp(
        notesController: notesController,
        settingsController: settingsController,
      ),
    );
    await tester.pumpAndSettle();

    // Búsqueda
    await tester.tap(find.byKey(const Key('open_search_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search_input_field')), findsOneWidget);
    expect(find.text('Diario'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Mover a papelera y restaurar desde TrashScreen
    await notesController.deleteNote(created.id);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open_trash_button')));
    await tester.pumpAndSettle();
    expect(find.text('Papelera (1)'), findsOneWidget);
    await tester.tap(find.byKey(Key('restore_note_${created.id}')));
    await tester.pumpAndSettle();
    expect(find.text('La papelera está vacía'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Ajustes
    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    expect(find.text('Ajustes'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Rust core v0.1.0-test'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Rust core v0.1.0-test'), findsOneWidget);
  });

  testWidgets('alterna modo renderizado (lectura) y permite marcar tareas',
      (WidgetTester tester) async {
    final notesController = NotesController(engine: InMemoryTestEngine());
    final settingsController = SettingsController(enableDiskPersistence: false);
    await notesController.initialize();
    final created = await notesController.createNote(
      title: 'Checklist',
      content: '# Encabezado\n~~tachado~~ normal\n- [ ] Tarea pendiente',
    );

    await tester.pumpWidget(
      NativeNotesApp(
        notesController: notesController,
        settingsController: settingsController,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Checklist'));
    await tester.pumpAndSettle();

    // Activar modo lectura / renderizado.
    await tester.tap(find.byKey(const Key('editor_toggle_render_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rendered_note_view')), findsOneWidget);
    expect(find.text('Lectura'), findsOneWidget);
    expect(find.text('Modo lectura'), findsOneWidget);
    expect(find.text('# Encabezado'), findsNothing);
    expect(find.text('~~tachado~~'), findsNothing);
    expect(find.byIcon(Icons.check_box_outline_blank_rounded), findsOneWidget);

    // Tocar la casilla para marcarla como completada.
    await tester.tap(find.byKey(const Key('rendered_task_2')));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);

    // Volver al modo edición y confirmar que el Markdown real se actualizó.
    await tester.tap(find.byKey(const Key('editor_toggle_render_button')));
    await tester.pumpAndSettle();
    final text = tester
        .widget<TextField>(find.byKey(const Key('editor_content_field')))
        .controller!
        .text;
    expect(text, contains('- [x] Tarea pendiente'));
    expect(created.id, isNotEmpty);
  });

  testWidgets('navega desde Ajustes a Herramientas de depuración y muestra tiempos',
      (WidgetTester tester) async {
    final notesController = NotesController(engine: InMemoryTestEngine());
    final settingsController = SettingsController(enableDiskPersistence: false);
    final metrics = StartupMetricsService(enableDiskPersistence: false)
      ..seedReportForTest(
        StartupReport(
          recordedAt: DateTime(2026, 12, 31, 20, 46, 0),
          settingsLoadMs: 10,
          rustInitMs: 32,
          firstFrameMs: 150,
          totalMs: 340,
          notesCount: 3,
          engineVersion: '0.1.0-test',
          androidProcessMs: 190,
          flutterEngineInitMs: 120,
          dataReadyMs: 395,
          androidSdkInt: 34,
          deviceLabel: 'DemoPhone',
          primaryAbi: 'arm64-v8a',
        ),
      );
    await notesController.initialize();

    await tester.pumpWidget(
      NativeNotesApp(
        notesController: notesController,
        settingsController: settingsController,
        startupMetrics: metrics,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('open_debug_tools_tile')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('open_debug_tools_tile')));
    await tester.pumpAndSettle();

    expect(find.text('Herramientas de depuración'), findsOneWidget);
    expect(find.text('340 ms'), findsAtLeastNWidgets(1));
    expect(find.text('190 ms'), findsOneWidget);
    expect(find.text('120 ms'), findsOneWidget);
    expect(find.text('395 ms'), findsOneWidget);
    expect(find.text('32 ms'), findsOneWidget);
    expect(find.byKey(const Key('copy_startup_report_button')), findsOneWidget);
  });
}
