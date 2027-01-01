# AI Context — Native Notes

Resumen técnico de alta densidad para retomar el desarrollo con precisión.

- **Objetivo:** Editor de notas nativo Android sin WebView (inspiración funcional en editores de conocimiento personal, pero 100% nativo y con nombres neutros).
- **Entorno del dueño del proyecto:** Trabaja desde teléfono (sin PC local). Toda compilación y verificación se ejecuta en **GitHub Actions** (`.github/workflows/build-native-notes.yml`).
- **Distribución objetivo:** APK directo / Uptodown. Se compilan **ambas arquitecturas ARM**: `arm64-v8a` (64 bits) y `armeabi-v7a` (32 bits).
- **Web root:** La raíz del repo (`index.html`, `src/`, `package.json`) es solo un **Hello World** web; NO mezclar ni modificar con la app Android.

## Versiones y API crítica
- **Flutter:** `3.50.4` (stable). **Importante:** En Flutter 3.47+, `package:flutter/material.dart` está deprecado y choca con `google_fonts: 9.0.0` (`TextTheme` incompatible). Usar SIEMPRE **`import 'package:material_ui/material_ui.dart';`** (`material_ui: ^1.14.0`).
- **Dart:** `3.14.4` (soporta `private_named_parameters`, ej. `this._engine`).
- **Rust:** `1.101.0` (stable), edición 2021, crate `native_notes_core` (`cdylib` + `rlib`).
- **Puente FFI:** C-ABI manual (`dart:ffi` + `package:ffi`), todas las respuestas envueltas en `ApiResponse<T>` JSON y liberadas con `nn_free_string`. Todas las llamadas Dart se ejecutan en `Isolate.run(...)`.
- **Rust unit tests:** El workflow ejecuta `cargo check`, `cargo test` y `cargo clean` antes y después de `cargo-ndk`.

## Contratos clave
- **Offsets de `FormatSpan`:** Siempre en **unidades UTF-16** (`ch.len_utf16()` en Rust), alineados con `String` de Dart.
- **Tipografías permitidas por párrafo:** `["sans", "serif", "lora", "mono", "hand"]`. `"sans"` es el valor por defecto y se omite al serializar en JSON.
- **Almacenamiento en disco:**
  - Notas activas: `<docs>/native_notes_vault/notes/<id>.json`
  - Papelera: `<docs>/native_notes_vault/trash/<id>.json`
  - Ajustes: `<docs>/native_notes_settings.json`
- **Escritura atómica:** archivo temporal hermano `.tmp` + `sync_all()` + `fs::rename`.
- **Eliminación segura:** `nn_delete_note` y `nn_trash_note` mueven la nota a papelera (`deleted_at` ISO-8601). El borrado irreversible ocurre solo vía `nn_permanently_delete_note` o `nn_empty_trash`.

## Decisiones de diseño UI
- Estética editorial **papel y tinta** (crema `#F5F1E8`, tinta `#1F1C18`, acento terracota `#B5482A`; modo oscuro cálido `#161412`).
- Múltiples pantallas separadas con navegación clara (`HomeScreen`, `EditorScreen`, `SearchScreen`, `TrashScreen`, `SettingsScreen`) y hojas modales (`NoteInfoSheet`, `ParagraphFontPickerSheet`).
- Nunca ocultar caracteres de sintaxis Markdown en el `TextField` para evitar saltos de cursor en teclados Android.

- **Arranque optimizado**: `nn_bootstrap(storage_dir)` carga versión, notas activas y papelera en una sola llamada FFI mediante un único `_RustWorker` (Isolate persistente que abre `libnative_notes_core.so` una sola vez), `runApp()` no espera a disco/FFI (TTID y TTFD medidos por separado en `StartupMetricsService`), y las 5 familias tipográficas OFL 1.1 (`DM Sans`, `Newsreader`, `Lora`, `IBM Plex Mono`, `Caveat`) están empaquetadas localmente en `native_app/assets/fonts/`.
