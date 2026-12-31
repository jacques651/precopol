import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/local_sharing.dart';
import '../models/enums.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Entre sans code dans un espace. Réservé à la version de test publique.
Future<void> openTestSpace(AppState state, UserRole space) async {
  if (!kPublicTest || !await ShellNav.instance.closePages()) return;
  switch (space) {
    case UserRole.candidat:
      if (state.hasProfile) {
        await state.switchToCandidat();
      } else {
        await state.setProfile(Cycle.officier, ConcoursType.professionnel,
            name: 'Candidat Test');
      }
    case UserRole.formateur:
      final name = state.formateurName;
      await state.enterFormateur(
          name: name.isEmpty
              ? (await LocalSharing().myTrainerCard())!.name
              : name,
          code: LocalSharing.trainerCode);
    case UserRole.admin:
      await state.enterAdmin();
  }
}

/// Espaces que la personne peut ouvrir : tous dans la version de test, ceux de
/// son compte dans la version normale.
List<UserRole> openSpaces({required bool test, required UserRole? account}) => [
      UserRole.candidat,
      if (test || account == UserRole.formateur || account == UserRole.admin)
        UserRole.formateur,
      if (test || account == UserRole.admin) UserRole.admin,
    ];

Future<void> _changeSpace(AppState state, UserRole space) async {
  if (kPublicTest) return openTestSpace(state, space);
  if (!await ShellNav.instance.closePages()) return;
  switch (space) {
    case UserRole.candidat:
      await state.switchToCandidat();
    case UserRole.formateur:
      await state.enterFormateur();
    case UserRole.admin:
      await state.enterAdmin();
  }
}

/// Rappelle en haut de chaque page l'espace où l'on se trouve et permet d'en
/// changer. Rien ne s'affiche si la personne n'a qu'un espace.
class SpaceBar extends StatelessWidget {
  const SpaceBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final spaces = openSpaces(test: kPublicTest, account: state.account?.role);
    final shown = spaces.length > 1 &&
        !state.loading &&
        (state.isAdmin || state.isFormateur || state.hasProfile);
    final media = MediaQuery.of(context);
    return Column(
      children: [
        if (shown) _bar(state, spaces, media),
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

  Widget _bar(AppState state, List<UserRole> spaces, MediaQueryData media) {
    final wide = media.size.width >= 700;
    final where = Text(
      'Vous êtes dans l\'espace ${state.role.label.toLowerCase()}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
          color: AppTheme.onFill, fontSize: 13, fontWeight: FontWeight.w600),
    );
    final choices = Row(
      children: [
        for (final space in spaces) Expanded(child: _choice(state, space)),
      ],
    );
    return Material(
      color: AppTheme.frame,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, media.padding.top + 6, 12, 6),
        child: wide
            ? Row(children: [
                Expanded(child: where),
                SizedBox(width: 440, child: choices),
              ])
            : Column(children: [where, const SizedBox(height: 4), choices]),
      ),
    );
  }

  Widget _choice(AppState state, UserRole space) {
    final selected = state.role == space;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Semantics(
        button: true,
        selected: selected,
        label: 'Espace ${space.label.toLowerCase()}',
        excludeSemantics: true,
        onTap: selected ? null : () => _changeSpace(state, space),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: selected ? null : () => _changeSpace(state, space),
          child: Ink(
            height: 40,
            decoration: BoxDecoration(
              color: selected ? AppTheme.frameAccent : null,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.frameAccent),
            ),
            child: Center(
              child: Text(
                space.label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? AppTheme.frame : AppTheme.frameAccent,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Les trois espaces, sur la page de démarrage de la version de test.
class SpaceChoices extends StatelessWidget {
  const SpaceChoices({super.key});

  static const _details = {
    UserRole.candidat: (Icons.school_outlined, 'Réviser et s\'entraîner'),
    UserRole.formateur: (Icons.groups_outlined, 'Gérer ses formations'),
    UserRole.admin: (
      Icons.admin_panel_settings_outlined,
      'Contenus, accès et offres'
    ),
  };

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Choisissez votre espace',
                  style: TextStyle(
                      color: AppTheme.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                  'Version de test : tout est ouvert, sans code. Vos essais '
                  'restent sur cet appareil.',
                  style: TextStyle(color: AppTheme.muted, height: 1.4)),
              const SizedBox(height: 8),
              for (final MapEntry(key: space, value: (icon, text))
                  in _details.entries)
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.tint,
                      child: Icon(icon, color: AppTheme.accent),
                    ),
                    title: Text('Espace ${space.label.toLowerCase()}',
                        style: TextStyle(
                            color: AppTheme.ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(text),
                    trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
                    onTap: () => openTestSpace(context.read<AppState>(), space),
                  ),
                ),
            ],
          ),
        ),
      );
}
