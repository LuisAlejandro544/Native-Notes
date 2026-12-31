// Pantalla dedicada de edición en vivo de una nota.
// Guarda cambios automáticamente en Rust con debounce (350 ms) para evitar
// pérdidas de texto y calcula palabras, caracteres y líneas en tiempo real.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/note.dart';
import '../services/notes_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/note_info_sheet.dart';

enum _SaveStatus {
  saved,
  saving,
  error,
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.initialNote,
    this.autoFocusContent = false,
  });

  final Note initialNote;
  final bool autoFocusContent;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with WidgetsBindingObserver {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late final FocusNode _titleFocusNode;
  late final FocusNode _contentFocusNode;

  late Note _note;
  late TextStats _stats;
  Timer? _saveDebounce;
  bool _hasUnsavedChanges = false;
  bool _isSavingNow = false;
  bool _isDeleting = false;
  _SaveStatus _saveStatus = _SaveStatus.saved;
  String? _lastError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _note = widget.initialNote;
    _stats = TextStats(
      wordCount: _note.wordCount,
      charCount: _note.charCount,
      lineCount: _note.lineCount,
    );
    _titleController = TextEditingController(text: _note.title);
    _contentController = TextEditingController(text: _note.content);
    _titleFocusNode = FocusNode();
    _contentFocusNode = FocusNode();

    _titleController.addListener(_onTextChanged);
    _contentController.addListener(_onTextChanged);

    if (widget.autoFocusContent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_note.title.isEmpty) {
          _titleFocusNode.requestFocus();
        } else {
          _contentFocusNode.requestFocus();
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _flushSave();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDebounce?.cancel();
    _titleController.removeListener(_onTextChanged);
    _contentController.removeListener(_onTextChanged);
    _titleController.dispose();
    _contentController.dispose();
    _titleFocusNode.dispose();
    _contentFocusNode.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_isDeleting) return;

    final nextTitle = _titleController.text;
    final nextContent = _contentController.text;

    if (nextTitle == _note.title &&
        nextContent == _note.content &&
        !_hasUnsavedChanges) {
      return;
    }

    // Actualización inmediata en memoria para feedback instantáneo al teclear.
    final quickWords = nextContent.trim().isEmpty
        ? 0
        : nextContent.trim().split(RegExp(r'\s+')).length;
    final quickLines =
        nextContent.isEmpty ? 0 : nextContent.split('\n').length;

    setState(() {
      _hasUnsavedChanges = true;
      _saveStatus = _SaveStatus.saving;
      _stats = TextStats(
        wordCount: quickWords,
        charCount: nextContent.characters.length,
        lineCount: quickLines,
      );
    });

    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), _flushSave);
  }

  Future<void> _flushSave() async {
    if (_isDeleting || !_hasUnsavedChanges || _isSavingNow || !mounted) {
      return;
    }

    _saveDebounce?.cancel();
    _isSavingNow = true;
    final controller = context.read<NotesController>();

    final titleToSave = _titleController.text;
    final contentToSave = _contentController.text;

    try {
      final updated = await controller.saveLiveEdit(
        id: _note.id,
        title: titleToSave,
        content: contentToSave,
        pinned: _note.pinned,
      );
      if (!mounted) return;
      final stillMatches = _titleController.text == titleToSave &&
          _contentController.text == contentToSave;
      setState(() {
        _note = updated;
        _stats = TextStats(
          wordCount: updated.wordCount,
          charCount: updated.charCount,
          lineCount: updated.lineCount,
        );
        _hasUnsavedChanges = !stillMatches;
        _saveStatus = stillMatches ? _SaveStatus.saved : _SaveStatus.saving;
        _lastError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saveStatus = _SaveStatus.error;
        _lastError = error.toString();
      });
    } finally {
      _isSavingNow = false;
      if (_hasUnsavedChanges && !_isDeleting && mounted && _saveStatus != _SaveStatus.error) {
        await _flushSave();
      }
    }
  }

  Future<void> _togglePin() async {
    final controller = context.read<NotesController>();
    setState(() {
      _note = _note.copyWith(pinned: !_note.pinned);
      _hasUnsavedChanges = true;
      _saveStatus = _SaveStatus.saving;
    });

    try {
      final updated = await controller.saveLiveEdit(
        id: _note.id,
        title: _titleController.text,
        content: _contentController.text,
        pinned: _note.pinned,
      );
      if (!mounted) return;
      setState(() {
        _note = updated;
        _hasUnsavedChanges = false;
        _saveStatus = _SaveStatus.saved;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saveStatus = _SaveStatus.error;
        _lastError = error.toString();
      });
    }
  }

  Future<void> _handleBackAndSave() async {
    await _flushSave();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _openInfoSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => NoteInfoSheet(
        note: _note,
        stats: _stats,
        onDelete: _confirmDelete,
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Eliminar nota'),
        content: Text(
          '¿Seguro que quieres eliminar "${_note.displayTitle}"? Esta acción no se puede deshacer.',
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
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    _isDeleting = true;
    _saveDebounce?.cancel();
    await context.read<NotesController>().deleteNote(_note.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final editorFontSize = context.watch<SettingsController>().settings.editorFontSize;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackAndSave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Volver a notas',
            onPressed: _handleBackAndSave,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: _SaveBadge(status: _saveStatus),
          actions: <Widget>[
            IconButton(
              tooltip: _note.pinned ? 'Desfijar nota' : 'Fijar nota',
              onPressed: _togglePin,
              icon: Icon(
                _note.pinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                color: _note.pinned ? p.accent : p.ink,
              ),
            ),
            IconButton(
              tooltip: 'Detalles de la nota',
              onPressed: _openInfoSheet,
              icon: const Icon(Icons.info_outline_rounded),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Column(
          children: <Widget>[
            if (_saveStatus == _SaveStatus.error && _lastError != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                color: p.danger.withValues(alpha: 0.12),
                child: Text(
                  'No se pudo guardar: $_lastError',
                  style: TextStyle(color: p.danger, fontSize: 13),
                ),
              ),
            Divider(color: p.border),
            Expanded(
              child: SafeArea(
                top: false,
                bottom: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      TextField(
                        key: const Key('editor_title_field'),
                        controller: _titleController,
                        focusNode: _titleFocusNode,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: null,
                        style: AppTheme.editorTitle(context),
                        decoration: InputDecoration(
                          hintText: 'Título de la nota',
                          hintStyle: AppTheme.editorTitle(context).copyWith(
                            color: p.mutedInk.withValues(alpha: 0.55),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onSubmitted: (_) => _contentFocusNode.requestFocus(),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 1,
                        color: p.border.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        key: const Key('editor_content_field'),
                        controller: _contentController,
                        focusNode: _contentFocusNode,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: null,
                        minLines: 14,
                        style: AppTheme.editorBody(context, editorFontSize),
                        decoration: InputDecoration(
                          hintText: 'Escribe aquí tus ideas…',
                          hintStyle:
                              AppTheme.editorBody(context, editorFontSize)
                                  .copyWith(
                            color: p.mutedInk.withValues(alpha: 0.55),
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(color: p.border),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                color: p.surfaceSoft.withValues(alpha: 0.55),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      '${_stats.wordCount} ${_stats.wordCount == 1 ? 'palabra' : 'palabras'}  ·  ${_stats.charCount} car.',
                      style: AppTheme.monoCounter(context),
                    ),
                    Text(
                      '${_stats.lineCount} ${_stats.lineCount == 1 ? 'línea' : 'líneas'}',
                      style: AppTheme.monoCounter(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveBadge extends StatelessWidget {
  const _SaveBadge({required this.status});

  final _SaveStatus status;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    late final IconData icon;
    late final String label;
    late final Color color;

    switch (status) {
      case _SaveStatus.saved:
        icon = Icons.check_circle_outline_rounded;
        label = 'Guardado';
        color = p.saved;
      case _SaveStatus.saving:
        icon = Icons.sync_rounded;
        label = 'Guardando…';
        color = p.accent;
      case _SaveStatus.error:
        icon = Icons.error_outline_rounded;
        label = 'Error al guardar';
        color = p.danger;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
