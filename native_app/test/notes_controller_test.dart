// Pruebas unitarias del controlador de notas y modelos de dominio.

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

    test('inicia con biblioteca vacía y versión del motor', () {
      expect(controller.allNotes, isEmpty);
      expect(controller.engineVersion, '0.1.0-test');
      expect(controller.errorMessage, isNull);
    });

    test('crea, edita en vivo, fija y elimina una nota', () async {
      final created = await controller.createNote(
        title: 'Ideas',
        content: 'Primera línea',
      );
      expect(controller.allNotes.length, 1);
      expect(controller.totalWordCount, 2);

      final updated = await controller.saveLiveEdit(
        id: created.id,
        title: 'Ideas principales',
        content: 'Primera línea con más palabras',
        pinned: true,
      );
      expect(updated.pinned, isTrue);
      expect(controller.pinnedCount, 1);
      expect(controller.totalWordCount, 5);

      controller.setFilter(NotesFilter.pinned);
      expect(controller.visibleNotes.length, 1);

      await controller.deleteNote(created.id);
      expect(controller.allNotes, isEmpty);
      expect(controller.visibleNotes, isEmpty);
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
