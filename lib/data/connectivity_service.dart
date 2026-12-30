import 'dart:io';
import '../utils/app_logger.dart';

/// Connectivité — dimension INDÉPENDANTE du rôle et de la formation.
///
/// Sans dépendance externe : simple sonde réseau (résolution DNS courte).
/// Sert aux indicateurs d'UI (« hors ligne ») et, plus tard, au SyncService.
/// L'assistant IA, lui, n'a pas besoin d'attendre cette sonde : il tente le
/// distant et bascule en local en cas d'échec (voir ResilientAiService).
class ConnectivityService {
  const ConnectivityService();

  /// true si un accès Internet semble disponible.
  Future<bool> isOnline({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    try {
      final result =
          await InternetAddress.lookup('one.one.one.one').timeout(timeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (error, stackTrace) {
      logRecoverableError('connectivity_service', error, stackTrace);
      return false;
    }
  }
}
