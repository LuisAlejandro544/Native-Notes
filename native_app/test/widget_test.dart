// Pruebas de interfaz de extremo a extremo para los flujos principales:
// ver notas, crear una nota, escribir en vivo, buscar y abrir ajustes.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:native_notes/main.dart';
import 'package:native_notes/services/notes_controller.dart';
import 'package:native_notes/services/settings_controller.dart';

import 'in_memory_engine.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('flujo principal: crear nota, editar en vivo y volver a la lista',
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
      'Nota de prueba',
    );
    await tester.enterText(
      find.byKey(const Key('editor_content_field')),
      'Escribiendo letras en vivo',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Guardado'), findsOneWidget);
    expect(find.textContaining('4 palabras'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver a notas'));
    await tester.pumpAndSettle();

    expect(find.text('Nota de prueba'), findsOneWidget);
    expect(find.text('Escribiendo letras en vivo'), findsOneWidget);
  });

  testWidgets('navegación a búsqueda y ajustes', (WidgetTester tester) async {
    final notesController = NotesController(engine: InMemoryTestEngine());
    final settingsController = SettingsController(enableDiskPersistence: false);
    await notesController.initialize();
    await notesController.createNote(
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

    await tester.tap(find.byKey(const Key('open_search_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search_input_field')), findsOneWidget);
    expect(find.text('Diario'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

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
}
