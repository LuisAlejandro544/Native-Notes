// Modelos de datos inmutables para la interfaz Flutter de Native Notes.
// Reflejan el contrato JSON devuelto por el motor nativo en Rust:
// notas activas, papelera, tipografías por párrafo y rangos de formato en vivo.

/// Opciones de tipografía disponibles para cada párrafo individual.
class ParagraphFontOption {
  const ParagraphFontOption({
    required this.id,
    required this.label,
    required this.description,
    required this.sample,
  });

  final String id;
  final String label;
  final String description;
  final String sample;

  static const List<ParagraphFontOption> all = <ParagraphFontOption>[
    ParagraphFontOption(
      id: 'sans',
      label: 'Moderna',
      description: 'Limpia y equilibrada para notas diarias.',
      sample: 'Ideas claras y rápidas.',
    ),
    ParagraphFontOption(
      id: 'serif',
      label: 'Editorial',
      description: 'Serif contemporánea para títulos y ensayos.',
      sample: 'Como páginas de un libro impreso.',
    ),
    ParagraphFontOption(
      id: 'lora',
      label: 'Clásica',
      description: 'Lectura pausada para párrafos largos.',
      sample: 'Una pausa serena entre cada línea.',
    ),
    ParagraphFontOption(
      id: 'mono',
      label: 'Mono',
      description: 'Espacio fijo ideal para datos y código.',
      sample: 'const notas = "nativas";',
    ),
    ParagraphFontOption(
      id: 'hand',
      label: 'Manuscrita',
      description: 'Trazo cálido estilo libreta personal.',
      sample: 'Anotación rápida del día.',
    ),
  ];

  static ParagraphFontOption byId(String id) {
    return all.firstWhere(
      (option) => option.id == id,
      orElse: () => all.first,
    );
  }
}

/// Tipos de formato en vivo devueltos por el parser Markdown en Rust.
enum SpanKind {
  heading1,
  heading2,
  heading3,
  bold,
  italic,
  strikethrough,
  inlineCode,
  codeBlock,
  blockquote,
  bulletList,
  taskUnchecked,
  taskChecked,
  marker,
}

/// Rango de estilo en unidades UTF-16 alineado con `String` de Dart.
class FormatSpan {
  const FormatSpan({
    required this.start,
    required this.end,
    required this.kind,
  });

  final int start;
  final int end;
  final SpanKind kind;

  factory FormatSpan.fromJson(Map<String, dynamic> json) {
    final kindName = json['kind'] as String? ?? 'marker';
    return FormatSpan(
      start: (json['start'] as num?)?.toInt() ?? 0,
      end: (json['end'] as num?)?.toInt() ?? 0,
      kind: SpanKind.values.firstWhere(
        (k) => k.name == kindName,
        orElse: () => SpanKind.marker,
      ),
    );
  }
}

/// Representación completa de una nota abierta en el editor.
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.content,
    required this.pinned,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.wordCount,
    required this.charCount,
    required this.lineCount,
    required this.excerpt,
    this.paragraphFonts = const <int, String>{},
  });

  final String id;
  final String title;
  final String content;
  final bool pinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final int wordCount;
  final int charCount;
  final int lineCount;
  final String excerpt;
  final Map<int, String> paragraphFonts;

  /// Devuelve un título legible cuando el usuario aún no escribió uno.
  String get displayTitle => title.trim().isEmpty ? 'Nota sin título' : title;

  factory Note.fromJson(Map<String, dynamic> json) {
    final rawFonts = json['paragraphFonts'];
    final parsedFonts = <int, String>{};
    if (rawFonts is Map) {
      rawFonts.forEach((key, value) {
        final idx = int.tryParse(key.toString());
        if (idx != null && value is String && value != 'sans') {
          parsedFonts[idx] = value;
        }
      });
    }

    return Note(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      pinned: json['pinned'] as bool? ?? false,
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
      deletedAt: _parseNullableDate(json['deletedAt']),
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      charCount: (json['charCount'] as num?)?.toInt() ?? 0,
      lineCount: (json['lineCount'] as num?)?.toInt() ?? 0,
      excerpt: json['excerpt'] as String? ?? '',
      paragraphFonts: Map<int, String>.unmodifiable(parsedFonts),
    );
  }

  Map<String, dynamic> toJson() {
    final serializedFonts = <String, String>{};
    paragraphFonts.forEach((key, value) {
      if (value != 'sans') {
        serializedFonts[key.toString()] = value;
      }
    });

    return <String, dynamic>{
      'id': id,
      'title': title,
      'content': content,
      'pinned': pinned,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      if (deletedAt != null) 'deletedAt': deletedAt!.toUtc().toIso8601String(),
      'wordCount': wordCount,
      'charCount': charCount,
      'lineCount': lineCount,
      'excerpt': excerpt,
      'paragraphFonts': serializedFonts,
    };
  }

  NoteSummary toSummary() {
    return NoteSummary(
      id: id,
      title: title,
      excerpt: excerpt,
      pinned: pinned,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
      wordCount: wordCount,
      charCount: charCount,
      lineCount: lineCount,
    );
  }

  Note copyWith({
    String? id,
    String? title,
    String? content,
    bool? pinned,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    int? wordCount,
    int? charCount,
    int? lineCount,
    String? excerpt,
    Map<int, String>? paragraphFonts,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      pinned: pinned ?? this.pinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      wordCount: wordCount ?? this.wordCount,
      charCount: charCount ?? this.charCount,
      lineCount: lineCount ?? this.lineCount,
      excerpt: excerpt ?? this.excerpt,
      paragraphFonts: paragraphFonts ?? this.paragraphFonts,
    );
  }
}

