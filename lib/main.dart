import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_database.dart';
import 'data/repositories/formateur_code_repository.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appState = AppState();

  try {
    // Initialisation de la base locale.
    await AppDatabase.instance.database;

    // Initialise les codes formateur par défaut.
    await FormateurCodeRepository().ensureDefaults();

    // Charge la session locale.
    await appState.load();
  } catch (e, stackTrace) {
    debugPrint('Erreur initialisation application : $e');
    debugPrintStack(stackTrace: stackTrace);
  }

  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: appState,
      child: const PoliceConcoursApp(),
    ),
  );
}