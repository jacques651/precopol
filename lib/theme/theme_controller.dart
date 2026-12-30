import 'package:flutter/material.dart';

import '../data/repositories/settings_repository.dart';
import '../utils/app_logger.dart';
import 'app_theme.dart';

/// Choix du mode d'affichage : automatique, clair ou sombre.
///
/// Sans choix enregistré, l'application suit le réglage de l'appareil.
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  static const String _key = 'theme_mode';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  Future<void> load() async {
    try {
      final stored = await SettingsRepository().get(_key);
      _mode = ThemeMode.values
          .firstWhere((m) => m.name == stored, orElse: () => ThemeMode.system);
    } catch (error, stackTrace) {
      logRecoverableError('theme_controller', error, stackTrace);
    }
    refresh();
  }

  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    refresh();
    try {
      await SettingsRepository().set(_key, mode.name);
    } catch (error, stackTrace) {
      logRecoverableError('theme_controller', error, stackTrace);
    }
  }

  void toggle() => setMode(AppTheme.isDark ? ThemeMode.light : ThemeMode.dark);

  /// Recalcule le mode actif, par exemple si l'appareil change de réglage.
  void refresh() {
    AppTheme.isDark = switch (_mode) {
      ThemeMode.light => false,
      ThemeMode.dark => true,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
    notifyListeners();
  }
}
