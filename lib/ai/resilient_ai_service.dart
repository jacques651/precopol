import '../data/account_service.dart';
import '../data/ai_quiz_service.dart';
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
    String? notice;
    final hasContent = context.trim().isNotEmpty || imageDataUrl != null;

    final service = hasContent ? await AiQuizService.resolve(settings) : null;
    if (service != null) {
      try {
        return await RemoteAiService(service).ask(
          question: question,
          context: context,
          sources: sources,
          imageDataUrl: imageDataUrl,
        );
      } catch (error, stackTrace) {
        logRecoverableError('resilient_ai_service', error, stackTrace);
        // Un refus du serveur est expliqué ; une coupure ne l'est pas.
        if (error is AccountException && !error.offline) notice = error.message;
        // Hors ligne / modèle indisponible → repli local ci-dessous.
      }
    }

    final local = await const LocalAiService().ask(
      question: question,
      context: context,
      sources: sources,
      imageDataUrl: imageDataUrl,
    );
    return AiAnswer(local.text, sources: local.sources, notice: notice);
  }
}
