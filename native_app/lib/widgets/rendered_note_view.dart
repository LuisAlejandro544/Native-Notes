// Vista nativa de lectura / renderizado completo para Native Notes.
// Usa los rangos `FormatSpan` (UTF-16) devueltos por el parser Markdown en Rust
// y oculta todos los marcadores de sintaxis (#, **, ~~, `, - [ ], etc.),
// conservando la tipografía individual de cada párrafo y permitiendo marcar
// casillas de tarea directamente con un toque.

import 'package:material_ui/material_ui.dart';

import '../models/note.dart';
import '../theme/app_theme.dart';

class RenderedNoteView extends StatelessWidget {
  const RenderedNoteView({
    super.key,
    required this.title,
    required this.content,
    required this.spans,
    required this.paragraphFonts,
    required this.baseFontSize,
    required this.onToggleTask,
    required this.onRequestEdit,
  });

  final String title;
  final String content;
  final List<FormatSpan> spans;
  final Map<int, String> paragraphFonts;
  final double baseFontSize;
  final ValueChanged<int> onToggleTask;
  final VoidCallback onRequestEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasTitle = title.trim().isNotEmpty;
    final hasContent = content.trim().isNotEmpty;

    return SingleChildScrollView(
      key: const Key('rendered_note_view'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SelectableText(
            hasTitle ? title : 'Nota sin título',
            style: AppTheme.editorTitle(context).copyWith(
              color: hasTitle ? p.ink : p.mutedInk,
              fontStyle: hasTitle ? FontStyle.normal : FontStyle.italic,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            height: 1,
            color: p.border.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 18),
          if (!hasContent)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                children: <Widget>[
                  Icon(
                    Icons.menu_book_outlined,
                    size: 36,
                    color: p.mutedInk.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Esta nota aún no tiene texto.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: onRequestEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Volver a editar'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.accent,
                      side: BorderSide(color: p.accent.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ..._buildBlocks(context, p),
        ],
      ),
    );
  }

  List<Widget> _buildBlocks(BuildContext context, PaperPalette p) {
    final widgets = <Widget>[];
    final rawLines = content.split('\n');
    var lineStartU16 = 0;
    var inCodeFence = false;
    final codeBuffer = <String>[];

    void flushCodeBlock() {
      if (codeBuffer.isEmpty) return;
      final codeText = codeBuffer.join('\n');
      codeBuffer.clear();
      widgets.add(
        Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.border),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText(
              codeText,
              style: TextStyle(
                fontFamily: AppTheme.fontMono,
                fontSize: (baseFontSize - 2.0).clamp(12.0, 20.0),
                height: 1.55,
                color: p.ink,
              ),
            ),
          ),
        ),
      );
    }

