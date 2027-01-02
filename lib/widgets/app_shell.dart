import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../models/enums.dart';
import '../navigation/shell_nav.dart';
import '../screens/chat_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/trainer_profile_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'menu_cards.dart';
import 'offline_banner.dart';
import 'trainer_access_banner.dart';

/// Ouverts depuis le haut de chaque page du candidat.
final NavItem accountItem = NavItem(
  id: 'compte',
  icon: Icons.account_circle_outlined,
  label: 'Mon profil',
  subtitle: 'Progression, concours et compte',
  builder: (_) => const ProfileScreen(),
);

/// Ouvert depuis le haut de chaque page du formateur.
final NavItem trainerProfileItem = NavItem(
  id: 'profil-formateur',
  icon: Icons.account_circle_outlined,
  label: 'Mon profil',
  subtitle: 'Centre, compte et apparence',
  builder: (_) => const TrainerProfileScreen(),
);

final NavItem assistantItem = NavItem(
  id: 'assistant',
  icon: Icons.auto_awesome_outlined,
  label: 'Assistant',
  subtitle: 'Poser une question sur le programme',
  builder: (_) => const ChatScreen(),
);

/// Cadre commun aux trois espaces. L'accueil montre les cartes du menu ; les
/// autres pages gardent leurs icônes en haut à partir de 960 px de large. En
/// dessous, une barre en bas donne les rubriques principales.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.child});

  static const double breakpoint = 960;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final role = state.isAdmin
        ? UserRole.admin
        : state.isFormateur
            ? UserRole.formateur
            : UserRole.candidat;
    final media = MediaQuery.of(context);
    final signedIn = !state.loading &&
        !state.atEntrance &&
        (state.isAdmin || state.isFormateur || state.hasProfile);
    final nav = ShellNav.instance;
    nav.syncRole(signedIn ? role : null);
    final wide = media.size.width >= breakpoint;
    final candidate = role == UserRole.candidat;
    // L'accueil de l'administrateur montre des chiffres, pas les cartes.
    final dashboard = role == UserRole.admin && state.hasServer;

    return ListenableBuilder(
      listenable:
          Listenable.merge([nav, nav.covered, nav.focused, nav.exercising]),
      builder: (context, _) {
        final strip = signedIn &&
            wide &&
            (dashboard || nav.tab != 0 || nav.covered.value);
        // Le clavier et une épreuve ont besoin de toute la hauteur.
        final bar = signedIn &&
            !wide &&
            !nav.exercising.value &&
            media.viewInsets.bottom == 0;
        return Column(
          children: [
            if (strip) _menu(MenuStrip(role: role)),
            Expanded(
              key: const ValueKey('page'),
              // Sans ce conteneur, la page ouverte masquerait le menu aux
              // lecteurs d'écran.
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: MediaQuery(
                  data: bar ? media.removePadding(removeBottom: true) : media,
                  child: signedIn && role != UserRole.admin
                      ? _TopFrame(
                          wide: wide,
                          assistant: candidate && kAiReady,
                          profile: candidate ? accountItem : trainerProfileItem,
                          initials: _initials(
                              candidate ? state.userName : state.formateurName),
                          child: child)
                      : child,
                ),
              ),
            ),
            if (signedIn && role == UserRole.formateur && state.hasServer)
              const TrainerAccessBanner(),
            if (signedIn) const OfflineBanner(),
            // Une fenêtre ouverte se ferme d'abord.
            if (bar)
              _menu(IgnorePointer(
                  ignoring: nav.focused.value, child: PhoneBar(role: role))),
          ],
        );
      },
    );
  }

  Widget _menu(Widget child) =>
      Semantics(container: true, explicitChildNodes: true, child: child);
}

String _initials(String? name) {
  final words = (name ?? '')
      .split(RegExp(r'[\s-]+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return 'C';
  final last = words.length > 1 ? words.last.characters.first : '';
  return (words.first.characters.first + last).toUpperCase();
}

/// Ajoute « Mon profil », et « Assistant » pour le candidat, en haut à droite
/// des pages. Les barres des pages leur réservent la place.
class _TopFrame extends StatelessWidget {
  const _TopFrame({
    required this.wide,
    required this.assistant,
    required this.profile,
    required this.initials,
    required this.child,
  });

  final bool wide;
  final bool assistant;
  final NavItem profile;
  final String initials;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([nav, nav.focused]),
      child: child,
      builder: (context, child) {
        final hidden = nav.focused.value;
        final theme = Theme.of(context);
        return Stack(
          children: [
            Positioned.fill(
              child: Theme(
                data: theme.copyWith(
                  appBarTheme: theme.appBarTheme.copyWith(
                    actionsPadding: EdgeInsets.only(
                        right: !assistant
                            ? (wide ? 72 : 56)
                            : wide
                                ? 196
                                : 104),
                  ),
                ),
                child: child!,
              ),
            ),
            if (!hidden)
              Positioned(
                top: MediaQuery.paddingOf(context).top,
                right: wide ? 20 : 8,
                height: kToolbarHeight,
                child: Material(
                  type: MaterialType.transparency,
                  child: Row(
                    children: [
                      if (assistant) ...[
                        _TopButton(
                          item: assistantItem,
                          selected: nav.openItem?.id == assistantItem.id,
                          child: wide
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14),
                                  child: Row(
                                    children: [
                                      Icon(Icons.auto_awesome_outlined,
                                          size: 18,
                                          color: AppTheme.frameAccent),
                                      SizedBox(width: 8),
                                      Text('Assistant',
                                          style: TextStyle(
                                              color: AppTheme.frameAccent,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_outlined,
                                  size: 20, color: AppTheme.frameAccent),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _TopButton(
                        item: profile,
                        filled: true,
                        selected: nav.openItem?.id == profile.id,
                        child: Text(initials,
                            style: const TextStyle(
                                color: AppTheme.onFill,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TopButton extends StatelessWidget {
  const _TopButton({
    required this.item,
    required this.child,
    required this.selected,
    this.filled = false,
  });

  final NavItem item;
  final Widget child;
  final bool selected;
  final bool filled;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: item.label,
        excludeSemantics: true,
        onTap: _open,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: _open,
          child: Ink(
            height: 40,
            decoration: BoxDecoration(
              color: filled || selected ? AppTheme.fill : null,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.frameAccent, width: 1.5),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40),
              child: Center(widthFactor: 1, child: child),
            ),
          ),
        ),
      );

  /// Garde la rubrique en cours, pour y revenir en fermant la page.
  void _open() => ShellNav.instance.open(item, section: ShellNav.instance.tab);
}
