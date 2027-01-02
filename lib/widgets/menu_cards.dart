import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/leave_space.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import 'app_shell.dart';
import 'card_rows.dart';

/// Le menu d'un espace en petites cartes cliquables. À la souris, l'information
/// d'une carte s'affiche au survol ; au doigt, elle est écrite dessus.
class MenuCards extends StatelessWidget {
  const MenuCards({super.key, required this.role, this.groups, this.onOpen});

  final UserRole role;

  /// Remplace le menu de l'espace.
  final List<MenuGroup>? groups;

  /// Appelé avant d'ouvrir une carte, pour fermer le panneau du téléphone.
  final VoidCallback? onOpen;

  static bool _written(BuildContext context) =>
      MediaQuery.sizeOf(context).width < AppShell.breakpoint ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final groups = this.groups ?? menuFor(role);
    final written = _written(context);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final longest = groups.fold(
          0, (n, group) => group.cards.length > n ? group.cards.length : n);
      // Sur un grand écran, le groupe le plus long tient sur une ligne.
      final columns = width >= 900
          ? (this.groups == null ? longest.clamp(6, 8) : longest)
          : width >= 600
              ? 3
              : width / MediaQuery.textScalerOf(context).scale(1) < 250
                  ? 1
                  : 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (g, group) in groups.indexed) ...[
            if (g > 0) const SizedBox(height: 18),
            if (group.title != null) ...[
              Semantics(
                header: true,
                child: Text(group.title!,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.muted)),
              ),
              const SizedBox(height: 9),
            ],
            _grid(group.cards, columns, written),
          ],
        ],
      );
    });
  }

  Widget _grid(List<MenuCard> cards, int columns, bool written) => CardRows(
        columns: columns,
        gap: columns > 3 ? 12 : 10,
        children: [
          for (final card in cards)
            _Card(
                card: card,
                written: written,
                tall: columns > 3,
                onOpen: onOpen),
        ],
      );
}

/// Toutes les cartes en trois colonnes serrées, sous le contenu d'un accueil.
class MenuTiles extends StatelessWidget {
  const MenuTiles({super.key, required this.role, required this.title});

  final UserRole role;
  final String title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.muted)),
            ),
            const SizedBox(height: 9),
            CardRows(
              columns: constraints.maxWidth >= 600
                  ? 5
                  : constraints.maxWidth /
                              MediaQuery.textScalerOf(context).scale(1) <
                          250
                      ? 2
                      : 3,
              gap: 10,
              children: [
                for (final group in menuFor(role))
                  for (final card in group.cards)
                    _Card(card: card, written: false, tall: true, short: true),
              ],
            ),
          ],
        ),
      );
}

/// L'information d'une carte : celle du moment, sinon sa description.
Widget _withFact(
        MenuCard card, Widget Function(String text, int pending) builder) =>
    ValueListenableBuilder(
      valueListenable: ShellNav.instance.facts,
      builder: (context, facts, _) => builder(
          facts[card.id]?.text ?? card.subtitle, facts[card.id]?.pending ?? 0),
    );

String _spoken(MenuCard card, int pending) => [
      card.label,
      if (card.note != null) card.note!,
      if (pending > 0) '$pending en attente',
    ].join(', ');

Widget _bubble(
        {required MenuCard card,
        required String text,
        required double below,
        required Widget child}) =>
    Tooltip(
      richMessage: TextSpan(children: [
        TextSpan(
            text: '${card.label}\n',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: text),
      ]),
      excludeFromSemantics: true,
      preferBelow: true,
      verticalOffset: below,
      constraints: const BoxConstraints(maxWidth: 250),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.frame,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.focus),
      ),
      textStyle: const TextStyle(
          color: AppTheme.onFill,
          fontSize: 13.5,
          letterSpacing: 0,
          height: 1.4),
      child: child,
    );

/// Survol et focus d'une zone cliquable.
///
/// Le contour du focus n'apparaît que si l'on arrive au clavier : quand la
/// fenêtre redevient active, le navigateur place le focus sur la première
/// entrée, qui ne doit pas paraître choisie.
class _Touch extends StatefulWidget {
  const _Touch({
    required this.onTap,
    required this.radius,
    required this.builder,
  });

  final VoidCallback onTap;
  final double radius;
  final Widget Function(bool hover, bool focus) builder;

  @override
  State<_Touch> createState() => _TouchState();
}

class _TouchState extends State<_Touch> {
  bool _hover = false;
  bool _focus = false;

