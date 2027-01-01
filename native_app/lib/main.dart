// Punto de entrada de la aplicación móvil Native Notes (Flutter + Rust).
// Arranca la interfaz de inmediato sin bloquear `runApp()` en disco ni FFI,
// y registra por separado el primer fotograma visible (TTID) y el momento en
// que los ajustes y el motor Rust terminan de cargar (TTFD).

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/native_rust_bridge.dart';
import 'services/notes_controller.dart';
import 'services/settings_controller.dart';
import 'services/startup_metrics.dart';
import 'theme/app_theme.dart';

void main() {
  final startupMetrics = StartupMetricsService()..startMainClock();
  WidgetsFlutterBinding.ensureInitialized();

  final settingsController = SettingsController();
  final notesController = NotesController(engine: RustNotesEngine());

  // Lanzamos la UI inmediatamente para reducir el tiempo hasta el primer frame.
  runApp(
    NativeNotesApp(
      notesController: notesController,
      settingsController: settingsController,
      startupMetrics: startupMetrics,
    ),
  );

  // Capturamos el primer fotograma visible (TTID) en cuanto Flutter pinta.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(startupMetrics.captureFirstFrame());
  });

  // Cargamos ajustes y el bootstrap único de Rust en paralelo sin bloquear el UI.
  unawaited(
    _loadInitialData(
      settingsController: settingsController,
      notesController: notesController,
      startupMetrics: startupMetrics,
    ),
  );
}

Future<void> _loadInitialData({
  required SettingsController settingsController,
  required NotesController notesController,
  required StartupMetricsService startupMetrics,
}) async {
  final settingsWatch = Stopwatch()..start();
  final rustWatch = Stopwatch()..start();

  await Future.wait<void>(<Future<void>>[
    settingsController.load().then((_) {
      settingsWatch.stop();
      startupMetrics.recordSettingsLoad(settingsWatch.elapsedMilliseconds);
    }),
    notesController.initialize().then((_) {
      rustWatch.stop();
      startupMetrics.recordRustInit(
        rustWatch.elapsedMilliseconds,
        notesCount: notesController.allNotes.length,
        engineVersion: notesController.engineVersion,
      );
    }),
  ]);

  await startupMetrics.markDataReady(
    notesCount: notesController.allNotes.length,
    engineVersion: notesController.engineVersion,
  );
}

class NativeNotesApp extends StatelessWidget {
  const NativeNotesApp({
    super.key,
    required this.notesController,
    required this.settingsController,
    this.startupMetrics,
  });

  final NotesController notesController;
  final SettingsController settingsController;
  final StartupMetricsService? startupMetrics;

  @override
  Widget build(BuildContext context) {
    final metrics =
        startupMetrics ?? StartupMetricsService(enableDiskPersistence: false);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<NotesController>.value(value: notesController),
        ChangeNotifierProvider<SettingsController>.value(
          value: settingsController,
        ),
        ChangeNotifierProvider<StartupMetricsService>.value(value: metrics),
      ],
      child: Consumer<SettingsController>(
        builder: (context, settings, _) {
          return MaterialApp(
            title: 'Native Notes',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: settings.themeMode,
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
