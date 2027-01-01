# AGENTS.md — Reglas para agentes de desarrollo

Instrucciones obligatorias para cualquier agente o colaborador que modifique este repositorio.

## Alcance y estructura
1. **No modificar la web Hello World** (`index.html`, `package.json`, `src/`, `vite.config.ts`, `tsconfig.json`, `metadata.json`) salvo petición explícita.
2. Todo el código de la app Android vive dentro de `native_app/`.
3. Mantener arquitectura modular y comentarios claros al inicio de cada archivo explicando su lógica y propósito.
4. No introducir nombres de archivos ni identificadores con marcas protegidas por derechos de autor.

## Reglas de dependencias y licencias
1. Usar únicamente dependencias con licencias permisivas (**MIT**, **Apache-2.0**, **BSD-3-Clause**). Prohibido añadir dependencias copyleft o que exijan abrir el código o atribución obligatoria en UI.
2. Preferir dependencias reales y mantenidas antes que reimplementaciones frágiles.
3. En Flutter 3.47+, importar siempre `package:material_ui/material_ui.dart` (nunca `package:flutter/material.dart`).

## Reglas de Rust y Android
1. Mantener soporte para **64 bits (`arm64-v8a`) y 32 bits (`armeabi-v7a`)** salvo instrucción contraria del usuario.
2. Ejecutar `cargo check`, `cargo test` y `cargo clean` en `native_app/rust` dentro del flujo de CI.
3. Toda función FFI debe envolverse en `catch_unwind`, validar punteros nulos/UTF-8 y devolver JSON con `ApiResponse<T>`. Toda memoria devuelta se libera con `nn_free_string`.
4. Cualquier índice de texto enviado de Rust a Dart debe expresarse en **unidades UTF-16**.
5. No bloquear el hilo principal de Flutter: ejecutar llamadas FFI pesadas dentro de `Isolate.run(...)`.

## Reglas de diseño e interfaz
1. No mezclar todo en una sola pantalla; crear pantallas separadas o modales (`BottomSheet` / `AlertDialog`) donde corresponda.
2. Evitar minimalismo extremo y estilos genéricos; respetar la paleta editorial definida en `lib/theme/app_theme.dart`.
3. No alterar diseño, iconos ni lógica existente que no sea parte del pedido del usuario.

## Verificación y seguridad
1. Tras cada cambio en `native_app/`, ejecutar/verificar el workflow de GitHub Actions y confirmar que pasan `cargo test`, `flutter analyze`, `flutter test` y la generación del APK.
2. Nunca guardar ni commitear tokens, claves privadas ni credenciales en el repositorio.
3. Escribir mensajes de commit claros en español.
