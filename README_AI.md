# README_AI — Guía rápida para asistentes de IA

Lee este archivo antes de hacer cambios en **Native Notes**:

1. **Qué es:** App Android nativa (`native_app/`) en **Flutter 3.50.4 + Dart 3.14.4 + Rust 1.101.0** sin WebView. La raíz web es únicamente un **Hello World** y no se debe tocar.
2. **Dónde leer primero:**
   - `AI_CONTEXT.md` — versiones, contratos FFI, UTF-16, papelera, tipografías y rutas en disco.
   - `AGENTS.md` — reglas obligatorias de arquitectura, licencias, Rust, `material_ui` y commits.
   - `STRUCTURE.md` — árbol exacto de archivos y flujo de datos en vivo.
   - `ROADMAP.md` — qué ya está hecho y qué sigue.
3. **Checklist antes de push:**
   - Si modificaste `native_app/rust/src/`, actualiza pruebas en `rust/src/lib.rs` y verifica las firmas C-ABI en `native_app/lib/services/native_rust_bridge.dart`.
   - Si añadiste un método a `NotesEngine`, impleméntalo también en `native_app/test/in_memory_engine.dart`.
   - Usa `package:material_ui/material_ui.dart` en todos los archivos Flutter/test.
   - Mantén los rangos del parser Markdown en unidades UTF-16 y nunca ocultes caracteres dentro del `TextField`.
   - Confirma que `.github/workflows/build-native-notes.yml` pase en verde (ARM32 + ARM64 APK).
4. **Si falló un test o el build:** inspecciona el log del job de GitHub Actions, corrige únicamente la causa raíz y vuelve a hacer commit en español.
