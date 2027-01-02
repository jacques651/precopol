import 'package:flutter/material.dart';

import '../models/enums.dart';
import '../screens/account_screen.dart';
import '../screens/admin_login_screen.dart';
import '../state/app_state.dart';
import 'shell_nav.dart';

/// Ouvre l'espace administrateur, toujours après vérification.
///
/// Avec un serveur : directement si le compte connecté est administrateur,
/// sinon par la page de connexion. Sans serveur : par l'identifiant et le mot
/// de passe de l'administrateur.
Future<void> openAdminSpace(AppState state) async {
  if (state.isAdmin && !state.atEntrance) return;
  if (!await ShellNav.instance.closePages()) return;
  if (state.hasServer && state.account?.role == UserRole.admin) {
    await state.enterAdmin();
    return;
  }
  ShellNav.instance.navigatorKey.currentState?.push(MaterialPageRoute<void>(
      builder: (_) => state.hasServer
          ? const AccountScreen(space: UserRole.admin)
          : const AdminLoginScreen()));
}
