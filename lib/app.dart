import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/admin_home_screen.dart';
import 'screens/formateur_home_screen.dart';
import 'screens/identification_screen.dart';
import 'screens/main_scaffold.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

class PoliceConcoursApp extends StatelessWidget {
  const PoliceConcoursApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PRECO-PN',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _RootRouter(),
    );
  }
}

/// Aiguille vers l'espace adéquat selon l'état.
class _RootRouter extends StatelessWidget {
  const _RootRouter();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    if (state.loading) {
      return const Scaffold(
        backgroundColor: AppTheme.surface,
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
          ),
        ),
      );
    }

    if (state.isAdmin) return const AdminHomeScreen();
    if (state.isFormateur) return const FormateurHomeScreen();
    if (!state.hasProfile) return const IdentificationScreen();

    return const MainScaffold();
  }
}
