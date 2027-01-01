// Barra de acceso rápido del editor en vivo y selector de tipografía por párrafo.
// Se sitúa cómodamente encima del teclado para aplicar formato Markdown y
// cambiar la tipografía del párrafo actual sin salir de la nota.

import 'package:material_ui/material_ui.dart';

import '../models/note.dart';
import '../services/editor_history.dart';
import '../theme/app_theme.dart';

class FormattingToolbar extends StatelessWidget {
  const FormattingToolbar({
    super.key,
    required this.activeFontId,
    required this.onFormat,
    required this.onPickFont,
  });

  final String activeFontId;
  final ValueChanged<FormatAction> onFormat;
  final VoidCallback onPickFont;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final activeFont = ParagraphFontOption.byId(activeFontId);

    return Container(
      decoration: BoxDecoration(
        color: p.card,
        border: Border(
          top: BorderSide(color: p.border),
          bottom: BorderSide(color: p.border),
        ),
      ),
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        children: <Widget>[
          // Acceso rápido para cambiar la tipografía del párrafo actual.
          Material(
            color: activeFont.id == 'sans' ? p.surfaceSoft : p.accentSoft,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const Key('editor_font_picker_button'),
              onTap: onPickFont,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'Aa',
                      style: AppTheme.paragraphTextStyle(
                        activeFont.id,
                        baseFontSize: 14,
                        color: activeFont.id == 'sans' ? p.ink : p.accent,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      activeFont.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: activeFont.id == 'sans' ? p.ink : p.accent,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: activeFont.id == 'sans' ? p.mutedInk : p.accent,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          VerticalDivider(width: 8, indent: 6, endIndent: 6, color: p.border),
          const SizedBox(width: 4),
          _FormatChip(
            key: const Key('fmt_h1'),
            label: 'H1',
            tooltip: 'Título grande',
            onTap: () => onFormat(FormatAction.heading1),
          ),
          _FormatChip(
            key: const Key('fmt_h2'),
            label: 'H2',
            tooltip: 'Subtítulo',
            onTap: () => onFormat(FormatAction.heading2),
          ),
          _FormatChip(
            key: const Key('fmt_bold'),
            icon: Icons.format_bold_rounded,
            tooltip: 'Negrita',
            onTap: () => onFormat(FormatAction.bold),
          ),
          _FormatChip(
            key: const Key('fmt_italic'),
            icon: Icons.format_italic_rounded,
            tooltip: 'Cursiva',
            onTap: () => onFormat(FormatAction.italic),
          ),
          _FormatChip(
            key: const Key('fmt_strike'),
            icon: Icons.format_strikethrough_rounded,
            tooltip: 'Tachado',
            onTap: () => onFormat(FormatAction.strikethrough),
          ),
          _FormatChip(
            key: const Key('fmt_bullet'),
            icon: Icons.format_list_bulleted_rounded,
            tooltip: 'Lista',
            onTap: () => onFormat(FormatAction.bulletList),
          ),
          _FormatChip(
            key: const Key('fmt_task'),
            icon: Icons.check_box_outlined,
            tooltip: 'Casilla de tarea',
            onTap: () => onFormat(FormatAction.task),
          ),
          _FormatChip(
            key: const Key('fmt_quote'),
            icon: Icons.format_quote_rounded,
            tooltip: 'Cita',
            onTap: () => onFormat(FormatAction.blockquote),
          ),
          _FormatChip(
            key: const Key('fmt_code'),
            icon: Icons.code_rounded,
            tooltip: 'Código en línea',
            onTap: () => onFormat(FormatAction.inlineCode),
          ),
        ],
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({
    super.key,
    this.icon,
    this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData? icon;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minWidth: 38),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: icon != null
                  ? Icon(icon, size: 20, color: p.ink)
                  : Text(
                      label ?? '',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hoja modal para elegir la tipografía del párrafo donde está el cursor.
class ParagraphFontPickerSheet extends StatelessWidget {
  const ParagraphFontPickerSheet({
    super.key,
    required this.paragraphNumber,
    required this.selectedFontId,
    required this.onSelect,
  });

  final int paragraphNumber;
  final String selectedFontId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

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
            const SizedBox(height: 16),
            Text(
              'Tipografía del párrafo $paragraphNumber',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Solo cambia el párrafo actual; puedes mezclar estilos dentro de la misma nota.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: ParagraphFontOption.all.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final option = ParagraphFontOption.all[index];
                  final isSelected = option.id == selectedFontId;

                  return Material(
                    color: isSelected ? p.accentSoft : p.surfaceSoft,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: Key('font_option_${option.id}'),
                      onTap: () {
                        onSelect(option.id);
                        Navigator.of(context).pop();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? p.accent : p.border,
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Text(
                                        option.label,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                          color: isSelected ? p.accent : p.ink,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          option.description,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: p.mutedInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    option.sample,
                                    style: AppTheme.paragraphTextStyle(
                                      option.id,
                                      baseFontSize: 16,
                                      color: p.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Padding(
                                padding: const EdgeInsets.only(left: 10),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  color: p.accent,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