/// Resumen ligero usado en la biblioteca principal, búsqueda y papelera.
class NoteSummary {
  const NoteSummary({
    required this.id,
    required this.title,
    required this.excerpt,
    required this.pinned,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.wordCount,
    required this.charCount,
    required this.lineCount,
  });

  final String id;
  final String title;
  final String excerpt;
  final bool pinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final int wordCount;
  final int charCount;
  final int lineCount;

  String get displayTitle => title.trim().isEmpty ? 'Nota sin título' : title;

  String get displayExcerpt =>
      excerpt.trim().isEmpty ? 'Empieza a escribir en esta nota…' : excerpt;

  factory NoteSummary.fromJson(Map<String, dynamic> json) {
    return NoteSummary(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      excerpt: json['excerpt'] as String? ?? '',
      pinned: json['pinned'] as bool? ?? false,
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
      deletedAt: _parseNullableDate(json['deletedAt']),
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      charCount: (json['charCount'] as num?)?.toInt() ?? 0,
      lineCount: (json['lineCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Estadísticas editoriales en vivo devueltas por Rust.
class TextStats {
  const TextStats({
    required this.wordCount,
    required this.charCount,
    required this.lineCount,
  });

  final int wordCount;
  final int charCount;
  final int lineCount;

  static const TextStats empty = TextStats(
    wordCount: 0,
    charCount: 0,
    lineCount: 0,
  );

  factory TextStats.fromJson(Map<String, dynamic> json) {
    return TextStats(
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      charCount: (json['charCount'] as num?)?.toInt() ?? 0,
      lineCount: (json['lineCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Filtros disponibles en la biblioteca principal.
enum NotesFilter {
  all,
  pinned,
  recent,
}

/// Preferencias visuales de la pantalla de inicio.
enum LibraryLayout {
  list,
  grid,
}

/// Preferencia de tema de la aplicación.
enum AppThemePreference {
  system,
  light,
  dark,
}

/// Estado persistente de ajustes del usuario.
class AppSettings {
  const AppSettings({
    this.themePreference = AppThemePreference.light,
    this.libraryLayout = LibraryLayout.list,
    this.editorFontSize = 17.0,
  });

  final AppThemePreference themePreference;
  final LibraryLayout libraryLayout;
  final double editorFontSize;

  AppSettings copyWith({
    AppThemePreference? themePreference,
    LibraryLayout? libraryLayout,
    double? editorFontSize,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      libraryLayout: libraryLayout ?? this.libraryLayout,
      editorFontSize: editorFontSize ?? this.editorFontSize,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'themePreference': themePreference.name,
      'libraryLayout': libraryLayout.name,
      'editorFontSize': editorFontSize,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final themeName = json['themePreference'] as String?;
    final layoutName = json['libraryLayout'] as String?;
    final fontSize = (json['editorFontSize'] as num?)?.toDouble() ?? 17.0;

    return AppSettings(
      themePreference: AppThemePreference.values.firstWhere(
        (e) => e.name == themeName,
        orElse: () => AppThemePreference.light,
      ),
      libraryLayout: LibraryLayout.values.firstWhere(
        (e) => e.name == layoutName,
        orElse: () => LibraryLayout.list,
      ),
      editorFontSize: fontSize.clamp(14.0, 24.0),
    );
  }
}

DateTime _parseDate(Object? value) {
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) {
      return parsed.toLocal();
    }
  }
  return DateTime.now();
}

DateTime? _parseNullableDate(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value)?.toLocal();
  }
  return null;
}
