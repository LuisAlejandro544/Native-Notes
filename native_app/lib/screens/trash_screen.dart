// Pantalla dedicada de Papelera de reciclaje.
// Permite restaurar notas eliminadas, borrarlas definitivamente o vaciar la papelera.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/note.dart';
import '../services/notes_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_notes_state.dart';

class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  Future<void> _restore(BuildContext context, NoteSummary note) async {
    await context.read<NotesController>().restoreNote(note.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Restaurada "${note.displayTitle}".')),
    );
  }

  Future<void> _confirmPermanentDelete(
    BuildContext context,
    NoteSummary note,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Eliminar definitivamente'),
        content: Text(
          'Esta acción borrará "${note.displayTitle}" para siempre y no se podrá recuperar.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: dialogCtx.palette.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Borrar para siempre'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await context.read<NotesController>().permanentlyDeleteNote(note.id);
  }

  Future<void> _confirmEmptyTrash(BuildContext context, int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Vaciar papelera'),
        content: Text(
          'Se eliminarán definitivamente $count ${count == 1 ? 'nota' : 'notas'}.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: dialogCtx.palette.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Vaciar todo'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await context.read<NotesController>().emptyTrash();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final notesCtrl = context.watch<NotesController>();
    final items = notesCtrl.trashNotes;
    final dateFmt = DateFormat('dd/MM/yy · HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          items.isEmpty ? 'Papelera' : 'Papelera (${items.length})',
        ),
        actions: <Widget>[
          if (items.isNotEmpty)
            TextButton.icon(
              key: const Key('empty_trash_button'),
              onPressed: () => _confirmEmptyTrash(context, items.length),
              icon: Icon(
                Icons.delete_sweep_rounded,
                size: 20,
                color: p.danger,
              ),
              label: Text(
                'Vaciar',
                style: TextStyle(color: p.danger, fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: <Widget>[
          Divider(color: p.border),
          Expanded(
            child: items.isEmpty
                ? const EmptyNotesState(
                    icon: Icons.delete_outline_rounded,
                    title: 'La papelera está vacía',
                    subtitle:
                        'Las notas que elimines aparecerán aquí para poder restaurarlas si cambias de opinión.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final note = items[index];
                      final deletedLabel = note.deletedAt != null
                          ? 'Eliminada · ${dateFmt.format(note.deletedAt!)}'
                          : 'En papelera';

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                note.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                note.displayExcerpt,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                deletedLabel,
                                style: AppTheme.monoCounter(context),
                              ),
                              const SizedBox(height: 12),
                              Divider(color: p.border.withValues(alpha: 0.75)),
                              const SizedBox(height: 10),
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      key: Key('restore_note_${note.id}'),
                                      onPressed: () => _restore(context, note),
                                      icon: Icon(
                                        Icons.restore_rounded,
                                        size: 18,
                                        color: p.saved,
                                      ),
                                      label: Text(
                                        'Restaurar',
                                        style: TextStyle(color: p.saved),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(
                                          color: p.saved.withValues(alpha: 0.45),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _confirmPermanentDelete(context, note),
                                    icon: Icon(
                                      Icons.delete_forever_rounded,
                                      size: 18,
                                      color: p.danger,
                                    ),
                                    label: Text(
                                      'Borrar',
                                      style: TextStyle(color: p.danger),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                        color: p.danger.withValues(alpha: 0.45),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
