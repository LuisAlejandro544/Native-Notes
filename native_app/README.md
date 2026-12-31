# Native Notes (Flutter + Dart + Rust)

Aplicación móvil nativa para Android sin WebView. Combina interfaz Flutter/Dart con un motor local en Rust encargado de la persistencia atómica, búsqueda y conteo de texto.

## Estructura

- `lib/main.dart`: Arranque, tema editorial y proveedores de estado.
- `lib/models/note.dart`: Modelos inmutables (`Note`, `NoteSummary`, `TextStats`, `AppSettings`).
- `lib/services/native_rust_bridge.dart`: Puente FFI hacia `libnative_notes_core.so` ejecutado en `Isolate`.
- `lib/services/notes_controller.dart`: Estado reactivo de notas, filtros y edición en vivo.
- `lib/services/settings_controller.dart`: Preferencias de tema, vista y tamaño de fuente.
- `lib/screens/`: Pantallas separadas (`home_screen.dart`, `editor_screen.dart`, `search_screen.dart`, `settings_screen.dart`).
- `lib/widgets/`: Componentes reutilizables (`note_card.dart`, `empty_notes_state.dart`, `note_info_sheet.dart`).
- `rust/src/`: Motor nativo en Rust (`models.rs`, `text_engine.rs`, `storage.rs`, `ffi.rs`, `lib.rs`).
- `test/`: Pruebas unitarias y de widgets en Dart.

## Compilación automática (GitHub Actions)

El workflow `.github/workflows/build-native-notes.yml`:
1. Instala las últimas versiones estables de Rust, Flutter y Dart.
2. Ejecuta `cargo check`, `cargo test` y `cargo clean`.
3. Compila `libnative_notes_core.so` para `arm64-v8a` (64 bits) y `armeabi-v7a` (32 bits).
4. Ejecuta `flutter analyze` y `flutter test`.
5. Genera y publica el APK release en los artefactos del workflow.
