# Roadmap — Native Notes

Hoja de ruta incremental para evolucionar Native Notes hacia una experiencia nativa completa de gestión de conocimiento personal.

## Fase 1 — Base nativa y edición fluida (Completada)
- [x] Arquitectura desacoplada **Flutter + Dart + Rust (`dart:ffi`)**.
- [x] Compilación automatizada en GitHub Actions para **ARM64 y ARM32**.
- [x] Pantalla principal con filtros, búsqueda y vista lista/cuadrícula.
- [x] Editor en vivo con autoguardado atómico en disco (archivo temporal + `rename`).
- [x] Pruebas unitarias en Rust y pruebas unitarias/widget en Flutter.

## Fase 2 — Formato en vivo, tipografías y seguridad de edición (Completada)
- [x] Parser Markdown ligero en Rust con offsets UTF-16 exactos (`markdown_parser.rs`).
- [x] Barra de acceso rápido de formato encima del teclado.
- [x] Tipografía independiente por párrafo (*Moderna*, *Editorial*, *Clásica*, *Mono*, *Manuscrita*) con remapeo automático al editar líneas.
- [x] Pila de **Deshacer / Rehacer** con agrupación de tecleo.
- [x] **Papelera de reciclaje** persistente con restaurar, borrar definitivo y vaciar.

## Fase 3 — Organización y portabilidad (Siguiente)
- [ ] Carpetas y subcarpetas de notas.
- [ ] Etiquetas (`#etiqueta`) indexadas por Rust con filtrado rápido.
- [ ] Exportar e importar notas en formato `.md` plano y respaldo `.zip`.
- [x] Modo Lectura / Renderizado nativo con botón para alternar y casillas `- [ ]` interactivas.

## Fase 4 — Conocimiento conectado
- [ ] Enlaces internos `[[Otra nota]]` con autocompletado rápido.
- [ ] Panel de **backlinks** (notas que enlazan a la actual) indexados en Rust.
- [ ] Búsqueda de texto completo (FTS) ultrarrápida y resaltado de coincidencias.
- [ ] Vista de mapa/grafo nativa usando `CustomPainter` (sin WebView).

## Fase 5 — Privacidad y experiencia avanzada
- [ ] Notas protegidas con bloqueo biométrico/PIN y cifrado local en Rust.
- [ ] Historial de versiones por nota (snapshots locales).
- [ ] Atajos, widgets de pantalla de inicio en Android y optimización de rendimiento en notas muy largas.
- [ ] Evaluación futura de APK dividido (`arm64-v8a` / `armeabi-v7a`) según el peso y demanda de dependencias.
