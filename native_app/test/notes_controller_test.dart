// Pruebas unitarias del controlador de notas, papelera, tipografías y ajustes.

import 'package:flutter_test/flutter_test.dart';
import 'package:native_notes/models/note.dart';
import 'package:native_notes/services/notes_controller.dart';

import 'in_memory_engine.dart';

void main() {
  group('NotesController', () {
    late NotesController controller;

    setUp(() async {
      controller = NotesController(engine: InMemoryTestEngine());
      await controller.initialize();
    });

    test('inicia con biblioteca y papelera vacías', () {
      expect(controller.allNotes, isEmpty);
      expect(controller.trashNotes, isEmpty);
      expect(controller.engineVersion, '0.1.0-test');
      expect(controller.errorMessage, isNull);
    });

    test('crea, edita tipografías, envía a papelera, restaura y vacía', () async {
      final created = await controller.createNote(
        title: 'Ideas',
        content: 'Primera línea\nSegunda línea',
      );
      final updated = await controller.saveLiveEdit(
        id: created.id,
        title: 'Ideas principales',
        content: 'Primera línea\nSegunda línea',
        pinned: true,
        paragraphFonts: const <int, String>{0: 'serif', 1: 'mono'},
      );
      expect(updated.pinned, isTrue);
      expect(updated.paragraphFonts[1], 'mono');

      await controller.deleteNote(created.id);
      expect(controller.allNotes, isEmpty);
      expect(controller.trashCount, 1);

      final restored = await controller.restoreNote(created.id);
      expect(restored.paragraphFonts[0], 'serif');
      expect(controller.allNotes.length, 1);
      expect(controller.trashCount, 0);

      await controller.deleteNote(created.id);
      final removed = await controller.emptyTrash();
      expect(removed, 1);
      expect(controller.trashCount, 0);
    });

    test('busca por título o cuerpo sin distinguir mayúsculas', () async {
      await controller.createNote(
        title: 'Plan semanal',
        content: 'Avanzar con diseño editorial',
      );
      await controller.createNote(
        title: 'Lista de lectura',
        content: 'Novela histórica',
      );

      final hits = await controller.searchNotes('EDITORIAL');
      expect(hits.length, 1);
      expect(hits.first.title, 'Plan semanal');
    });

    test('AppSettings serializa y restaura valores correctamente', () {
      const original = AppSettings(
        themePreference: AppThemePreference.dark,
        libraryLayout: LibraryLayout.grid,
        editorFontSize: 20,
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.themePreference, AppThemePreference.dark);
      expect(restored.libraryLayout, LibraryLayout.grid);
      expect(restored.editorFontSize, 20);
    });
  });
}