  static final _keys = {
    LogicalKeyboardKey.tab,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  void _onFocus(bool focused) {
    final focus = focused &&
        HardwareKeyboard.instance.logicalKeysPressed.any(_keys.contains);
    if (focus != _focus) setState(() => _focus = focus);
  }

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.radius),
          focusColor: Colors.transparent,
          hoverColor: Colors.transparent,
          onFocusChange: _onFocus,
          onHover: (hover) => setState(() => _hover = hover),
          onTap: widget.onTap,
          child: widget.builder(_hover, _focus),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.card,
    required this.written,
    required this.tall,
    this.short = false,
    this.onOpen,
  });

  final MenuCard card;
  final bool written;

  /// L'icône au-dessus du nom, sinon à sa gauche.
  final bool tall;

  /// Le nom court, dans une petite case.
  final bool short;
  final VoidCallback? onOpen;

  void _open() {
    onOpen?.call();
    card.open();
  }

  @override
  Widget build(BuildContext context) => _withFact(card, (text, pending) {
        final child = Semantics(
          button: true,
          label: _spoken(card, pending),
          hint: text,
          excludeSemantics: true,
          onTap: _open,
          child: _Touch(
            radius: 16,
            onTap: _open,
            builder: (hover, focus) => _face(text, pending, hover, focus),
          ),
        );
        return written
            ? child
            : _bubble(card: card, text: text, below: 56, child: child);
      });

  Widget _face(String text, int pending, bool hover, bool focus) {
    final lit = hover || focus;
    final icon = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: tall ? 46 : 38,
      height: tall ? 46 : 38,
      decoration: BoxDecoration(
        color: lit ? AppTheme.fill : AppTheme.tint,
        borderRadius: BorderRadius.circular(tall ? 14 : 12),
      ),
      child: Icon(card.icon,
          size: tall ? 24 : 21, color: lit ? AppTheme.onFill : AppTheme.accent),
    );
    final align = tall ? TextAlign.center : TextAlign.start;
    final name = Text(short ? card.shortLabel : card.label,
        textAlign: align,
        style: TextStyle(
            fontSize: short ? 12.5 : 14,
            letterSpacing: 0,
            height: 1.25,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink));
    final detail = Text(text,
        textAlign: align,
        style: TextStyle(
            fontSize: 12.5,
            letterSpacing: 0,
            height: 1.3,
            color: AppTheme.muted));
    final note = card.note == null
        ? null
        : Text(card.note!,
            textAlign: align,
            style: TextStyle(
                fontSize: 12.5,
                letterSpacing: 0,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: AppTheme.accent));
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      transform: Matrix4.translationValues(0, hover ? -3 : 0, 0),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            width: focus ? 2 : 1,
            color: lit ? AppTheme.focus : AppTheme.border),
        boxShadow: [
          if (hover)
            BoxShadow(
                color: AppTheme.frame.withValues(alpha: .16),
                blurRadius: 24,
                offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: tall
                ? const EdgeInsets.fromLTRB(8, 14, 8, 12)
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: tall
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        icon,
                        const SizedBox(height: 8),
                        name,
                        if (note != null) ...[const SizedBox(height: 2), note],
                        if (written) ...[const SizedBox(height: 2), detail],
                      ],
                    ),
                  )
                : Row(
                    children: [
                      icon,
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            name,
                            if (note != null) note,
                            if (written) detail,
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          if (card.locked)
            Positioned(
                top: 9,
                right: 10,
                child:
                    Icon(Icons.lock_outline, size: 16, color: AppTheme.muted)),
          if (pending > 0) Positioned(top: 8, right: 9, child: _Badge(pending)),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(
            color: AppTheme.fill, borderRadius: BorderRadius.circular(99)),
        child: Text(count > 99 ? '99+' : '$count',
            textScaler: TextScaler.noScaling,
            style: const TextStyle(
                color: AppTheme.onFill,
                fontSize: 11.5,
                fontWeight: FontWeight.w700)),
      );
}

/// La carte de la page affichée, ou aucune pour le profil et l'assistant.
String? _current(UserRole role) {
  final nav = ShellNav.instance;
  final open = nav.openItem?.id;
  if (open == accountItem.id ||
      open == trainerProfileItem.id ||
      nav.openItem == assistantItem) {
    return null;
  }
  if (open != null && menuCard(role, open)?.item != null) return open;
  return sectionsFor(role)[nav.tab].id;
}

