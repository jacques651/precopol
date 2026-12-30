import '../data/repositories/settings_repository.dart';
import 'ai_service.dart';
import 'local_ai_service.dart';
import 'remote_ai_service.dart';
import '../utils/app_logger.dart';

/// Assistant IA offline-first : choisit automatiquement le meilleur moteur.
///
///   Internet + modèle configuré + joignable → IA distante (raisonnement) ;
///   sinon / échec réseau                     → IA locale (banque SQLite).
///
/// La décision ne bloque jamais : on tente le distant et, à la moindre erreur
/// (hors ligne, timeout, non configuré), on bascule sur le moteur local.
class ResilientAiService implements AiService {
  final SettingsRepository settings;

  const ResilientAiService({required this.settings});

  @override
  Future<AiAnswer> ask({
    required String question,
    required String context,
    List<String> sources = const [],
    String? imageDataUrl,
  }) async {
    final cfg = await settings.aiConfig();
    final hasKey = (cfg['apiKey'] ?? '').isNotEmpty;

    final hasContent = context.trim().isNotEmpty || imageDataUrl != null;

    if (hasKey && hasContent) {
      try {
        final remote = RemoteAiService(
          baseUrl: cfg['baseUrl']!,
          apiKey: cfg['apiKey']!,
          model: cfg['model']!,
        );
        return await remote.ask(
          question: question,
          context: context,
          sources: sources,
          imageDataUrl: imageDataUrl,
        );
      } catch (error, stackTrace) {
        logRecoverableError('resilient_ai_service', error, stackTrace);
        // Hors ligne / modèle indisponible → repli local ci-dessous.
      }
    }

    return const LocalAiService().ask(
      question: question,
      context: context,
      sources: sources,
      imageDataUrl: imageDataUrl,
    );
  }
}
