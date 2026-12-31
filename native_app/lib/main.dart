// Punto de entrada de la aplicación móvil Native Notes (Flutter + Rust).
// Configura los controladores globales, el tema editorial claro/oscuro
// y arranca en la pantalla principal de biblioteca de notas.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/native_rust_bridge.dart';
import 'services/notes_controller.dart';
import 'services/settings_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsController = SettingsController();
  final notesController = NotesController(engine: RustNotesEngine());

  await Future.wait<void>(<Future<void>>[
    settingsController.load(),
    notesController.initialize(),
  ]);

  runApp(
    NativeNotesApp(
      notesController: notesController,
      settingsController: settingsController,
    ),
  );
}

class NativeNotesApp extends StatelessWidget {
  const NativeNotesApp({
    super.key,
    required this.notesController,
    required this.settingsController,
  });

  final NotesController notesController;
  final SettingsController settingsController;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<NotesController>.value(value: notesController),
        ChangeNotifierProvider<SettingsController>.value(
          value: settingsController,
        ),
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
