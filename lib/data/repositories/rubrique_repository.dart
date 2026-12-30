import '../../utils/app_logger.dart';
import '../repositories/knowledge_repository.dart';
import '../../models/knowledge_entry.dart';

/// Repository des rubriques de la banque de connaissances.
///
/// Les rubriques sont enregistrées comme des entrées techniques dans la
/// banque de connaissances. Cela permet de conserver les rubriques sans
/// modifier immédiatement la structure de la base existante.
class RubriqueRepository {
  RubriqueRepository({KnowledgeRepository? knowledgeRepository})
      : _knowledgeRepository = knowledgeRepository ?? KnowledgeRepository();

  final KnowledgeRepository _knowledgeRepository;

  /// Marqueur utilisé pour identifier les entrées techniques.
  static const String _marker = '__RUBRIQUE__';

  /// Retourne les rubriques par défaut.
  static const List<String> defaultRubriques = [
    'Procédure pénale',
    'Droit pénal',
    'Droit administratif',
    'Culture générale',
    'Institutions du Burkina Faso',
    'Actualité',
  ];

  /// Charge toutes les rubriques.
  Future<List<String>> all() async {
    final result = <String>{...defaultRubriques};

    try {
      final entries = await _knowledgeRepository.search(
        rubrique: _marker,
      );

      for (final entry in entries) {
        final rubrique = entry.title.trim();

        if (rubrique.isNotEmpty) {
          result.add(rubrique);
        }
      }
    } catch (error, stackTrace) {
      logRecoverableError('rubrique_repository', error, stackTrace);
      // En cas de problème de lecture, on conserve au moins les rubriques
      // par défaut.
    }

    final list = result.toList();
    list.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return list;
  }

  /// Vérifie si une rubrique existe.
  Future<bool> exists(String name) async {
    final normalized = name.trim().toLowerCase();

    if (normalized.isEmpty) return false;

    final rubriques = await all();

    return rubriques.any(
      (r) => r.trim().toLowerCase() == normalized,
    );
  }

  /// Crée une nouvelle rubrique.
  Future<void> add(String name) async {
    final rubrique = name.trim();

    if (rubrique.isEmpty) {
      throw Exception('Le nom de la rubrique est obligatoire.');
    }

    if (await exists(rubrique)) {
      throw Exception('Cette rubrique existe déjà.');
    }

    final entry = KnowledgeEntry(
      rubrique: _marker,
      title: rubrique,
      content: 'Rubrique de classement',
      sourceRef: null,
      filePath: null,
      fileName: null,
    );

    await _knowledgeRepository.add(entry);
  }

  /// Supprime une rubrique personnalisée.
  ///
  /// Les rubriques par défaut ne sont pas supprimées.
  Future<void> delete(String name) async {
    final rubrique = name.trim();

    if (defaultRubriques.any(
      (r) => r.toLowerCase() == rubrique.toLowerCase(),
    )) {
      throw Exception(
        'Les rubriques par défaut ne peuvent pas être supprimées.',
      );
    }

    final entries = await _knowledgeRepository.search(
      rubrique: _marker,
    );

    for (final entry in entries) {
      if (entry.title.trim().toLowerCase() == rubrique.toLowerCase() &&
          entry.id != null) {
        await _knowledgeRepository.delete(entry.id!);
      }
    }
  }
}
