import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/server_config.dart';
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

    // Sans serveur, l'accès formateur repose encore sur des codes locaux.
    if (!ServerConfig.isConfigured) {
      await FormateurCodeRepository().ensureDefaults();
    }
  } catch (e, stackTrace) {
    debugPrint('Erreur initialisation application : $e');
    debugPrintStack(stackTrace: stackTrace);
  }

  // Charge la session locale. Toujours appelé, même si l'initialisation a
  // échoué : sinon l'application resterait bloquée sur le chargement.
  await appState.load();
  await ThemeController.instance.load();

  // En arrière-plan : le démarrage ne doit jamais attendre le réseau.
  unawaited(appState.refreshAccount().then((_) => appState.syncContents()));

  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: appState,
      child: const PoliceConcoursApp(),
    ),
  );
}
