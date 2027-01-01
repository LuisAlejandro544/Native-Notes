// Controlador de texto enriquecido en vivo para el editor.
// Combina dos fuentes reales:
// 1. Tipografías elegidas por párrafo (`paragraphFonts`).
// 2. Rangos `FormatSpan` calculados por el parser Markdown en Rust.
// Nunca oculta caracteres, garantizando alineación exacta del cursor en Android.

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/note.dart';
import '../theme/app_theme.dart';

class LiveMarkdownController extends TextEditingController {
  LiveMarkdownController({super.text});

  List<FormatSpan> _spans = <FormatSpan>[];
  Map<int, String> _paragraphFonts = <int, String>{};
  double _baseFontSize = 17.0;

  Map<int, String> get paragraphFonts =>
      Map<int, String>.unmodifiable(_paragraphFonts);

  List<FormatSpan> get spans => List<FormatSpan>.unmodifiable(_spans);

  void updateStyling({
    List<FormatSpan>? spans,
    Map<int, String>? paragraphFonts,
    double? baseFontSize,
    bool notify = true,
  }) {
    var changed = false;
    if (spans != null) {
      _spans = spans;
      changed = true;
    }
    if (paragraphFonts != null && !mapEquals(_paragraphFonts, paragraphFonts)) {
      _paragraphFonts = Map<int, String>.from(paragraphFonts);
      changed = true;
    }
    if (baseFontSize != null && baseFontSize != _baseFontSize) {
      _baseFontSize = baseFontSize;
      changed = true;
    }
    if (changed && notify) {
      notifyListeners();
    }
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final p = context.palette;
    final fullText = value.text;
    if (fullText.isEmpty) {
      return TextSpan(text: '', style: style);
    }

    // Precalcula los rangos de párrafo para asignar su tipografía propia.
    final paragraphRanges = <_ParagraphRange>[];
    var pStart = 0;
    var pIndex = 0;
    for (var i = 0; i < fullText.length; i++) {
      if (fullText.codeUnitAt(i) == 0x0A) {
        paragraphRanges.add(_ParagraphRange(pStart, i + 1, pIndex));
        pStart = i + 1;
        pIndex += 1;
      }
    }
    paragraphRanges.add(_ParagraphRange(pStart, fullText.length, pIndex));

    // Puntos de corte únicos (párrafos + spans de Rust).
    final boundaries = <int>{0, fullText.length};
    for (final pr in paragraphRanges) {
      boundaries.add(pr.start);
      boundaries.add(pr.end);
    }
    for (final span in _spans) {
      if (span.start >= 0 && span.end <= fullText.length && span.start < span.end) {
        boundaries.add(span.start);
        boundaries.add(span.end);
      }
    }
    final sortedPoints = boundaries.toList()..sort();

    final children = <InlineSpan>[];
    for (var i = 0; i < sortedPoints.length - 1; i++) {
      final segStart = sortedPoints[i];
      final segEnd = sortedPoints[i + 1];
      if (segStart >= segEnd) continue;

      final pIdx = _findParagraphIndex(paragraphRanges, segStart);
      final fontId = _paragraphFonts[pIdx] ?? 'sans';
      var segStyle = AppTheme.paragraphTextStyle(
        fontId,
        baseFontSize: _baseFontSize,
        color: p.ink,
      );

      for (final span in _spans) {
        if (span.start <= segStart && span.end >= segEnd) {
          segStyle = _applySpanKind(segStyle, span.kind, p);
        }
      }

      children.add(
        TextSpan(
          text: fullText.substring(segStart, segEnd),
          style: segStyle,
        ),
      );
    }

    return TextSpan(style: style, children: children);
  }

  int _findParagraphIndex(List<_ParagraphRange> ranges, int offset) {
    for (final range in ranges) {
      if (offset >= range.start && offset < range.end) {
        return range.index;
      }
    }
    return 0;
  }

  TextStyle _applySpanKind(TextStyle current, SpanKind kind, PaperPalette p) {
    switch (kind) {
      case SpanKind.heading1:
        return current.copyWith(
          fontSize: _baseFontSize + 9.0,
          fontWeight: FontWeight.w700,
          height: 1.3,
          letterSpacing: -0.3,
        );
      case SpanKind.heading2:
        return current.copyWith(
          fontSize: _baseFontSize + 5.5,
          fontWeight: FontWeight.w700,
          height: 1.35,
          letterSpacing: -0.2,
        );
      case SpanKind.heading3:
        return current.copyWith(
          fontSize: _baseFontSize + 2.5,
          fontWeight: FontWeight.w600,
          height: 1.4,
        );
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
          fontSize: _baseFontSize - 1.5,
          color: p.accent,
          backgroundColor: p.accentSoft.withValues(alpha: 0.75),
        );
      case SpanKind.codeBlock:
        return TextStyle(
          fontFamily: AppTheme.fontMono,
          fontSize: _baseFontSize - 1.5,
          color: p.ink,
          backgroundColor: p.surfaceSoft,
        );
      case SpanKind.blockquote:
        return current.copyWith(
          fontStyle: FontStyle.italic,
          color: p.mutedInk,
        );
      case SpanKind.bulletList:
        return current.copyWith(
          color: p.accent,
          fontWeight: FontWeight.w700,
        );
      case SpanKind.taskUnchecked:
        return current;
      case SpanKind.taskChecked:
        return current.copyWith(
          decoration: TextDecoration.lineThrough,
          color: p.mutedInk,
        );
      case SpanKind.marker:
        return current.copyWith(
          color: p.mutedInk.withValues(alpha: 0.52),
          fontWeight: FontWeight.w400,
        );
    }
  }
}

class _ParagraphRange {
  const _ParagraphRange(this.start, this.end, this.index);

  final int start;
  final int end;
  final int index;
}
