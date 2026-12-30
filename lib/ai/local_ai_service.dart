import 'ai_service.dart';

/// Moteur IA LOCAL (hors connexion).
///
/// Ne dépend d'aucun réseau : restitue directement les passages pertinents de
/// la banque de données locale (déjà ciblés par le RAG), formatés lisiblement.
/// C'est le repli garanti quand aucune IA distante n'est joignable.
class LocalAiService implements AiService {
  const LocalAiService();

  @override
  Future<AiAnswer> ask({
    required String question,
    required String context,
    List<String> sources = const [],
    String? imageDataUrl,
  }) async {
    final body = context.trim();

    if (body.isEmpty) {
      if (imageDataUrl != null) {
        return const AiAnswer(
          'Hors connexion, je ne peux pas analyser une image : cette analyse '
          'nécessite un modèle en ligne. Pose une question texte fondée sur '
          'la banque de données.',
        );
      }
      return const AiAnswer(
        'Aucun texte de la banque de données ne fonde de réponse à cette '
        'question. Reformule, enrichis la banque, ou connecte-toi pour '
        'utiliser l\'IA en ligne.',
      );
    }

    final formatted = body.replaceAll('### ', '📄 ');

    final text = 'Réponse hors ligne · extraite directement de la banque de '
        'données locale :\n\n$formatted\n\n'
        '· Ce sont les passages exacts de la banque. Connecte un modèle IA '
        '(réglages) pour une explication reformulée.';

    return AiAnswer(text, sources: sources, usedRemote: false);
  }
}
