// Hoja modal (popup) con metadatos detallados de una nota abierta en el editor:
// conteos de palabras/caracteres/líneas, fechas reales y botón de eliminación.

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/note.dart';
import '../theme/app_theme.dart';

class NoteInfoSheet extends StatelessWidget {
  const NoteInfoSheet({
    super.key,
    required this.note,
    required this.stats,
    required this.onDelete,
  });

  final Note note;
  final TextStats stats;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dateFmt = DateFormat('dd/MM/yyyy · HH:mm');

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Detalles de la nota',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              note.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: _StatTile(
                    label: 'Palabras',
                    value: '${stats.wordCount}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    label: 'Caracteres',
                    value: '${stats.charCount}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    label: 'Líneas',
                    value: '${stats.lineCount}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _MetaRow(label: 'Creada', value: dateFmt.format(note.createdAt)),
            const SizedBox(height: 8),
            _MetaRow(
              label: 'Última edición',
              value: dateFmt.format(note.updatedAt),
            ),
            const SizedBox(height: 8),
            _MetaRow(label: 'Archivo', value: '${note.id}.json'),
            const SizedBox(height: 20),
            Divider(color: p.border),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  onDelete();
                },
                icon: Icon(Icons.delete_outline_rounded, color: p.danger),
                label: Text(
                  'Mover a la papelera',
                  style: TextStyle(color: p.danger),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: p.danger.withValues(alpha: 0.45)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: p.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: <Widget>[
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: 22,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: AppTheme.monoCounter(context),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: p.mutedInk,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.monoCounter(context, color: p.ink),
          ),
        ),
      ],
    );
  }
}
