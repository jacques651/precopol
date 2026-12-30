import '../../models/knowledge_taxonomy.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gestion persistante des rubriques de la banque de connaissances.
///
/// Les rubriques sont stockées localement afin qu'elles restent disponibles
/// après fermeture et redémarrage de l'application.
class KnowledgeCategoryRepository {
  static const String _storageKey = 'knowledge_rubriques';

  /// Rubriques proposées lors de la première installation.
  static const List<String> defaultRubriques = kKnowledgeTaxonomyLeaves;

  Future<List<String>> getAll() async {
    final prefs = await SharedPreferences.getInstance();

    final saved = prefs.getStringList(_storageKey);

    if (saved == null || saved.isEmpty) {
      await prefs.setStringList(_storageKey, defaultRubriques);
      return List<String>.from(defaultRubriques);
    }

    return _normalize(saved);
  }

  Future<void> saveAll(List<String> rubriques) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_storageKey, _normalize(rubriques));
  }

  Future<bool> add(String rubrique) async {
    final name = _clean(rubrique);

    if (name.isEmpty) return false;

    final rubriques = await getAll();

    final exists = rubriques.any(
      (r) => r.toLowerCase() == name.toLowerCase(),
    );

    if (exists) return false;

    rubriques.add(name);
    await saveAll(rubriques);

    return true;
  }

  Future<bool> rename(String oldName, String newName) async {
    final name = _clean(newName);

    if (name.isEmpty) return false;

    final rubriques = await getAll();

    final index = rubriques.indexWhere(
      (r) => r.toLowerCase() == oldName.toLowerCase(),
    );

    if (index == -1) return false;

    final duplicate = rubriques.any(
      (r) =>
          r.toLowerCase() == name.toLowerCase() &&
          r.toLowerCase() != oldName.toLowerCase(),
    );

    if (duplicate) return false;

    rubriques[index] = name;

    await saveAll(rubriques);

    return true;
  }

  Future<bool> delete(String rubrique) async {
    final rubriques = await getAll();

    final initialLength = rubriques.length;

    rubriques.removeWhere(
      (r) => r.toLowerCase() == rubrique.toLowerCase(),
    );

    if (rubriques.length == initialLength) {
      return false;
    }

    // On évite de laisser l'application sans aucune rubrique.
    if (rubriques.isEmpty) {
      rubriques.add('Général');
    }

    await saveAll(rubriques);

    return true;
  }

  String _clean(String value) {
    return value.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  List<String> _normalize(List<String> values) {
    final result = <String>[];

    for (final value in values) {
      final clean = _clean(value);

      if (clean.isEmpty) continue;

      final exists = result.any(
        (r) => r.toLowerCase() == clean.toLowerCase(),
      );

      if (!exists) {
        result.add(clean);
      }
    }

    if (result.isEmpty) {
      result.add('Général');
    }

    return result;
  }
}
