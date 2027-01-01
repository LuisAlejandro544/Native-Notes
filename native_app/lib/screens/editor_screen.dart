// Pantalla dedicada de edición en vivo con:
// - Formato Markdown en vivo impulsado por el parser en Rust.
// - Barra de acceso rápido y selector de tipografía independiente por párrafo.
// - Pila real de Deshacer / Rehacer (texto, formato y cambios de tipografía).
// - Guardado automático con debounce (350 ms) y envío seguro a la papelera.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/note.dart';
import '../services/editor_history.dart';
import '../services/live_markdown_controller.dart';
import '../services/notes_controller.dart';
import '../services/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/formatting_toolbar.dart';
import '../widgets/note_info_sheet.dart';
import '../widgets/rendered_note_view.dart';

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

class _EditorScreenState extends State<EditorScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _titleController;
  late final LiveMarkdownController _contentController;
  late final FocusNode _titleFocusNode;
  late final FocusNode _contentFocusNode;
  late final EditorHistory _history;

  late Note _note;
  late TextStats _stats;
  late Map<int, String> _paragraphFonts;
  late String _previousContent;

  Timer? _saveDebounce;
  bool _hasUnsavedChanges = false;
  bool _isSavingNow = false;
  bool _isDeleting = false;
  bool _isApplyingHistory = false;
  bool _forceNextCheckpoint = false;
  bool _isRenderedMode = false;
  int _parseTicket = 0;
  int _activeParagraphIndex = 0;
  _SaveStatus _saveStatus = _SaveStatus.saved;
  String? _lastError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _note = widget.initialNote;
    _paragraphFonts = Map<int, String>.from(_note.paragraphFonts);
    _previousContent = _note.content;
    _stats = TextStats(
      wordCount: _note.wordCount,
      charCount: _note.charCount,
      lineCount: _note.lineCount,
    );

    _titleController = TextEditingController(text: _note.title);
    _contentController = LiveMarkdownController(text: _note.content);
    _contentController.updateStyling(paragraphFonts: _paragraphFonts);
    _titleFocusNode = FocusNode();
    _contentFocusNode = FocusNode();

    _history = EditorHistory(
      initial: EditorSnapshot(
        title: _note.title,
        content: _note.content,
        paragraphFonts: _paragraphFonts,
        contentSelectionOffset: _note.content.length,
      ),
    );

    _titleController.addListener(_onDocumentChanged);
    _contentController.addListener(_onContentOrSelectionChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _requestLiveParse(_contentController.text);
      if (widget.autoFocusContent) {
        if (_note.title.isEmpty) {
          _titleFocusNode.requestFocus();
        } else {
          _contentFocusNode.requestFocus();
        }
      }
    });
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
    _titleController.removeListener(_onDocumentChanged);
    _contentController.removeListener(_onContentOrSelectionChanged);
    _titleController.dispose();
    _contentController.dispose();
    _titleFocusNode.dispose();
    _contentFocusNode.dispose();
    super.dispose();
  }

  void _onContentOrSelectionChanged() {
    if (_isDeleting) return;
    final text = _contentController.text;
    final selOffset = _contentController.selection.isValid
        ? _contentController.selection.baseOffset
        : text.length;
    final nextParagraph = paragraphIndexAtOffset(text, selOffset);

    if (nextParagraph != _activeParagraphIndex) {
      setState(() {
        _activeParagraphIndex = nextParagraph;
      });
    }

    if (text != _previousContent) {
      final oldContent = _previousContent;
      _previousContent = text;
      if (!_isApplyingHistory) {
        _paragraphFonts = remapParagraphFonts(
          oldContent,
          text,
          _paragraphFonts,
        );
        _contentController.updateStyling(
          paragraphFonts: _paragraphFonts,
          notify: false,
        );
      }
      _requestLiveParse(text);
      _onDocumentChanged();
    }
  }

  void _onDocumentChanged({bool forceCheckpoint = false}) {
    if (_isDeleting || _isApplyingHistory) return;

    final nextTitle = _titleController.text;
    final nextContent = _contentController.text;
    final selOffset = _contentController.selection.isValid
        ? _contentController.selection.baseOffset
        : nextContent.length;

    final shouldForce = forceCheckpoint || _forceNextCheckpoint;
    _forceNextCheckpoint = false;
    _history.push(
      EditorSnapshot(
        title: nextTitle,
        content: nextContent,
        paragraphFonts: _paragraphFonts,
        contentSelectionOffset: selOffset,
      ),
      forceCheckpoint: shouldForce,
    );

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

  Future<void> _requestLiveParse(String text) async {
    final ticket = ++_parseTicket;
    try {
      final spans = await context.read<NotesController>().parseMarkdown(text);
      if (!mounted || ticket != _parseTicket) return;
      _contentController.updateStyling(
        spans: spans,
        paragraphFonts: _paragraphFonts,
      );
      if (_isRenderedMode) {
        setState(() {});
      }
    } catch (_) {
      // Si el motor no está disponible momentáneamente, conserva el texto plano.
    }
  }

  void _applySnapshot(EditorSnapshot snapshot) {
    _isApplyingHistory = true;
    try {
      _titleController.value = TextEditingValue(
        text: snapshot.title,
        selection: TextSelection.collapsed(offset: snapshot.title.length),
      );
      _paragraphFonts = Map<int, String>.from(snapshot.paragraphFonts);
      _previousContent = snapshot.content;
      final clampedOffset = snapshot.contentSelectionOffset
          .clamp(0, snapshot.content.length);
      _contentController.value = TextEditingValue(
        text: snapshot.content,
        selection: TextSelection.collapsed(offset: clampedOffset),
      );
      _contentController.updateStyling(paragraphFonts: _paragraphFonts);
      _activeParagraphIndex =
          paragraphIndexAtOffset(snapshot.content, clampedOffset);
      _requestLiveParse(snapshot.content);

      final quickWords = snapshot.content.trim().isEmpty
          ? 0
          : snapshot.content.trim().split(RegExp(r'\s+')).length;
      final quickLines =
          snapshot.content.isEmpty ? 0 : snapshot.content.split('\n').length;
      setState(() {
        _hasUnsavedChanges = true;
        _saveStatus = _SaveStatus.saving;
        _stats = TextStats(
          wordCount: quickWords,
          charCount: snapshot.content.characters.length,
          lineCount: quickLines,
        );
      });

      _saveDebounce?.cancel();
      _saveDebounce = Timer(const Duration(milliseconds: 350), _flushSave);
    } finally {
      _isApplyingHistory = false;
    }
  }

  void _handleUndo() {
    final snapshot = _history.undo();
    if (snapshot != null) {
      _applySnapshot(snapshot);
    }
  }

  void _handleRedo() {
    final snapshot = _history.redo();
    if (snapshot != null) {
      _applySnapshot(snapshot);
    }
  }

  void _handleFormat(FormatAction action) {
    if (!_contentFocusNode.hasFocus) {
      _contentFocusNode.requestFocus();
    }
    final nextValue = applyMarkdownFormat(_contentController.value, action);
    _forceNextCheckpoint = true;
    _contentController.value = nextValue;
    setState(() {});
  }

  void _openFontPicker() {
    final activeFontId = _paragraphFonts[_activeParagraphIndex] ?? 'sans';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ParagraphFontPickerSheet(
        paragraphNumber: _activeParagraphIndex + 1,
        selectedFontId: activeFontId,
        onSelect: (fontId) {
          setState(() {
            if (fontId == 'sans') {
              _paragraphFonts.remove(_activeParagraphIndex);
            } else {
              _paragraphFonts[_activeParagraphIndex] = fontId;
            }
          });
          _contentController.updateStyling(paragraphFonts: _paragraphFonts);
          _onDocumentChanged(forceCheckpoint: true);
        },
      ),
    );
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
    final fontsToSave = Map<int, String>.from(_paragraphFonts);

    try {
      final updated = await controller.saveLiveEdit(
        id: _note.id,
        title: titleToSave,
        content: contentToSave,
        pinned: _note.pinned,
        paragraphFonts: fontsToSave,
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
      if (_hasUnsavedChanges &&
          !_isDeleting &&
          mounted &&
          _saveStatus != _SaveStatus.error) {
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
        paragraphFonts: _paragraphFonts,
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

  Future<void> _toggleRenderMode() async {
    final nextMode = !_isRenderedMode;
    if (nextMode) {
      FocusScope.of(context).unfocus();
      await _flushSave();
      await _requestLiveParse(_contentController.text);
    }
    if (!mounted) return;
    setState(() {
      _isRenderedMode = nextMode;
    });
    if (!nextMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _contentFocusNode.requestFocus();
      });
    }
  }

  void _toggleTaskInRenderedMode(int lineIndex) {
    final updated = toggleTaskAtLine(_contentController.text, lineIndex);
    if (updated == _contentController.text) return;
    _forceNextCheckpoint = true;
    _contentController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: _contentController.selection.isValid
            ? _contentController.selection.baseOffset.clamp(0, updated.length)
            : updated.length,
      ),
    );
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
        onDelete: _confirmMoveToTrash,
      ),
    );
  }

  Future<void> _confirmMoveToTrash() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Mover a la papelera'),
        content: Text(
          '¿Quieres mover "${_note.displayTitle}" a la papelera? Podrás restaurarla cuando quieras.',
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
            child: const Text('Mover a papelera'),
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
    final editorFontSize =
        context.watch<SettingsController>().settings.editorFontSize;
    _contentController.updateStyling(baseFontSize: editorFontSize, notify: false);
    final activeFontId = _paragraphFonts[_activeParagraphIndex] ?? 'sans';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackAndSave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          leading: IconButton(
            tooltip: 'Volver a notas',
            onPressed: _handleBackAndSave,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: _isRenderedMode
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.menu_book_rounded,
                      size: 16,
                      color: p.accent,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Lectura',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ],
                )
              : _SaveBadge(status: _saveStatus),
          actions: <Widget>[
            if (!_isRenderedMode) ...<Widget>[
              IconButton(
                key: const Key('editor_undo_button'),
                tooltip: 'Deshacer',
                visualDensity: VisualDensity.compact,
                onPressed: _history.canUndo ? _handleUndo : null,
                icon: const Icon(Icons.undo_rounded, size: 22),
              ),
              IconButton(
                key: const Key('editor_redo_button'),
                tooltip: 'Rehacer',
                visualDensity: VisualDensity.compact,
                onPressed: _history.canRedo ? _handleRedo : null,
                icon: const Icon(Icons.redo_rounded, size: 22),
              ),
            ],
            IconButton(
              key: const Key('editor_toggle_render_button'),
              tooltip: _isRenderedMode ? 'Modo edición' : 'Modo lectura',
              visualDensity: VisualDensity.compact,
              onPressed: _toggleRenderMode,
              icon: Icon(
                _isRenderedMode
                    ? Icons.edit_outlined
                    : Icons.menu_book_rounded,
                size: 21,
                color: _isRenderedMode ? p.accent : p.ink,
              ),
            ),
            IconButton(
              tooltip: _note.pinned ? 'Desfijar nota' : 'Fijar nota',
              visualDensity: VisualDensity.compact,
              onPressed: _togglePin,
              icon: Icon(
                _note.pinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                size: 21,
                color: _note.pinned ? p.accent : p.ink,
              ),
            ),
            IconButton(
              tooltip: 'Detalles de la nota',
              visualDensity: VisualDensity.compact,
              onPressed: _openInfoSheet,
              icon: const Icon(Icons.info_outline_rounded, size: 21),
            ),
            const SizedBox(width: 2),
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
              child: _isRenderedMode
                  ? RenderedNoteView(
                      title: _titleController.text,
                      content: _contentController.text,
                      spans: _contentController.spans,
                      paragraphFonts: _paragraphFonts,
                      baseFontSize: editorFontSize,
                      onToggleTask: _toggleTaskInRenderedMode,
                      onRequestEdit: _toggleRenderMode,
                    )
                  : SingleChildScrollView(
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
                              hintStyle:
                                  AppTheme.editorTitle(context).copyWith(
                                color: p.mutedInk.withValues(alpha: 0.55),
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onSubmitted: (_) =>
                                _contentFocusNode.requestFocus(),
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
            if (!_isRenderedMode)
              FormattingToolbar(
                activeFontId: activeFontId,
                onFormat: _handleFormat,
                onPickFont: _openFontPicker,
              ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                color: p.surfaceSoft.withValues(alpha: 0.6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      '${_stats.wordCount} ${_stats.wordCount == 1 ? 'palabra' : 'palabras'}  ·  ${_stats.charCount} car.',
                      style: AppTheme.monoCounter(context),
                    ),
                    Text(
                      _isRenderedMode ? 'Modo lectura' : 'Párrafo ${_activeParagraphIndex + 1} · ${_stats.lineCount} ${_stats.lineCount == 1 ? 'línea' : 'líneas'}',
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
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
