// Tarjeta editorial de nota usada tanto en vista de lista como en cuadrícula.
// Muestra título, extracto, indicador de fijada, fecha y menú rápido de acciones.

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/note.dart';
import '../theme/app_theme.dart';

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.compact,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  final NoteSummary note;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  static String formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final sameDay =
        now.year == dt.year && now.month == dt.month && now.day == dt.day;
    if (sameDay) {
      return 'Hoy · ${DateFormat('HH:mm').format(dt)}';
    }
    return DateFormat('dd/MM/yy · HH:mm').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasTitle = note.title.trim().isNotEmpty;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (note.pinned) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 3, right: 6),
                      child: Icon(
                        Icons.push_pin_rounded,
                        size: 16,
                        color: p.accent,
                      ),
                    ),
                  ],
                  Expanded(
                    child: Text(
                      note.displayTitle,
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontSize: compact ? 18 : 20,
                            color: hasTitle ? p.ink : p.mutedInk,
                            fontStyle:
                                hasTitle ? FontStyle.normal : FontStyle.italic,
                          ),
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: PopupMenuButton<String>(
                      tooltip: 'Opciones de nota',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: p.mutedInk,
                      ),
                      color: p.card,
                      onSelected: (value) {
                        if (value == 'pin') {
                          onTogglePin();
                        } else if (value == 'delete') {
                          onDelete();
                        }
                      },
                      itemBuilder: (context) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'pin',
                          child: Row(
                            children: <Widget>[
                              Icon(
                                note.pinned
                                    ? Icons.push_pin_outlined
                                    : Icons.push_pin_rounded,
                                size: 18,
                                color: p.ink,
                              ),
                              const SizedBox(width: 10),
                              Text(note.pinned ? 'Desfijar' : 'Fijar arriba'),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: p.danger,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Eliminar',
                                style: TextStyle(color: p.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (compact)
                Expanded(
                  child: Text(
                    note.displayExcerpt,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: note.excerpt.trim().isEmpty
                              ? p.mutedInk.withValues(alpha: 0.7)
                              : p.mutedInk,
                          fontSize: 13.5,
                        ),
                  ),
                )
              else
                Text(
                  note.displayExcerpt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: note.excerpt.trim().isEmpty
                            ? p.mutedInk.withValues(alpha: 0.7)
                            : p.mutedInk,
                        fontSize: 14.5,
                      ),
                ),
              const SizedBox(height: 12),
              Divider(color: p.border.withValues(alpha: 0.75)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      formatTimestamp(note.updatedAt),
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.monoCounter(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${note.wordCount} ${note.wordCount == 1 ? 'pal.' : 'pals.'}',
                    style: AppTheme.monoCounter(
                      context,
                      color: note.pinned ? p.accent : p.mutedInk,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
