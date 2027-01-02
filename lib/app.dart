import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'navigation/shell_nav.dart';
import 'screens/admin_home_screen.dart';
import 'screens/discover_screen.dart';
import 'screens/formateur_home_screen.dart';
import 'screens/main_scaffold.dart';
import 'screens/startup_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/app_shell.dart';
import 'widgets/space_bar.dart';

class PoliceConcoursApp extends StatefulWidget {
  const PoliceConcoursApp({super.key});

  @override
  State<PoliceConcoursApp> createState() => _PoliceConcoursAppState();
}

class _PoliceConcoursAppState extends State<PoliceConcoursApp>
    with WidgetsBindingObserver {
  final _popups = PopupObserver();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ThemeController.instance.addListener(_applyTheme);
  }

  @override
  void dispose() {
    ThemeController.instance.removeListener(_applyTheme);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(context.read<AppState>().syncContents());
    }
  }

  @override
  void didChangePlatformBrightness() => ThemeController.instance.refresh();

  /// Les écrans lisent leurs couleurs dans [AppTheme] : il faut donc tous les
  /// reconstruire au changement de mode. Leur état est conservé.
  void _applyTheme() {
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    setState(() {});
    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PRECO-POL',
      debugShowCheckedModeBanner: false,
      navigatorKey: ShellNav.instance.navigatorKey,
      navigatorObservers: [_popups],
      theme: AppTheme.theme,
      themeAnimationDuration: Duration.zero,
      // Le menu est au-dessus des pages : ses bulles ont leur propre calque.
      builder: (context, child) =>
          Overlay.wrap(child: SpaceBar(child: AppShell(child: child!))),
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
      return const StartupScreen();
    }

    if (state.atEntrance) return const DiscoverScreen();
    if (state.isAdmin) return const AdminHomeScreen();
    if (state.isFormateur) return const FormateurHomeScreen();
    if (!state.hasProfile) return const DiscoverScreen();

    return const MainScaffold();
  }
}
