// Pantalla dedicada de búsqueda instantánea.
// Delega la consulta al motor nativo en Rust y permite abrir resultados
// directamente en el editor en vivo.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/note.dart';
import '../services/notes_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_notes_state.dart';
import '../widgets/note_card.dart';
import 'editor_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _debounce;
  List<NoteSummary> _results = <NoteSummary>[];
  bool _isSearching = false;
  bool _hasTyped = false;

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_onQueryChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSearch('');
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.removeListener(_onQueryChanged);
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      _runSearch(_queryController.text);
    });
  }

  Future<void> _runSearch(String query) async {
    if (!mounted) return;
    setState(() {
      _isSearching = true;
      _hasTyped = query.trim().isNotEmpty;
    });

    try {
      final hits = await context.read<NotesController>().searchNotes(query);
      if (!mounted) return;
      setState(() {
        _results = hits;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSearching = false;
      });
    }
  }

  Future<void> _openNote(NoteSummary summary) async {
    final controller = context.read<NotesController>();
    final note = await controller.getNote(summary.id);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(initialNote: note),
      ),
    );
    if (mounted) {
      await _runSearch(_queryController.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          key: const Key('search_input_field'),
          controller: _queryController,
          autofocus: true,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.ink),
          decoration: InputDecoration(
            hintText: 'Buscar por título o texto…',
            hintStyle: TextStyle(color: p.mutedInk),
            border: InputBorder.none,
            suffixIcon: _queryController.text.isNotEmpty
                ? IconButton(
                    tooltip: 'Limpiar búsqueda',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => _queryController.clear(),
                  )
                : null,
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          Divider(color: p.border),
          if (_isSearching)
            LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Colors.transparent,
              color: p.accent,
            ),
          Expanded(
            child: _results.isEmpty
                ? EmptyNotesState(
                    icon: _hasTyped
                        ? Icons.search_off_rounded
                        : Icons.manage_search_rounded,
                    title: _hasTyped
                        ? 'Sin coincidencias'
                        : 'Aún no hay notas',
                    subtitle: _hasTyped
                        ? 'Prueba con otra palabra clave o revisa la ortografía.'
                        : 'Cuando crees notas podrás encontrarlas aquí al instante.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    itemCount: _results.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final note = _results[index];
                      return NoteCard(
                        note: note,
                        compact: false,
                        onTap: () => _openNote(note),
                        onTogglePin: () async {
                          await context.read<NotesController>().togglePin(note);
                          await _runSearch(_queryController.text);
                        },
                        onDelete: () async {
                          final controller = context.read<NotesController>();
                          final messenger = ScaffoldMessenger.of(context);
                          await controller.deleteNote(note.id);
                          await _runSearch(_queryController.text);
                          if (!mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('"${note.displayTitle}" movida a la papelera.'),
                              action: SnackBarAction(
                                label: 'Deshacer',
                                onPressed: () async {
                                  await controller.restoreNote(note.id);
                                  if (mounted) {
                                    await _runSearch(_queryController.text);
                                  }
                                },
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
