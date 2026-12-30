import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/database_setup.dart';
import 'data/repositories/formateur_code_repository.dart';
import 'state/app_state.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appState = AppState();

  try {
    // Choisit le moteur SQLite adapté à la plateforme (web, bureau, mobile).
    await configureDatabaseFactory();

    // Initialisation de la base locale.
    await AppDatabase.instance.database;

    // Initialise les codes formateur par défaut.
    await FormateurCodeRepository().ensureDefaults();
  } catch (e, stackTrace) {
    debugPrint('Erreur initialisation application : $e');
    debugPrintStack(stackTrace: stackTrace);
  }

  // Charge la session locale. Toujours appelé, même si l'initialisation a
  // échoué : sinon l'application resterait bloquée sur le chargement.
  await appState.load();
  await ThemeController.instance.load();

  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: appState,
      child: const PoliceConcoursApp(),
    ),
  );
}
