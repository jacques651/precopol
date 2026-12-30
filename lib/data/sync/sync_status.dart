/// État de la synchronisation — dimension indépendante du rôle/formation.
enum SyncState {
  idle, // rien en cours
  offline, // pas de connexion
  syncing, // synchronisation en cours
  success, // dernière synchro OK
  error, // dernière synchro en échec
}

class SyncStatus {
  final SyncState state;
  final DateTime? lastSyncedAt;
  final int pendingUpload; // éléments locaux à envoyer
  final int pendingDownload; // mises à jour à télécharger
  final String? message;

  const SyncStatus({
    this.state = SyncState.idle,
    this.lastSyncedAt,
    this.pendingUpload = 0,
    this.pendingDownload = 0,
    this.message,
  });

  SyncStatus copyWith({
    SyncState? state,
    DateTime? lastSyncedAt,
    int? pendingUpload,
    int? pendingDownload,
    String? message,
  }) =>
      SyncStatus(
        state: state ?? this.state,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        pendingUpload: pendingUpload ?? this.pendingUpload,
        pendingDownload: pendingDownload ?? this.pendingDownload,
        message: message ?? this.message,
      );
}
