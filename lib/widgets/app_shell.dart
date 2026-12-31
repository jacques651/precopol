import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/leave_space.dart';
import '../navigation/shell_nav.dart';
import '../screens/chat_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/trainer_profile_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import 'horizon.dart';
import 'offline_banner.dart';

/// Indique aux pages si le menu latéral est affiché.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.hasSidebar, required super.child});

  final bool hasSidebar;

  static bool hasSidebarOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>()?.hasSidebar ??
      false;

  @override
  bool updateShouldNotify(ShellScope old) => old.hasSidebar != hasSidebar;
}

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

/// Cadre commun. Le formateur et l'administrateur ont un menu latéral à partir
/// de 960 px de large. Le candidat a son menu sur l'horizon, rappelé en haut des
/// pages ouvertes quand l'écran est large.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.child});

  static const double breakpoint = 960;
  static const double sidebarWidth = 256;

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
    ShellNav.instance.syncRole(signedIn ? role : null);
    final wide = signedIn && media.size.width >= breakpoint;
    final candidate = role == UserRole.candidat;

    final sidebar = wide && !candidate;

    return ShellScope(
      hasSidebar: sidebar,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sidebar)
            SizedBox(
              width: sidebarWidth,
              child: _Sidebar(role: role, state: state),
            ),
          Expanded(
            key: const ValueKey('contenu'),
            // Sans ce conteneur, la page ouverte masquerait le menu aux
            // lecteurs d'écran.
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              child: MediaQuery(
                data: sidebar
                    ? media.copyWith(
                        size: Size(
                            media.size.width - sidebarWidth, media.size.height))
                    : media,
                child: Column(
                  children: [
                    if (wide && candidate) const _OpenPageMenu(),
                    Expanded(
                        key: const ValueKey('page'),
                        // Même raison : le menu rappelé au-dessus reste lisible.
                        child: Semantics(
                            container: true,
                            explicitChildNodes: true,
                            child: signedIn && role != UserRole.admin
                                ? _TopFrame(
                                    wide: wide,
                                    assistant: candidate,
                                    profile: candidate
                                        ? accountItem
                                        : trainerProfileItem,
                                    initials: _initials(candidate
                                        ? state.userName
                                        : state.formateurName),
                                    child: child)
                                : child)),
                    if (wide) const OfflineBanner(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rappelle le menu du candidat au-dessus d'une page ouverte.
class _OpenPageMenu extends StatelessWidget {
  const _OpenPageMenu();

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([nav, nav.covered]),
      builder: (context, _) {
        if (!nav.covered.value) return const SizedBox.shrink();
        final open = nav.openItem?.id;
        return HorizonMenu(
          sections: candidateSections,
          index: open == accountItem.id || open == assistantItem.id
              ? null
              : nav.tab,
        );
      },
    );
  }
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

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.role, required this.state});

  final UserRole role;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    final sections = sectionsFor(role);
    final candidate = role == UserRole.candidat;
    final space = switch (role) {
      UserRole.candidat => 'Espace candidat',
      UserRole.formateur => 'Espace formateur',
      UserRole.admin => 'Espace administrateur',
    };

    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppTheme.heroGradient,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/images/preco_pn_logo.jpeg',
                          width: 40, height: 40),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('PRECO-POL',
                              style: TextStyle(
                                  color: AppTheme.onFill,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800)),
                          Text(space,
                              style: const TextStyle(
                                  color: AppTheme.frameIcon, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
                  children: [
                    for (var i = 0; i < sections.length; i++) ...[
                      _SidebarEntry(
                        icon: sections[i].icon,
                        label: sections[i].label,
                        selected: nav.tab == i &&
                            (candidate
                                ? nav.openItem?.id != accountItem.id &&
                                    nav.openItem?.id != assistantItem.id
                                : nav.openItem == null),
                        onTap: () => nav.selectSection(i),
                      ),
                      if (!candidate)
                        for (final item in sections[i].items)
                          _SidebarEntry(
                            icon: item.icon,
                            label: item.label,
                            nested: true,
                            selected: nav.openItem?.id == item.id,
                            onTap: () => nav.open(item, section: i),
                          ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.onFillFaint),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  children: [
                    _SidebarEntry(
                      icon: AppTheme.isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      label: AppTheme.isDark ? 'Mode clair' : 'Mode sombre',
                      onTap: ThemeController.instance.toggle,
                    ),
                    if (!candidate)
                      _SidebarEntry(
                        icon: Icons.logout,
                        label: 'Quitter l\'espace',
                        onTap: () {
                          final page = nav.navigatorKey.currentContext;
                          if (page != null) confirmLeaveSpace(page, state);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarEntry extends StatefulWidget {
  const _SidebarEntry({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.nested = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final bool nested;

  @override
  State<_SidebarEntry> createState() => _SidebarEntryState();
}

class _SidebarEntryState extends State<_SidebarEntry> {
  /// Contour affiché seulement si l'on arrive ici au clavier. Quand la fenêtre
  /// redevient active, le navigateur place le focus sur la première entrée :
  /// elle ne doit pas paraître sélectionnée.
  bool _ring = false;

  void _onFocus(bool focused) {
    final ring = focused &&
        HardwareKeyboard.instance.logicalKeysPressed
            .any(_navigationKeys.contains);
    if (ring != _ring) setState(() => _ring = ring);
  }

  static final _navigationKeys = {
    LogicalKeyboardKey.tab,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Semantics(
          button: true,
          selected: widget.selected,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            focusColor: Colors.transparent,
            onFocusChange: _onFocus,
            hoverColor: AppTheme.onFill.withValues(alpha: 0.08),
            onTap: widget.onTap,
            child: Ink(
              padding: EdgeInsets.fromLTRB(widget.nested ? 20 : 10, 7, 8, 7),
              decoration: BoxDecoration(
                color: widget.selected ? AppTheme.fill : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  width: 2,
                  color: _ring ? AppTheme.frameAccent : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(widget.icon,
                      size: widget.nested ? 18 : 20,
                      color: widget.selected
                          ? AppTheme.onFill
                          : AppTheme.frameIcon),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: widget.nested ? 13 : 14,
                        fontWeight: widget.nested && !widget.selected
                            ? FontWeight.w500
                            : FontWeight.w700,
                        color: widget.selected || !widget.nested
                            ? AppTheme.onFill
                            : AppTheme.frameText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
