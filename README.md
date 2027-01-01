# Native Notes

Editor de notas nativo para Android construido con **Flutter + Dart + Rust**, sin WebView ni navegador embebido. Combina una interfaz fluida de inspiración editorial (papel y tinta) con un motor nativo en Rust encargado de la persistencia atómica, búsqueda, papelera, estadísticas y parser de formato en vivo.

> La raíz web (`index.html`, `src/`, `package.json`) se mantiene únicamente como **Hello World** de vista previa. La aplicación Android real vive en `native_app/`.

## Stack actual

| Capa | Tecnología | Versión verificada en CI |
|---|---|---|
| Interfaz móvil | Flutter (`package:material_ui`) | `3.50.4` (`material_ui 1.14.0`) |
| Lenguaje UI | Dart | `3.14.4` |
| Motor nativo | Rust (`cdylib` + `rlib`) | `1.101.0` |
| Puente nativo | `dart:ffi` + `package:ffi` (`2.2.0`) | `cargo-ndk 4.1.2` |
| Arquitecturas Android | `arm64-v8a` (64 bits) y `armeabi-v7a` (32 bits) | APK release universal ARM |

## Funcionalidades implementadas

- **Biblioteca de notas** con vista de **lista y cuadrícula**, filtros (*Todas*, *Fijadas*, *Recientes*) y menú rápido por tarjeta.
- **Editor en vivo con formato Rust** (`#`, `##`, `###`, `**negrita**`, `*cursiva*`, `~~tachado~~`, `` `código` ``, citas `>`, listas `-`, casillas `- [ ]` / `- [x]`, bloques de código ```` ``` ````) alineado en índices UTF-16 para no mover el cursor.
- **Modo Lectura / Renderizado** alternable con un botón en la barra superior (oculta `#`, `**`, `~~`, `` ` ``, etc., respeta la tipografía de cada párrafo y permite marcar casillas `- [ ]` directamente).
- **Barra de acceso rápido cómoda** encima del teclado para aplicar formato con un toque.
- **Tipografía independiente por párrafo** (*Moderna*, *Editorial*, *Clásica*, *Mono*, *Manuscrita*) con vista previa en vivo y ajuste automático de índices al insertar o borrar líneas.
- **Deshacer / Rehacer** con agrupación inteligente de tecleo, aplicable a texto, formato y tipografías.
- **Papelera de reciclaje** con recuperación individual, confirmación de borrado definitivo, vaciado total y *SnackBar* de deshacer inmediato.
- **Búsqueda instantánea** ejecutada por Rust en un `Isolate` secundario.
- **Ajustes persistentes**: tema claro/oscuro/auto, vista lista/cuadrícula, tamaño de fuente del editor, acceso a papelera e información real del motor Rust.

## Cómo compilar (GitHub Actions)

No necesitas PC para compilar el APK. El workflow `.github/workflows/build-native-notes.yml`:
1. Instala las últimas versiones estables de Java 17, Rust (con targets `aarch64-linux-android` y `armv7-linux-androideabi`) y Flutter/Dart.
2. Ejecuta `cargo check`, `cargo test` y `cargo clean` en `native_app/rust`.
3. Compila `libnative_notes_core.so` para `arm64-v8a` y `armeabi-v7a` con `cargo-ndk`.
4. Genera el proyecto Android y empaqueta las librerías `.so` en `jniLibs/`.
5. Ejecuta `flutter pub get`, `flutter analyze` y `flutter test`.
6. Compila el APK release y lo sube como artefacto descargable **`native-notes-android-apk`**.

## Licencias de dependencias

Solo se usan dependencias con licencias permisivas (**MIT**, **Apache-2.0**, **BSD-3-Clause**): `serde`, `serde_json`, `uuid`, `chrono`, `thiserror`, `cargo-ndk`, `ffi`, `path_provider`, `provider`, `intl`, `google_fonts`, `material_ui`, `flutter_lints`.
