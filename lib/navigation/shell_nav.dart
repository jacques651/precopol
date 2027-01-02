import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/enums.dart';

/// Une fonction de l'application, présente à un seul endroit du menu.
class NavItem {
  const NavItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.builder,
    this.shortLabel,
  });

  final String id;
  final IconData icon;
  final String label;
  final String subtitle;
  final WidgetBuilder builder;

  /// Nom court pour la bande d'icônes.
  final String? shortLabel;

  Widget build(BuildContext context) => builder(context);
}

/// Une page permanente de l'espace, gardée en mémoire.
class NavSection {
  const NavSection({
    required this.id,
    required this.icon,
    required this.label,
    required this.subtitle,
    this.items = const <NavItem>[],
  });

  final String id;
  final IconData icon;
  final String label;

  final String subtitle;

  /// Fonctions proposées dans la page elle-même.
  final List<NavItem> items;
}

/// Une carte du menu : elle mène à une page permanente ou ouvre une fonction.
class MenuCard {
  MenuCard.page(this.section, NavSection page)
      : id = page.id,
        icon = page.icon,
        label = page.label,
        shortLabel = page.label,
        subtitle = page.subtitle,
        note = null,
        locked = false,
        item = null;

  MenuCard.tool(NavItem this.item, {this.note, this.locked = false})
      : section = 0,
        id = item.id,
        icon = item.icon,
        label = item.label,
        shortLabel = item.shortLabel ?? item.label,
        subtitle = item.subtitle;

  final String id;
  final IconData icon;
  final String label;
  final String shortLabel;
  final String subtitle;

  /// Écrit sous le nom, même à la souris : un nombre de contenus.
  final String? note;

  /// Montre un cadenas : réservé aux abonnés Premium.
  final bool locked;

  /// Fermer une fonction ouverte par une carte ramène à l'accueil.
  final int section;
  final NavItem? item;

  Future<void> open() => item == null
      ? ShellNav.instance.selectSection(section)
      : ShellNav.instance.open(item!, section: section);
}

class MenuGroup {
  const MenuGroup(this.title, this.cards);

  final String? title;
  final List<MenuCard> cards;
}

/// Ce que l'accueil sait d'une carte : une information à jour, et le nombre
/// d'éléments qui attendent une réponse.
class MenuFact {
  const MenuFact({this.text, this.pending = 0});

  final String? text;
  final int pending;
}

/// Position dans le menu, partagée entre les cartes, la bande et le téléphone.
class ShellNav extends ChangeNotifier {
  ShellNav._();
  static final ShellNav instance = ShellNav._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  UserRole? _role;
  int _tab = 0;
  NavItem? _openItem;
  int _token = 0;
  int _exercises = 0;

  int get tab => _tab;

  /// Fonction ouverte par-dessus la rubrique, s'il y en a une.
  NavItem? get openItem => _openItem;

  /// Revient à la première rubrique quand on change d'espace ou de compte.
  /// Appelé pendant la construction : ne notifie pas.
  void syncRole(UserRole? role) {
    if (_role == role) return;
    _role = role;
    _tab = 0;
    _openItem = null;
    _token++;
    _later(() => facts.value = const {});
  }

  /// Informations des cartes, par nom technique.
  final ValueNotifier<Map<String, MenuFact>> facts =
      ValueNotifier<Map<String, MenuFact>>(const {});

  void _later(VoidCallback apply) {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      apply();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    }
  }

  void beginExercise() {
    _exercises++;
    _updateFocused();
  }

  void endExercise() {
    _exercises--;
    _updateFocused();
  }

  /// Vrai pendant une épreuve ou quand une fenêtre est ouverte : les boutons
  /// « Assistant » et « Mon profil » sont alors masqués.
  final ValueNotifier<bool> focused = ValueNotifier<bool>(false);
  int _popups = 0;

  /// Vrai quand une page est ouverte par-dessus la rubrique.
  final ValueNotifier<bool> covered = ValueNotifier<bool>(false);

  void _updateCovered(bool value) => _later(() => covered.value = value);

  /// Vrai pendant une épreuve : la barre du téléphone lui laisse la place.
  final ValueNotifier<bool> exercising = ValueNotifier<bool>(false);

  void _updateFocused() {
    void apply() {
      focused.value = _exercises > 0 || _popups > 0;
      exercising.value = _exercises > 0;
    }

    final binding = SchedulerBinding.instance;
    // Une épreuve commence et se termine pendant la construction de l'écran.
    if (binding.schedulerPhase == SchedulerPhase.idle ||
        binding.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      apply();
    } else {
      binding.addPostFrameCallback((_) => apply());
    }
  }

  Future<void> selectSection(int index) async {
    if (!await _leaveCurrent()) return;
    _token++;
    _tab = index;
    _openItem = null;
    notifyListeners();
  }

  Future<void> open(NavItem item, {required int section}) async {
    if (!await _leaveCurrent()) return;
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;
    final token = ++_token;
    _tab = section;
    _openItem = item;
    notifyListeners();
    await navigator.push(MaterialPageRoute<void>(builder: item.build));
    if (token == _token) _openItem = null;
    // Même remplacée, la page fermée peut avoir changé des données affichées.
    notifyListeners();
  }

  /// Faux si la personne préfère rester sur son épreuve.
  Future<bool> closePages() => _leaveCurrent();

  /// Ferme les pages ouvertes. Demande d'abord confirmation si une épreuve
  /// est en cours, car ses réponses seraient perdues.
  Future<bool> _leaveCurrent() async {
    final navigator = navigatorKey.currentState;
    if (navigator == null) return true;
    if (_exercises > 0) {
      final leave = await showDialog<bool>(
        context: navigator.context,
        builder: (context) => AlertDialog(
          title: const Text('Quitter l\'épreuve en cours ?'),
          content: const Text('Vos réponses non terminées seront perdues.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continuer l\'épreuve'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Quitter'),
            ),
          ],
        ),
      );
      if (leave != true) return false;
    }
    navigator.popUntil((route) => route.isFirst);
    return true;
  }
}

/// Suit l'ouverture des pages, fenêtres, menus et panneaux.
class PopupObserver extends NavigatorObserver {
  final _pages = <Route<dynamic>>{};

  void _change(Route<dynamic>? route, int by) {
    if (route is PageRoute) {
      by > 0 ? _pages.add(route) : _pages.remove(route);
      ShellNav.instance._updateCovered(_pages.length > 1);
    }
    if (route is! PopupRoute) return;
    ShellNav.instance
      .._popups += by
      .._updateFocused();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, -1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _change(route, -1);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _change(oldRoute, -1);
    _change(newRoute, 1);
  }
}

/// À ajouter à l'état d'un écran d'épreuve : le menu demandera confirmation
/// avant de le quitter.
mixin ExerciseInProgress<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    ShellNav.instance.beginExercise();
  }

  @override
  void dispose() {
    ShellNav.instance.endExercise();
    super.dispose();
  }
}