/// Sur ordinateur, le menu en haut des pages autres que l'accueil.
class MenuStrip extends StatelessWidget {
  const MenuStrip({super.key, required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final cards = [
      homeCard,
      for (final group in menuFor(role)) ...group.cards,
    ];
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Material(
        color: AppTheme.frame,
        child: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final entry = ((width - 24) / cards.length).clamp(56.0, 92.0);
          // Le nom de la plateforme, s'il reste de la place à gauche.
          final brand = (width - entry * cards.length) / 2 > 140;
          return SizedBox(
            height: 60,
            child: Stack(
              children: [
                if (brand)
                  const Positioned(
                    left: 16,
                    top: 0,
                    bottom: 0,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('PRECO-POL',
                          style: TextStyle(
                              color: AppTheme.onFill,
                              fontSize: 17,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final card in cards)
                      SizedBox(
                        width: entry,
                        child: _Entry(
                            card: card, selected: card.id == _current(role)),
                      ),
                  ],
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Une icône et son nom, sur le cadre sombre.
class _Entry extends StatelessWidget {
  const _Entry({required this.card, required this.selected});

  final MenuCard card;
  final bool selected;

  @override
  Widget build(BuildContext context) => _withFact(
        card,
        (text, pending) => _bubble(
          card: card,
          text: text,
          below: 32,
          child: Semantics(
            button: true,
            selected: selected,
            label: _spoken(card, pending),
            excludeSemantics: true,
            onTap: card.open,
            child: _Touch(
              radius: 12,
              onTap: card.open,
              builder: (hover, focus) {
                final color = selected
                    ? AppTheme.frame
                    : hover
                        ? AppTheme.onFill
                        : AppTheme.frameText;
                return Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.frameAccent
                        : hover
                            ? AppTheme.frameEnd
                            : null,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        width: 2,
                        color: focus ? AppTheme.onFill : Colors.transparent),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(card.icon, size: 21, color: color),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(card.shortLabel,
                                style: TextStyle(
                                    color: color,
                                    fontSize: 12,
                                    letterSpacing: 0,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500)),
                          ),
                        ],
                      ),
                      if (pending > 0)
                        Positioned(top: 0, right: 2, child: _Badge(pending)),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
}

/// Sur téléphone, les rubriques principales en bas, et « Menu » pour toutes les
/// cartes.
class PhoneBar extends StatelessWidget {
  const PhoneBar({super.key, required this.role});

  final UserRole role;

  Future<void> _showAll() async {
    final context = ShellNav.instance.navigatorKey.currentContext;
    if (context == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      showDragHandle: true,
      builder: (context) => _AllCards(role: role),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = _current(role);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Material(
        color: AppTheme.frame,
        shape: const Border(top: BorderSide(color: AppTheme.frameAccent)),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              children: [
                for (final card in [homeCard, ...phoneBarFor(role)])
                  Expanded(
                    child: _withFact(
                      card,
                      (_, pending) => _button(
                          card.icon, card.shortLabel, card.open,
                          spoken: _spoken(card, pending),
                          selected: card.id == current,
                          pending: pending),
                    ),
                  ),
                Expanded(
                    child: _button(Icons.grid_view_outlined, 'Menu', _showAll,
                        spoken: 'Menu, toutes les rubriques')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(IconData icon, String label, VoidCallback onTap,
      {required String spoken, bool selected = false, int pending = 0}) {
    final color = selected ? AppTheme.frameAccent : AppTheme.frameText;
    return Semantics(
      button: true,
      selected: selected,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 23, color: color),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        style: TextStyle(
                            color: color,
                            fontSize: 12,
                            letterSpacing: 0,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w400)),
                  ),
                ),
              ],
            ),
            if (pending > 0)
              Positioned(top: 4, right: 10, child: _Badge(pending)),
          ],
        ),
      ),
    );
  }
}

class _AllCards extends StatelessWidget {
  const _AllCards({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Toutes les rubriques',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.ink)),
                    ),
                    IconButton(
                      tooltip: 'Fermer',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                MenuCards(role: role, onOpen: () => Navigator.pop(context)),
                if (role != UserRole.candidat) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          ThemeController.instance.toggle();
                        },
                        icon: Icon(AppTheme.isDark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined),
                        label: Text(
                            AppTheme.isDark ? 'Mode clair' : 'Mode sombre'),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          final state = context.read<AppState>();
                          final page =
                              ShellNav.instance.navigatorKey.currentContext!;
                          Navigator.pop(context);
                          confirmLeaveSpace(page, state);
                        },
                        icon: const Icon(Icons.logout),
                        label: const Text('Quitter l\'espace'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}
