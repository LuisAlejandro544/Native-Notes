// Sistema visual editorial papel y tinta para Native Notes.
// Define paletas cálidas clara y oscura, tipografías por párrafo con Google Fonts
// y estilos reutilizables para tarjetas, barras y editor en vivo.

import 'package:material_ui/material_ui.dart';

/// Tokens cromáticos adicionales accesibles desde `Theme.of(context).extension`.
@immutable
class PaperPalette extends ThemeExtension<PaperPalette> {
  const PaperPalette({
    required this.canvas,
    required this.card,
    required this.surfaceSoft,
    required this.border,
    required this.ink,
    required this.mutedInk,
    required this.accent,
    required this.accentSoft,
    required this.saved,
    required this.danger,
  });

  final Color canvas;
  final Color card;
  final Color surfaceSoft;
  final Color border;
  final Color ink;
  final Color mutedInk;
  final Color accent;
  final Color accentSoft;
  final Color saved;
  final Color danger;

  static const PaperPalette light = PaperPalette(
    canvas: Color(0xFFF5F1E8),
    card: Color(0xFFFFFDF9),
    surfaceSoft: Color(0xFFECE6D9),
    border: Color(0xFFDBD3C2),
    ink: Color(0xFF1F1C18),
    mutedInk: Color(0xFF6B6257),
    accent: Color(0xFFB5482A),
    accentSoft: Color(0xFFF2DFD8),
    saved: Color(0xFF3E6B52),
    danger: Color(0xFFA93226),
  );

  static const PaperPalette dark = PaperPalette(
    canvas: Color(0xFF161412),
    card: Color(0xFF211E1A),
    surfaceSoft: Color(0xFF2B2722),
    border: Color(0xFF3A352E),
    ink: Color(0xFFF2ECE2),
    mutedInk: Color(0xFFA69C8E),
    accent: Color(0xFFD96B4B),
    accentSoft: Color(0xFF3B241D),
    saved: Color(0xFF6EA383),
    danger: Color(0xFFE06C60),
  );

  @override
  PaperPalette copyWith({
    Color? canvas,
    Color? card,
    Color? surfaceSoft,
    Color? border,
    Color? ink,
    Color? mutedInk,
    Color? accent,
    Color? accentSoft,
    Color? saved,
    Color? danger,
  }) {
    return PaperPalette(
      canvas: canvas ?? this.canvas,
      card: card ?? this.card,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      border: border ?? this.border,
      ink: ink ?? this.ink,
      mutedInk: mutedInk ?? this.mutedInk,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      saved: saved ?? this.saved,
      danger: danger ?? this.danger,
    );
  }

  @override
  PaperPalette lerp(ThemeExtension<PaperPalette>? other, double t) {
    if (other is! PaperPalette) return this;
    return PaperPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t)!,
      border: Color.lerp(border, other.border, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      mutedInk: Color.lerp(mutedInk, other.mutedInk, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      saved: Color.lerp(saved, other.saved, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension PaperPaletteContext on BuildContext {
  PaperPalette get palette =>
      Theme.of(this).extension<PaperPalette>() ?? PaperPalette.light;
}

class AppTheme {
  AppTheme._();

  static const String fontSans = 'DM Sans';
  static const String fontSerif = 'Newsreader';
  static const String fontLora = 'Lora';
  static const String fontMono = 'IBM Plex Mono';
  static const String fontHand = 'Caveat';

  static ThemeData light() => _build(Brightness.light, PaperPalette.light);
  static ThemeData dark() => _build(Brightness.dark, PaperPalette.dark);

  static ThemeData _build(Brightness brightness, PaperPalette p) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: Colors.white,
      primaryContainer: p.accentSoft,
      onPrimaryContainer: p.accent,
      secondary: p.saved,
      onSecondary: Colors.white,
      error: p.danger,
      onError: Colors.white,
      surface: p.card,
      onSurface: p.ink,
      onSurfaceVariant: p.mutedInk,
      outline: p.border,
      outlineVariant: p.border,
      surfaceContainerHighest: p.surfaceSoft,
    );

    final baseText = brightness == Brightness.light
        ? ThemeData.light().textTheme
        : ThemeData.dark().textTheme;

    final bodyTextTheme = baseText.apply(
      fontFamily: fontSans,
      bodyColor: p.ink,
      displayColor: p.ink,
    );

    final serifDisplay = TextStyle(
      fontFamily: fontSerif,
      color: p.ink,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.4,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.canvas,
      extensions: <ThemeExtension<dynamic>>[p],
      textTheme: bodyTextTheme.copyWith(
        headlineLarge: serifDisplay.copyWith(fontSize: 32, height: 1.15),
        headlineMedium: serifDisplay.copyWith(fontSize: 26, height: 1.2),
        headlineSmall: serifDisplay.copyWith(fontSize: 22, height: 1.25),
        titleLarge: serifDisplay.copyWith(fontSize: 20, height: 1.25),
        titleMedium: bodyTextTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: p.ink,
        ),
        bodyMedium: bodyTextTheme.bodyMedium?.copyWith(
          color: p.mutedInk,
          height: 1.45,
        ),
        labelLarge: bodyTextTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.canvas,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.border, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.border, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.accent,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
        space: 1,
      ),
    );
  }

  /// Devuelve el `TextStyle` base correspondiente al ID de tipografía de un párrafo.
  static TextStyle paragraphTextStyle(
    String fontId, {
    required double baseFontSize,
    required Color color,
  }) {
    switch (fontId) {
      case 'serif':
        return TextStyle(
          fontFamily: fontSerif,
          fontSize: baseFontSize + 1.0,
          height: 1.56,
          color: color,
        );
      case 'lora':
        return TextStyle(
          fontFamily: fontLora,
          fontSize: baseFontSize,
          height: 1.62,
          color: color,
        );
      case 'mono':
        return TextStyle(
          fontFamily: fontMono,
          fontSize: baseFontSize - 1.5,
          height: 1.55,
          color: color,
        );
      case 'hand':
        return TextStyle(
          fontFamily: fontHand,
          fontSize: baseFontSize + 4.5,
          height: 1.38,
          color: color,
        );
      case 'sans':
      default:
        return TextStyle(
          fontFamily: fontSans,
          fontSize: baseFontSize,
          height: 1.62,
          color: color,
        );
    }
  }

  static TextStyle monoCounter(BuildContext context, {Color? color}) {
    return TextStyle(
      fontFamily: fontMono,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: color ?? context.palette.mutedInk,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  static TextStyle editorTitle(BuildContext context) {
    return TextStyle(
      fontFamily: fontSerif,
      fontSize: 28,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: -0.3,
      color: context.palette.ink,
    );
  }

  static TextStyle editorBody(BuildContext context, double fontSize) {
    return TextStyle(
      fontFamily: fontSans,
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      height: 1.62,
      color: context.palette.ink,
    );
  }
}
