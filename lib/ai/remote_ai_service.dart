import '../data/ai_quiz_service.dart';
import 'ai_service.dart';

/// Moteur IA DISTANT (en ligne).
///
/// Utilise un service compatible OpenAI (fonctionne aussi avec Ollama en
/// local réseau). Nécessite une connexion et une configuration valides.
/// En cas d'échec, l'appelant (ResilientAiService) bascule sur le moteur local.
class RemoteAiService implements AiService {
  final String baseUrl;
  final String apiKey;
  final String model;

  const RemoteAiService({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
  });

  @override
  Future<AiAnswer> ask({
    required String question,
    required String context,
    List<String> sources = const [],
    String? imageDataUrl,
  }) async {
    final service = AiQuizService(
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
    );

    final answer = await service.chatAnswer(
      question: question.isEmpty ? 'Analyse la pièce jointe.' : question,
      context: context.trim().isEmpty ? '(voir la pièce jointe)' : context,
      imageDataUrl: imageDataUrl,
    );

    return AiAnswer(answer, sources: sources, usedRemote: true);
  }
}
