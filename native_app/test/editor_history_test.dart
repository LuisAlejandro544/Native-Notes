// Pruebas unitarias de Deshacer/Rehacer, formato rápido Markdown
// y remapeo de tipografías por párrafo.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_notes/services/editor_history.dart';

void main() {
  group('EditorHistory', () {
    test('deshace y rehace cambios de texto y tipografía', () {
      final history = EditorHistory(
        initial: EditorSnapshot(
          title: '',
          content: 'Hola',
          paragraphFonts: const <int, String>{},
        ),
      );

      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);

      history.push(
        EditorSnapshot(
          title: '',
          content: 'Hola mundo',
          paragraphFonts: const <int, String>{0: 'serif'},
        ),
        forceCheckpoint: true,
      );

      expect(history.canUndo, isTrue);
      final undone = history.undo()!;
      expect(undone.content, 'Hola');
      expect(undone.paragraphFonts, isEmpty);

      expect(history.canRedo, isTrue);
      final redone = history.redo()!;
      expect(redone.content, 'Hola mundo');
      expect(redone.paragraphFonts[0], 'serif');
    });

    test('agrupa tecleo consecutivo rápido en un solo paso de deshacer', () {
      final base = DateTime(2026, 1, 1, 12, 0, 0);
      final history = EditorHistory(
        initial: EditorSnapshot(
          title: '',
          content: '',
          paragraphFonts: const <int, String>{},
        ),
      );

      history.push(
        EditorSnapshot(
          title: '',
          content: 'H',
          paragraphFonts: const <int, String>{},
        ),
        now: base,
      );
      history.push(
        EditorSnapshot(
          title: '',
          content: 'Ho',
          paragraphFonts: const <int, String>{},
        ),
        now: base.add(const Duration(milliseconds: 100)),
      );
      history.push(
        EditorSnapshot(
          title: '',
          content: 'Hol',
          paragraphFonts: const <int, String>{},
        ),
        now: base.add(const Duration(milliseconds: 200)),
      );

      final undone = history.undo()!;
      expect(undone.content, '');
    });
  });

  group('remapParagraphFonts', () {
    test('desplaza índices al insertar un salto de línea antes', () {
      final remapped = remapParagraphFonts(
        'Uno\nDos',
        'Uno\nNuevo\nDos',
        const <int, String>{0: 'serif', 1: 'mono'},
      );
      expect(remapped[0], 'serif');
      expect(remapped[2], 'mono');
      expect(remapped.containsKey(1), isFalse);
    });

    test('ajusta índices al eliminar un salto de línea', () {
      final remapped = remapParagraphFonts(
        'Uno\nDos\nTres',
        'Uno Dos\nTres',
        const <int, String>{0: 'serif', 2: 'hand'},
      );
      expect(remapped[0], 'serif');
      expect(remapped[1], 'hand');
    });
  });

  group('applyMarkdownFormat', () {
    test('aplica y quita negrita sobre texto seleccionado', () {
      const value = TextEditingValue(
        text: 'Hola mundo',
        selection: TextSelection(baseOffset: 5, extentOffset: 10),
      );
      final bolded = applyMarkdownFormat(value, FormatAction.bold);
      expect(bolded.text, 'Hola **mundo**');

      final unbolded = applyMarkdownFormat(bolded, FormatAction.bold);
      expect(unbolded.text, 'Hola mundo');
    });

    test('alterna prefijo de título H1 y casilla de tarea', () {
      const line = TextEditingValue(
        text: 'Mi idea',
        selection: TextSelection.collapsed(offset: 7),
      );
      final h1 = applyMarkdownFormat(line, FormatAction.heading1);
      expect(h1.text, '# Mi idea');

      final task = applyMarkdownFormat(h1, FormatAction.task);
      expect(task.text, '- [ ] Mi idea');

      final plain = applyMarkdownFormat(task, FormatAction.task);
      expect(plain.text, 'Mi idea');
    });
  });

  group('toggleTaskAtLine', () {
    test('alterna casilla pendiente y completada en la línea indicada', () {
      const sample = '# Plan\n- [ ] Comprar papel\n- [x] Revisar notas';
      final checked = toggleTaskAtLine(sample, 1);
      expect(checked, '# Plan\n- [x] Comprar papel\n- [x] Revisar notas');

      final unchecked = toggleTaskAtLine(checked, 2);
      expect(unchecked, '# Plan\n- [x] Comprar papel\n- [ ] Revisar notas');

      // No modifica líneas que no son tareas.
      expect(toggleTaskAtLine(sample, 0), sample);
    });
  });
}