    for (var lineIndex = 0; lineIndex < rawLines.length; lineIndex++) {
      final raw = rawLines[lineIndex];
      final segU16 = raw.length;
      final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      final lineEndU16 = lineStartU16 + line.length;
      final trimmed = line.trim();

      if (line.trimLeft().startsWith('```')) {
        if (inCodeFence) {
          flushCodeBlock();
          inCodeFence = false;
        } else {
          inCodeFence = true;
        }
        lineStartU16 += segU16 + 1;
        continue;
      }

      if (inCodeFence) {
        codeBuffer.add(line);
        lineStartU16 += segU16 + 1;
        continue;
      }

      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 10));
        lineStartU16 += segU16 + 1;
        continue;
      }

      if (trimmed == '---' || trimmed == '***' || trimmed == '___') {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(color: p.border),
          ),
        );
        lineStartU16 += segU16 + 1;
        continue;
      }

      final fontId = paragraphFonts[lineIndex] ?? 'sans';
      final baseStyle = AppTheme.paragraphTextStyle(
        fontId,
        baseFontSize: baseFontSize,
        color: p.ink,
      );

      if (line.startsWith('### ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: SelectableText.rich(
              _buildCleanSpan(
                lineStartU16 + 4,
                lineEndU16,
                baseStyle.copyWith(
                  fontSize: baseFontSize + 2.5,
                  fontWeight: FontWeight.w600,
                  height: 1.38,
                ),
                p,
              ),
            ),
          ),
        );
      } else if (line.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 6),
            child: SelectableText.rich(
              _buildCleanSpan(
                lineStartU16 + 3,
                lineEndU16,
                baseStyle.copyWith(
                  fontSize: baseFontSize + 5.5,
                  fontWeight: FontWeight.w700,
                  height: 1.32,
                  letterSpacing: -0.2,
                ),
                p,
              ),
            ),
          ),
        );
      } else if (line.startsWith('# ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 8),
            child: SelectableText.rich(
              _buildCleanSpan(
                lineStartU16 + 2,
                lineEndU16,
                baseStyle.copyWith(
                  fontSize: baseFontSize + 9.0,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                  letterSpacing: -0.35,
                ),
                p,
              ),
            ),
          ),
        );
      } else if (line.startsWith('> ')) {
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: p.surfaceSoft.withValues(alpha: 0.65),
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(10),
              ),
              border: Border(
                left: BorderSide(color: p.accent, width: 3.5),
              ),
            ),
            child: SelectableText.rich(
              _buildCleanSpan(
                lineStartU16 + 2,
                lineEndU16,
                baseStyle.copyWith(
                  fontStyle: FontStyle.italic,
                  color: p.mutedInk,
                ),
                p,
              ),
            ),
          ),
        );
      } else if (line.startsWith('- [ ] ') ||
          line.startsWith('- [x] ') ||
          line.startsWith('- [X] ')) {
        final checked =
            line.startsWith('- [x] ') || line.startsWith('- [X] ');
        final taskIndex = lineIndex;
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: InkWell(
              key: Key('rendered_task_$taskIndex'),
              borderRadius: BorderRadius.circular(8),
              onTap: () => onToggleTask(taskIndex),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 10),
                      child: Icon(
                        checked
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 21,
                        color: checked ? p.saved : p.accent,
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        _buildCleanSpan(
                          lineStartU16 + 6,
                          lineEndU16,
                          checked
                              ? baseStyle.copyWith(
                                  decoration: TextDecoration.lineThrough,
                                  color: p.mutedInk,
                                )
                              : baseStyle,
                          p,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 10, top: 1),
                  child: Text(
                    '•',
                    style: baseStyle.copyWith(
                      color: p.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: SelectableText.rich(
                    _buildCleanSpan(lineStartU16 + 2, lineEndU16, baseStyle, p),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SelectableText.rich(
              _buildCleanSpan(lineStartU16, lineEndU16, baseStyle, p),
            ),
          ),
        );
      }

      lineStartU16 += segU16 + 1;
    }

    if (inCodeFence) {
      flushCodeBlock();
    }

    return widgets;
  }

  /// Construye un `TextSpan` limpio omitiendo cualquier carácter de `SpanKind.marker`
  /// devuelto por Rust para que la vista renderizada no muestre sintaxis cruda.
  TextSpan _buildCleanSpan(
    int startU16,
    int endU16,
    TextStyle baseStyle,
    PaperPalette p,
  ) {
    if (startU16 >= endU16) {
      return TextSpan(text: '', style: baseStyle);
    }

    final relevantSpans = spans
        .where((s) => s.end > startU16 && s.start < endU16)
        .toList(growable: false);

    if (relevantSpans.isEmpty) {
      return TextSpan(
        text: content.substring(startU16, endU16),
        style: baseStyle,
      );
    }

    final boundaries = <int>{startU16, endU16};
    for (final span in relevantSpans) {
      boundaries.add(span.start.clamp(startU16, endU16));
      boundaries.add(span.end.clamp(startU16, endU16));
    }
    final points = boundaries.toList()..sort();

    final children = <InlineSpan>[];
    for (var i = 0; i < points.length - 1; i++) {
      final segStart = points[i];
      final segEnd = points[i + 1];
      if (segStart >= segEnd) continue;

      final isMarker = relevantSpans.any(
        (s) =>
            s.kind == SpanKind.marker &&
            s.start <= segStart &&
            s.end >= segEnd,
      );
      if (isMarker) continue;

      var style = baseStyle;
      for (final span in relevantSpans) {
        if (span.start <= segStart && span.end >= segEnd) {
          style = _applyRenderedSpan(style, span.kind, p);
        }
      }

      children.add(
        TextSpan(
          text: content.substring(segStart, segEnd),
          style: style,
        ),
      );
    }

    return TextSpan(style: baseStyle, children: children);
  }

  TextStyle _applyRenderedSpan(
    TextStyle current,
    SpanKind kind,
    PaperPalette p,
  ) {
    switch (kind) {
      case SpanKind.bold:
        return current.copyWith(fontWeight: FontWeight.w700);
      case SpanKind.italic:
        return current.copyWith(fontStyle: FontStyle.italic);
      case SpanKind.strikethrough:
        return current.copyWith(
          decoration: TextDecoration.lineThrough,
          color: p.mutedInk,
        );
      case SpanKind.inlineCode:
        return TextStyle(
                fontFamily: AppTheme.fontMono,
          fontSize: (baseFontSize - 1.5).clamp(12.0, 22.0),
          color: p.accent,
          backgroundColor: p.accentSoft.withValues(alpha: 0.78),
        );
      case SpanKind.heading1:
      case SpanKind.heading2:
      case SpanKind.heading3:
      case SpanKind.codeBlock:
      case SpanKind.blockquote:
      case SpanKind.bulletList:
      case SpanKind.taskUnchecked:
      case SpanKind.taskChecked:
      case SpanKind.marker:
        return current;
    }
  }
}
