# Native Notes — Módulo Android (`native_app`)

Aplicación móvil nativa para Android sin WebView. Consulta también la documentación en la raíz del repositorio (`../README.md`, `../STRUCTURE.md`, `../ROADMAP.md`, `../AI_CONTEXT.md`, `../AGENTS.md`, `../README_AI.md`).

## Características actuales
- Biblioteca principal (lista/cuadrícula, filtros *Todas*, *Fijadas*, *Recientes*).
- Editor en vivo con formato Markdown procesado por Rust (`markdown_parser.rs`) y barra de acceso rápido.
- Selector de tipografía independiente por párrafo (*Moderna*, *Editorial*, *Clásica*, *Mono*, *Manuscrita*).
- Deshacer / Rehacer con historial agrupado (`editor_history.dart`).
- Papelera persistente (`trash_screen.dart`) con restaurar, borrar definitivo y vaciar.
- Búsqueda instantánea en Rust y pantalla de ajustes.

## Compilación
Todo se compila y prueba automáticamente mediante `../.github/workflows/build-native-notes.yml` para `arm64-v8a` (64 bits) y `armeabi-v7a` (32 bits).
