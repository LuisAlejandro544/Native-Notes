// Pantalla principal de biblioteca de notas.
// Permite visualizar notas activas en lista o cuadrícula, filtrar por estado,
// buscar, ir a la papelera, abrir ajustes y crear notas nuevas.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/note.dart';
import '../services/notes_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_notes_state.dart';
import '../widgets/note_card.dart';
import 'editor_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'trash_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _createAndOpenNote(BuildContext context) async {
    final controller = context.read<NotesController>();
    try {
      final created = await controller.createNote();
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EditorScreen(
            initialNote: created,
            autoFocusContent: true,
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo crear la nota: $error')),
      );
    }
  }

  Future<void> _openNote(BuildContext context, NoteSummary summary) async {
    final controller = context.read<NotesController>();
    try {
      final fullNote = await controller.getNote(summary.id);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EditorScreen(initialNote: fullNote),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir la nota: $error')),
      );
    }
  }

  Future<void> _moveToTrash(BuildContext context, NoteSummary summary) async {
    final controller = context.read<NotesController>();
    await controller.deleteNote(summary.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${summary.displayTitle}" movida a la papelera.'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () {
            controller.restoreNote(summary.id);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final notesCtrl = context.watch<NotesController>();
    final settingsCtrl = context.watch<SettingsController>();
    final layout = settingsCtrl.settings.libraryLayout;
    final notes = notesCtrl.visibleNotes;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Native Notes',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(
                '${notesCtrl.allNotes.length} ${notesCtrl.allNotes.length == 1 ? 'nota' : 'notas'}  ·  ${notesCtrl.totalWordCount} palabras',
                style: AppTheme.monoCounter(context),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('open_search_button'),
            tooltip: 'Buscar notas',
            icon: const Icon(Icons.search_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
              );
            },
          ),
          IconButton(
            key: const Key('open_trash_button'),
            tooltip: 'Papelera',
            icon: Badge(
              isLabelVisible: notesCtrl.trashCount > 0,
              label: Text('${notesCtrl.trashCount}'),
              backgroundColor: p.accent,
              child: const Icon(Icons.delete_outline_rounded),
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const TrashScreen()),
              );
            },
          ),
          IconButton(
            key: const Key('toggle_layout_button'),
            tooltip: layout == LibraryLayout.list
                ? 'Cambiar a cuadrícula'
                : 'Cambiar a lista',
            icon: Icon(
              layout == LibraryLayout.list
                  ? Icons.grid_view_rounded
                  : Icons.view_agenda_outlined,
            ),
            onPressed: () {
              settingsCtrl.setLibraryLayout(
                layout == LibraryLayout.list
                    ? LibraryLayout.grid
                    : LibraryLayout.list,
              );
            },
          ),
          IconButton(
            key: const Key('open_settings_button'),
            tooltip: 'Ajustes',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          const SizedBox(height: 6),
          _FilterStrip(
            active: notesCtrl.activeFilter,
            allCount: notesCtrl.allNotes.length,
            pinnedCount: notesCtrl.pinnedCount,
            onSelect: notesCtrl.setFilter,
          ),
          const SizedBox(height: 12),
          Divider(color: p.border),
          Expanded(
            child: _buildBody(context, notesCtrl, notes, layout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('create_note_fab'),
        onPressed: () => _createAndOpenNote(context),
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('Nueva nota'),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    NotesController notesCtrl,
    List<NoteSummary> notes,
    LibraryLayout layout,
  ) {
    final p = context.palette;

    if (notesCtrl.isLoading) {
      return Center(
        child: CircularProgressIndicator(color: p.accent),
      );
    }

    if (notesCtrl.errorMessage != null && notesCtrl.allNotes.isEmpty) {
      return EmptyNotesState(
        icon: Icons.warning_amber_rounded,
        title: 'Error cargando notas',
        subtitle: notesCtrl.errorMessage!,
        actionLabel: 'Reintentar',
        onAction: notesCtrl.initialize,
      );
    }

    if (notes.isEmpty) {
      if (notesCtrl.activeFilter == NotesFilter.pinned) {
        return const EmptyNotesState(
          icon: Icons.push_pin_outlined,
          title: 'Sin notas fijadas',
          subtitle: 'Usa el menú de cualquier nota para fijarla arriba.',
        );
      }
      return EmptyNotesState(
        icon: Icons.article_outlined,
        title: 'Tu cuaderno está vacío',
        subtitle:
            'Crea tu primera nota con formato en vivo y tipografías por párrafo.',
        actionLabel: 'Crear primera nota',
        onAction: () => _createAndOpenNote(context),
      );
    }

    return RefreshIndicator(
      color: p.accent,
      backgroundColor: p.card,
      onRefresh: notesCtrl.refreshNotes,
      child: layout == LibraryLayout.grid
          ? GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.84,
              ),
              itemCount: notes.length,
              itemBuilder: (context, index) {
                final note = notes[index];
                return NoteCard(
                  note: note,
                  compact: true,
                  onTap: () => _openNote(context, note),
                  onTogglePin: () => notesCtrl.togglePin(note),
                  onDelete: () => _moveToTrash(context, note),
                );
              },
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: notes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final note = notes[index];
                return NoteCard(
                  note: note,
                  compact: false,
                  onTap: () => _openNote(context, note),
                  onTogglePin: () => notesCtrl.togglePin(note),
                  onDelete: () => _moveToTrash(context, note),
                );
              },
            ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.active,
    required this.allCount,
    required this.pinnedCount,
    required this.onSelect,
  });

  final NotesFilter active;
  final int allCount;
  final int pinnedCount;
  final ValueChanged<NotesFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: <Widget>[
          _FilterButton(
            label: 'Todas ($allCount)',
            selected: active == NotesFilter.all,
            onTap: () => onSelect(NotesFilter.all),
          ),
          const SizedBox(width: 8),
          _FilterButton(
            label: 'Fijadas ($pinnedCount)',
            selected: active == NotesFilter.pinned,
            onTap: () => onSelect(NotesFilter.pinned),
          ),
          const SizedBox(width: 8),
          _FilterButton(
            label: 'Recientes',
            selected: active == NotesFilter.recent,
            onTap: () => onSelect(NotesFilter.recent),
          ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: selected ? p.ink : p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? p.ink : p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: selected ? p.card : p.mutedInk,
            ),
          ),
        ),
      ),
    );
  }
}
