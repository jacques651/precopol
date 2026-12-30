/// Contrat d'accès aux données à synchroniser (INTERFACE — non branchée).
///
/// Implémentation future : marquer chaque ligne modifiée hors ligne
/// (colonne `synced`/`updated_at`), les remonter au serveur, puis les
/// marquer comme synchronisées ; et intégrer les mises à jour descendantes.
abstract class SyncRepository {
  /// Éléments locaux créés/modifiés hors ligne, pas encore envoyés.
  Future<List<Map<String, Object?>>> pendingChanges();

  /// Marque des éléments comme synchronisés (après confirmation serveur).
  Future<void> markSynced(List<String> ids);

  /// Intègre une charge descendante (paquet de contenu ou deltas serveur).
  Future<void> applyRemote(List<Map<String, Object?>> rows);
}
