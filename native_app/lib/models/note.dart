// Modelos de datos inmutables para la interfaz Flutter de Native Notes.
// Reflejan el contrato JSON devuelto por el motor nativo en Rust.

/// Representación completa de una nota abierta en el editor.
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.content,
    required this.pinned,
    required this.createdAt,
    required this.updatedAt,
    required this.wordCount,
    required this.charCount,
    required this.lineCount,
    required this.excerpt,
  });

  final String id;
  final String title;
  final String content;
  final bool pinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int wordCount;
  final int charCount;
  final int lineCount;
  final String excerpt;

  /// Devuelve un título legible cuando el usuario aún no escribió uno.
  String get displayTitle => title.trim().isEmpty ? 'Nota sin título' : title;

  factory Note.fromJson(Map<String, dynamic> json) {
    return Note(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      pinned: json['pinned'] as bool? ?? false,
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      charCount: (json['charCount'] as num?)?.toInt() ?? 0,
      lineCount: (json['lineCount'] as num?)?.toInt() ?? 0,
      excerpt: json['excerpt'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'content': content,
      'pinned': pinned,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'wordCount': wordCount,
      'charCount': charCount,
      'lineCount': lineCount,
      'excerpt': excerpt,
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
    int? wordCount,
    int? charCount,
    int? lineCount,
    String? excerpt,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      pinned: pinned ?? this.pinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      wordCount: wordCount ?? this.wordCount,
      charCount: charCount ?? this.charCount,
      lineCount: lineCount ?? this.lineCount,
      excerpt: excerpt ?? this.excerpt,
    );
  }
}

/// Resumen ligero usado en la biblioteca principal y resultados de búsqueda.
class NoteSummary {
  const NoteSummary({
    required this.id,
    required this.title,
    required this.excerpt,
    required this.pinned,
    required this.createdAt,
    required this.updatedAt,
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
