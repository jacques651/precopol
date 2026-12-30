import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/leave_space.dart';
import '../navigation/shell_nav.dart';
import '../screens/outils_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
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

/// Mon compte du candidat, ouvert depuis le menu ou l'accueil.
final NavItem accountItem = NavItem(
  id: 'compte',
  icon: Icons.account_circle_outlined,
  label: 'Mon compte',
  subtitle: 'Assistant, Premium, aide et réglages',
  builder: (_) => const OutilsScreen(),
);

/// Cadre commun : à partir de 960 px de large, un menu latéral reste visible
/// à gauche de toutes les pages.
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
        (state.isAdmin || state.isFormateur || state.hasProfile);
    ShellNav.instance.syncRole(signedIn ? role : null);
    final wide = signedIn && media.size.width >= breakpoint;

    return ShellScope(
      hasSidebar: wide,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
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
                data: wide
                    ? media.copyWith(
                        size: Size(
                            media.size.width - sidebarWidth, media.size.height))
                    : media,
                child: Column(
                  children: [
                    Expanded(child: child),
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

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.role, required this.state});

  final UserRole role;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    final sections = sectionsFor(role);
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
                          const Text('PRECO-PN',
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
                        selected: nav.tab == i && nav.openItem == null,
                        onTap: () => nav.selectSection(i),
                      ),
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
                    if (role == UserRole.candidat)
                      _SidebarEntry(
                        icon: accountItem.icon,
                        label: accountItem.label,
                        selected: nav.openItem?.id == accountItem.id,
                        onTap: () => nav.open(accountItem, section: 0),
                      ),
                    _SidebarEntry(
                      icon: AppTheme.isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      label: AppTheme.isDark ? 'Mode clair' : 'Mode sombre',
                      onTap: ThemeController.instance.toggle,
                    ),
                    if (role != UserRole.candidat)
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
