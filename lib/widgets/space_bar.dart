import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/local_sharing.dart';
import '../models/enums.dart';
import '../navigation/shell_nav.dart';
import '../screens/account_screen.dart';
import '../screens/welcome_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Revient à l'espace public, ouvert à tous.
Future<void> openPublicSpace(AppState state) async {
  if (await ShellNav.instance.closePages()) state.openEntrance();
}

/// Entre dans l'espace formateur sans validation. Réservé à la version de test.
Future<void> openTestTrainer(AppState state) async {
  if (!kPublicTest || !await ShellNav.instance.closePages()) return;
  final name = state.formateurName;
  await state.enterFormateur(
      name: name.isEmpty ? (await LocalSharing().myTrainerCard())!.name : name,
      code: LocalSharing.trainerCode);
}

/// Seule entrée de l'espace administrateur.
Future<void> openAdminSpace(AppState state) async {
  if (!await ShellNav.instance.closePages()) return;
  if (kPublicTest || state.account?.role == UserRole.admin) {
    await state.enterAdmin();
    return;
  }
  await ShellNav.instance.navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
          builder: (_) => AccountService.instance == null
              ? const WelcomeScreen()
              : const AccountScreen()));
}

/// Rappelle en haut de chaque page l'espace où l'on se trouve. L'espace public
/// y montre l'entrée de l'administrateur ; les autres, le retour à l'accueil.
class SpaceBar extends StatelessWidget {
  const SpaceBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final shown = !state.loading;
    final media = MediaQuery.of(context);
    return Column(
      children: [
        if (shown)
          MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3, child: _bar(state, media)),
        Expanded(
          key: const ValueKey('application'),
          child: MediaQuery(
            data: shown ? media.removePadding(removeTop: true) : media,
            child: child,
          ),
        ),
      ],
    );
  }

  Widget _bar(AppState state, MediaQueryData media) => Material(
        color: AppTheme.frame,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, media.padding.top + 4, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  state.atEntrance
                      ? 'Espace public'
                      : 'Espace ${state.role.label.toLowerCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppTheme.onFill,
                      fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
              ),
              if (state.atEntrance)
                _button(Icons.lock_outline, 'Administrateur',
                    () => openAdminSpace(state))
              else
                _button(Icons.arrow_back, 'Accueil public',
                    () => openPublicSpace(state)),
            ],
          ),
        ),
      );

  Widget _button(IconData icon, String label, VoidCallback open) =>
      TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: AppTheme.frameAccent,
          minimumSize: const Size(0, 44),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        onPressed: open,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
}
