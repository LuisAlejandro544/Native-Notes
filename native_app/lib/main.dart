// Punto de entrada de la aplicación móvil Native Notes (Flutter + Rust).
// Inicia la medición real de arranque, carga preferencias y motor Rust,
// y lanza la pantalla principal de biblioteca de notas.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/native_rust_bridge.dart';
import 'services/notes_controller.dart';
import 'services/settings_controller.dart';
import 'services/startup_metrics.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  final startupMetrics = StartupMetricsService()..startMainClock();
  WidgetsFlutterBinding.ensureInitialized();

  final settingsController = SettingsController();
  final notesController = NotesController(engine: RustNotesEngine());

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

  runApp(
    NativeNotesApp(
      notesController: notesController,
      settingsController: settingsController,
      startupMetrics: startupMetrics,
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    startupMetrics.captureFirstFrame();
  });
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
