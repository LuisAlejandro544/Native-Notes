# Estructura del Proyecto — Native Notes

```text
Native-Notes/
├── .github/
│   └── workflows/
│       └── build-native-notes.yml   # CI/CD: Rust + Flutter tests y APK (ARM32 + ARM64)
├── README.md                        # Descripción general, stack y compilación
├── ROADMAP.md                       # Evolución por fases del proyecto
├── STRUCTURE.md                     # Este mapa de archivos y responsabilidades
├── AI_CONTEXT.md                    # Contexto técnico compacto para modelos IA
├── AGENTS.md                        # Reglas y convenciones para agentes de código
├── README_AI.md                     # Guía rápida de arranque para asistentes IA
├── index.html, package.json, src/   # Contenedor web Hello World (no tocar)
└── native_app/                      # Aplicación móvil real (Flutter + Dart + Rust)
    ├── README.md
    ├── android_overrides/MainActivity.kt # Canal nativo de métricas de arranque Android
    ├── pubspec.yaml                 # Dependencias Flutter/Dart (material_ui 1.14, etc.)
    ├── analysis_options.yaml        # Reglas de linting (flutter_lints 6.0)
    ├── lib/
    │   ├── main.dart                # Punto de entrada, providers y MaterialApp
    │   ├── models/
    │   │   └── note.dart            # Note, NoteSummary, TextStats, FormatSpan, opciones de fuente
    │   ├── theme/
    │   │   └── app_theme.dart       # Paleta editorial clara/oscura y tipografías Google Fonts
    │   ├── services/
    │   │   ├── native_rust_bridge.dart     # Interfaz NotesEngine y binding FFI (Isolate.run)
    │   │   ├── notes_controller.dart       # Estado reactivo: notas activas, papelera y búsqueda
    │   │   ├── settings_controller.dart    # Persistencia JSON de preferencias
    │   │   ├── editor_history.dart         # Undo/Redo, remapeo de fuentes y formato rápido
    │   │   ├── live_markdown_controller.dart # Renderizado en vivo de spans Rust + fuente por párrafo
    │   │   └── startup_metrics.dart          # Cronómetro real Android + Flutter + Rust
    │   ├── screens/
    │   │   ├── home_screen.dart     # Biblioteca principal (lista/cuadrícula, filtros, papelera)
    │   │   ├── editor_screen.dart   # Editor en vivo + undo/redo + barra rápida + autoguardado
    │   │   ├── search_screen.dart   # Búsqueda en vivo delegada a Rust
    │   │   ├── trash_screen.dart    # Papelera (restaurar, borrar definitivo, vaciar)
    │   │   ├── settings_screen.dart     # Tema, vista, tamaño de fuente, papelera y depuración
    │   │   └── debug_tools_screen.dart  # Medición real de arranque e historial
    │   └── widgets/
    │       ├── note_card.dart            # Tarjeta reutilizable de nota
    │       ├── empty_notes_state.dart    # Estado vacío reutilizable
    │       ├── note_info_sheet.dart      # Hoja modal con métricas y metadatos
    │       ├── formatting_toolbar.dart   # Barra de formato rápido y selector de fuente por párrafo
    │       └── rendered_note_view.dart   # Vista renderizada (lectura) con casillas interactivas
    ├── rust/
    │   ├── Cargo.toml               # Crate `native_notes_core` (`cdylib` + `rlib`)
    │   └── src/
    │       ├── lib.rs               # Exportaciones públicas y suite de pruebas unitarias
    │       ├── models.rs            # Structs JSON, ALLOWED_FONTS y FormatSpan (UTF-16)
    │       ├── text_engine.rs       # Conteo de palabras/caracteres/líneas y extractos
    │       ├── markdown_parser.rs   # Parser Markdown en vivo con offsets UTF-16 exactos
    │       ├── storage.rs           # CRUD atómico en `notes/` y papelera en `trash/`
    │       └── ffi.rs               # Capa C-ABI segura (`catch_unwind` + `nn_free_string`)
    └── test/
        ├── in_memory_engine.dart         # Doble de prueba exclusivo para `flutter test`
        ├── editor_history_test.dart      # Tests de undo/redo, remapeo y formato rápido
        ├── notes_controller_test.dart    # Tests de CRUD, papelera, tipografías y ajustes
        └── widget_test.dart              # Tests E2E de pantallas y flujos clave
```

## Flujo de datos en vivo
1. El usuario escribe o pulsa una acción rápida en `EditorScreen`.
2. `EditorHistory` registra el cambio y `remapParagraphFonts` conserva la tipografía de cada párrafo.
3. `NotesController.parseMarkdown` llama por `dart:ffi` (en un `Isolate`) a `nn_parse_markdown` en Rust.
4. Rust devuelve `FormatSpan[]` en unidades UTF-16.
5. `LiveMarkdownController.buildTextSpan` combina las fuentes por párrafo y los spans de Rust sin ocultar caracteres (cursor 100% alineado).
6. Tras `350 ms` de pausa (debounce), `nn_update_note` escribe `<id>.json` de forma atómica en disco.
