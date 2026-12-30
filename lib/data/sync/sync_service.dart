import '../connectivity_service.dart';
import 'sync_status.dart';

/// Service de synchronisation (INTERFACE — prête à brancher un serveur).
///
/// Aujourd'hui : aucun backend → on fournit une implémentation « no-op »
/// (NoopSyncService) pour que l'app compile et que l'UI puisse afficher un
/// état. Quand le serveur sera disponible, implémenter RemoteSyncService en
/// respectant ce contrat, sans toucher au reste de l'application.
///
/// La synchronisation doit être BIDIRECTIONNELLE :
///   local → serveur (progression, réponses, participants…) ;
///   serveur → local (nouveau contenu, mises à jour).
abstract class SyncService {
  Future<SyncStatus> status();

  /// Pousse les changements locaux puis récupère les mises à jour.
  Future<SyncStatus> syncNow();
}

/// Implémentation neutre par défaut : ne synchronise rien.
/// L'application fonctionne à 100 % en local ; la synchro viendra plus tard.
class NoopSyncService implements SyncService {
  final ConnectivityService _connectivity;

  const NoopSyncService({
    ConnectivityService connectivity = const ConnectivityService(),
  }) : _connectivity = connectivity;

  @override
  Future<SyncStatus> status() async {
    final online = await _connectivity.isOnline();
    return SyncStatus(
      state: online ? SyncState.idle : SyncState.offline,
      message: online
          ? 'Synchronisation non configurée (mode local).'
          : 'Hors ligne · utilisation locale.',
    );
  }

  @override
  Future<SyncStatus> syncNow() async {
    // Aucun serveur : on ne fait rien, mais on ne casse rien non plus.
    return status();
  }
}
