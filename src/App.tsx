/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

/**
 * Componente principal de la aplicación.
 * Por ahora muestra únicamente el mensaje "Hello World" centrado en pantalla
 * como punto de partida antes de definir las funciones del proyecto.
 */
export default function App() {
  return (
    <main className="flex min-h-screen w-full items-center justify-center bg-white text-slate-900">
      <h1 className="text-4xl font-semibold tracking-tight sm:text-5xl">
        Hello World
      </h1>
    </main>
  );
}
