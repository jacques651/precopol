import '../data/ai_quiz_service.dart';
import 'ai_service.dart';

/// Moteur IA DISTANT (en ligne).
///
/// Passe par le serveur commun ou, sans lui, par le modèle réglé sur l'appareil.
/// En cas d'échec, l'appelant (ResilientAiService) bascule sur le moteur local.
class RemoteAiService implements AiService {
  final AiQuizService service;

  const RemoteAiService(this.service);

  @override
  Future<AiAnswer> ask({
    required String question,
    required String context,
    List<String> sources = const [],
    String? imageDataUrl,
  }) async {
    final answer = await service.chatAnswer(
      question: question.isEmpty ? 'Analyse la pièce jointe.' : question,
      context: context.trim().isEmpty ? '(voir la pièce jointe)' : context,
      imageDataUrl: imageDataUrl,
    );

    return AiAnswer(answer, sources: sources, usedRemote: true);
  }
}
