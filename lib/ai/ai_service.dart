/// Couche d'abstraction de l'assistant IA (offline-first).
///
/// Trois dimensions INDÉPENDANTES dans l'application :
///   - RÔLE          : candidat / formateur / administrateur
///   - FORMATION     : aucun / demande / actif / …
///   - CONNECTIVITÉ  : online / offline   ← gérée ici + ConnectivityService
///
/// L'assistant ne doit JAMAIS être bloqué par l'absence d'Internet :
///   - en ligne (et modèle configuré)  → IA distante (raisonnement enrichi) ;
///   - hors ligne / non configuré      → IA locale (extraction de la banque).
library;

/// Résultat d'une requête à l'assistant.
class AiAnswer {
  final String text;
  final List<String> sources;

  /// true si la réponse vient de l'IA distante, false si du moteur local.
  final bool usedRemote;

  /// Pourquoi l'IA en ligne n'a pas répondu, par exemple la limite du jour.
  final String? notice;

  const AiAnswer(
    this.text, {
    this.sources = const [],
    this.usedRemote = false,
    this.notice,
  });
}

/// Contrat commun à tous les moteurs (local ou distant).
///
/// Le contexte RAG (extraits de la banque locale) est construit en amont par
/// l'appelant, puis passé ici. Ainsi la recherche documentaire reste toujours
/// locale, même quand le raisonnement est délégué à une IA distante.
abstract class AiService {
  Future<AiAnswer> ask({
    required String question,
    required String context,
    List<String> sources = const [],
    String? imageDataUrl,
  });
}
