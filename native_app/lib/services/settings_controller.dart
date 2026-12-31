// Controlador de preferencias de apariencia y lectura.
// Persiste los ajustes en un archivo JSON local mediante `path_provider`.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../models/note.dart';

class SettingsController extends ChangeNotifier {
  SettingsController({bool enableDiskPersistence = true})
      : _enableDiskPersistence = enableDiskPersistence;

  final bool _enableDiskPersistence;
  AppSettings _settings = const AppSettings();

  AppSettings get settings => _settings;

  ThemeMode get themeMode {
    switch (_settings.themePreference) {
      case AppThemePreference.light:
        return ThemeMode.light;
      case AppThemePreference.dark:
        return ThemeMode.dark;
      case AppThemePreference.system:
        return ThemeMode.system;
    }
  }

  Future<void> load() async {
    if (!_enableDiskPersistence) return;
    try {
      final file = await _settingsFile();
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _settings = AppSettings.fromJson(decoded);
      notifyListeners();
    } catch (_) {
      // Si el archivo aún no es legible, conservamos los valores predeterminados.
    }
  }

  Future<void> setThemePreference(AppThemePreference preference) async {
    _settings = _settings.copyWith(themePreference: preference);
    notifyListeners();
    await _save();
  }

  Future<void> setLibraryLayout(LibraryLayout layout) async {
    _settings = _settings.copyWith(libraryLayout: layout);
    notifyListeners();
    await _save();
  }

  Future<void> setEditorFontSize(double fontSize) async {
    _settings = _settings.copyWith(editorFontSize: fontSize.clamp(14.0, 24.0));
    notifyListeners();
    await _save();
  }

  Future<File> _settingsFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/native_notes_settings.json');
  }

  Future<void> _save() async {
    if (!_enableDiskPersistence) return;
    try {
      final file = await _settingsFile();
      await file.writeAsString(jsonEncode(_settings.toJson()), flush: true);
    } catch (_) {
      // No interrumpir la experiencia si el almacenamiento temporal falla.
    }
  }
}
