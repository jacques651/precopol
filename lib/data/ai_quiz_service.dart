import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import '../config/public_test.dart';
import '../utils/app_logger.dart';
import 'account_service.dart';
import 'repositories/settings_repository.dart';

/// Service de génération de contenus par IA.
///
/// Compatible avec les API de type OpenAI Chat Completions :
/// - OpenAI
/// - OpenRouter
/// - Ollama
/// - LM Studio
/// - autres serveurs compatibles OpenAI.
///
/// Le service permet :
/// - de générer des QCM ;
/// - de générer des épreuves complètes ;
/// - de répondre à des questions à partir de la banque de données ;
/// - de générer des sujets originaux ;
/// - de retoucher des sujets existants.
class AiQuizService {
  final String baseUrl;
  final String apiKey;
  final String model;

  AiQuizService({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
  }) : _server = null;

  /// Passe par le serveur commun : la clé n'est jamais sur l'appareil.
  AiQuizService.server(AccountService server)
      : _server = server,
        baseUrl = '',
        apiKey = '',
        model = '';

  /// Avec un serveur, il faut un compte. Sinon, l'appareil utilise le modèle
  /// saisi dans les réglages. Null si rien n'est prêt : voir [notReady].
  static Future<AiQuizService?> resolve(SettingsRepository settings) async {
    final server = AccountService.instance;
    if (server != null) {
      return await server.cached() == null
          ? null
          : AiQuizService.server(server);
    }
    final config = await settings.aiConfig();
    if (config['apiKey']!.trim().isEmpty) return null;
    return AiQuizService(
        baseUrl: config['baseUrl']!,
        apiKey: config['apiKey']!,
        model: config['model']!);
  }

  static String get notReady => kPublicTest
      ? 'L\'IA en ligne n\'est pas encore branchée dans la version de test : '
          'elle attend un compte chez un fournisseur d\'IA.'
      : AccountService.instance == null
          ? 'Configurez d\'abord un modèle dans les réglages IA.'
          : 'Connectez-vous à votre compte pour utiliser l\'assistant en ligne.';

  final AccountService? _server;

  /// Délai maximal d'une requête.
  static const Duration _timeout = Duration(seconds: 180);

  // ============================================================
  // OUTILS INTERNES
  // ============================================================

  /// Construit correctement l'URL de l'endpoint Chat Completions.
  ///
  /// Accepte par exemple :
  /// https://api.openai.com/v1
  /// https://api.openai.com/v1/
  /// http://localhost:11434/v1
  /// http://localhost:1234/v1
  Uri _chatCompletionsUri() {
    var url = baseUrl.trim();

    if (url.isEmpty) {
      throw Exception('URL de l\'API manquante.');
    }

    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }

    if (!url.endsWith('/chat/completions')) {
      url = '$url/chat/completions';
    }

    return Uri.parse(url);
  }

  /// Effectue une requête POST avec timeout.
  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required Object body,
  }) async {
    try {
      return await http
          .post(
        uri,
        headers: headers,
        body: body,
      )
          .timeout(
        _timeout,
        onTimeout: () {
          throw TimeoutException(
            'Le modèle met trop de temps à répondre.',
          );
        },
      );
    } on TimeoutException {
      throw Exception(
        'Le modèle met trop de temps à répondre. '
        'Essayez un modèle plus léger ou une API plus rapide.',
      );
    } on http.ClientException catch (e) {
      throw Exception(
        'Impossible de contacter le serveur IA : ${e.message}',
      );
    } catch (e) {
      rethrow;
    }
  }

  /// Vérifie la configuration minimale du service.
  void _validateConfiguration() {
    if (_server != null) return;
    if (apiKey.trim().isEmpty) {
      throw Exception(
        'Clé d\'API manquante. Renseignez-la dans les réglages.',
      );
    }

    if (baseUrl.trim().isEmpty) {
      throw Exception(
        'URL de l\'API manquante. Renseignez-la dans les réglages.',
      );
    }

    if (model.trim().isEmpty) {
      throw Exception(
        'Modèle IA manquant. Renseignez-le dans les réglages.',
      );
    }
  }

  /// Envoie une requête Chat Completions.
  Future<String> _chat({
    required String system,
    required Object userContent,
    double temperature = 0.3,
    int maxTokens = 2000,
  }) async {
    _validateConfiguration();

    final server = _server;
    if (server != null) {
      return server.askAssistant(
          system: system, user: userContent, maxTokens: maxTokens);
    }

    final uri = _chatCompletionsUri();

    final response = await _post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${apiKey.trim()}',
      },
      body: jsonEncode({
        'model': model.trim(),
        'temperature': temperature,
        'max_tokens': maxTokens,
        'messages': [
          {
            'role': 'system',
            'content': system,
          },
          {
            'role': 'user',
            'content': userContent,
          },
        ],
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_formatApiError(response));
    }

    final data = _decodeObject(response.bodyBytes);

    final choices = data['choices'];

    if (choices is! List || choices.isEmpty) {
      throw Exception(
        'Réponse IA invalide : aucun choix retourné.',
      );
    }

    final firstChoice = choices.first;

    if (firstChoice is! Map) {
      throw Exception(
        'Réponse IA invalide : choix inattendu.',
      );
    }

    final message = firstChoice['message'];

    if (message is! Map) {
      throw Exception(
        'Réponse IA invalide : message absent.',
      );
    }

    final content = message['content'];

    if (content is String && content.trim().isNotEmpty) {
      return content.trim();
    }

    // Certaines API peuvent renvoyer du contenu sous forme de liste.
    if (content is List) {
      final buffer = StringBuffer();

      for (final item in content) {
        if (item is Map && item['text'] is String) {
          buffer.write(item['text']);
        }
      }

      final result = buffer.toString().trim();

      if (result.isNotEmpty) {
        return result;
      }
    }

    throw Exception('Réponse IA vide.');
  }

  /// Décode proprement une réponse JSON.
  Map<String, dynamic> _decodeObject(List<int> bytes) {
    try {
      final decoded = jsonDecode(
        utf8.decode(bytes),
      );

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      throw Exception(
        'La réponse du serveur n\'est pas un objet JSON.',
      );
    } on FormatException catch (e) {
      throw Exception(
        'Réponse JSON invalide : ${e.message}',
      );
    }
  }

  /// Formate une erreur retournée par l'API.
  String _formatApiError(http.Response response) {
    final status = response.statusCode;

    try {
      final data = jsonDecode(
        utf8.decode(response.bodyBytes),
      );

      if (data is Map) {
        final error = data['error'];

        if (error is Map) {
          final message = error['message'];

          if (message != null) {
            return 'API $status : $message';
          }
        }

        final message = data['message'];

        if (message != null) {
          return 'API $status : $message';
        }
      }
    } catch (error, stackTrace) {
      logRecoverableError('ai_quiz_service', error, stackTrace);
      // On utilise le corps brut ci-dessous.
    }

    final body = response.body.trim();

    if (body.isEmpty) {
      return 'API $status : erreur inconnue.';
    }

    return 'API $status : $body';
  }

  /// Limite la longueur d'un texte envoyé au modèle.
  String _limitText(
    String text,
    int maxLength,
  ) {
    final trimmed = text.trim();

    if (trimmed.length <= maxLength) {
      return trimmed;
    }

    return trimmed.substring(0, maxLength);
  }

  // ============================================================
  // EXTRACTION JSON
  // ============================================================

  /// Extrait un objet JSON même si l'IA ajoute :
  ///
  /// ```json
  /// {...}
  /// ```
  ///
  /// ou du texte avant/après le JSON.
  Map<String, dynamic> _extractJson(String response) {
    var text = response.trim();

    // Suppression des blocs Markdown.
    text = text.replaceAll(
      RegExp(r'^```(?:json)?\s*', caseSensitive: false),
      '',
    );

    text = text.replaceAll(
      RegExp(r'\s*```$'),
      '',
    );

    text = text.trim();

    // Recherche du premier objet JSON.
    final start = text.indexOf('{');

    if (start == -1) {
      throw Exception(
        'L\'IA n\'a pas retourné de JSON valide.',
      );
    }

    // Recherche équilibrée des accolades.
    int depth = 0;
    bool insideString = false;
    bool escaped = false;

    for (int i = start; i < text.length; i++) {
      final char = text[i];

      if (escaped) {
        escaped = false;
        continue;
      }

      if (char == '\\' && insideString) {
        escaped = true;
        continue;
      }

      if (char == '"') {
        insideString = !insideString;
        continue;
      }

      if (insideString) {
        continue;
      }

      if (char == '{') {
        depth++;
      } else if (char == '}') {
        depth--;

        if (depth == 0) {
          text = text.substring(start, i + 1);
          break;
        }
      }
    }

    try {
      final decoded = jsonDecode(text);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      throw Exception(
        'Le JSON retourné n\'est pas un objet.',
      );
    } on FormatException catch (e) {
      throw Exception(
        'JSON retourné par l\'IA invalide : ${e.message}',
      );
    }
  }

  // ============================================================
  // VALIDATION DES QCM
  // ============================================================

  List<Map<String, dynamic>> _validateQuestions(
    dynamic rawQuestions,
  ) {
    if (rawQuestions is! List) {
      return [];
    }

    final result = <Map<String, dynamic>>[];

    for (final item in rawQuestions) {
      if (item is! Map) {
        continue;
      }

      final question = item['question'];

      final options = item['options'];

      final correctIndex = item['correct_index'];

      final explanation = item['explanation'];

      final difficulty = item['difficulty'];

      if (question is! String ||
          question.trim().isEmpty ||
          options is! List ||
          options.length != 4 ||
          correctIndex is! int ||
          correctIndex < 0 ||
          correctIndex > 3) {
        continue;
      }

      final cleanOptions = options
          .whereType<String>()
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      if (cleanOptions.length != 4) {
        continue;
      }

      int cleanDifficulty = 2;

      if (difficulty is int && difficulty >= 1 && difficulty <= 3) {
        cleanDifficulty = difficulty;
      }

      result.add({
        'question': question.trim(),
        'options': cleanOptions,
        'correct_index': correctIndex,
        'explanation': explanation is String ? explanation.trim() : '',
        'difficulty': cleanDifficulty,
      });
    }

    return result;
  }

  // ============================================================
  // GENERATION DE QCM
  // ============================================================

  /// Génère des QCM à partir de la banque de données.
  ///
  /// Retourne :
  ///
  /// {
  ///   question,
  ///   options,
  ///   correct_index,
  ///   explanation,
  ///   difficulty
  /// }
  Future<List<Map<String, dynamic>>> generate({
    required String matiere,
    required String sourceText,
    int count = 5,
  }) async {
    _validateConfiguration();

    if (sourceText.trim().isEmpty) {
      throw Exception(
        'Aucun texte source n\'a été fourni.',
      );
    }

    if (count < 1) {
      throw Exception(
        'Le nombre de questions doit être supérieur à zéro.',
      );
    }

    if (count > 50) {
      count = 50;
    }

    final text = _limitText(
      sourceText,
      12000,
    );

    const system = '''
Tu es un générateur de QCM destiné à la préparation aux concours de la Police Nationale du Burkina Faso.

RÈGLES ABSOLUES :
1. Utilise UNIQUEMENT les informations présentes dans le texte fourni.
2. N'invente aucune information.
3. Ne complète jamais une information avec tes connaissances personnelles.
4. Chaque question possède exactement 4 options.
5. Une seule option est correcte.
6. correct_index doit être compris entre 0 et 3.
7. difficulty doit être 1, 2 ou 3.
8. L'explication doit être directement fondée sur le texte.
9. Ne crée aucune question dont la réponse ne peut pas être démontrée par le texte.
10. Réponds UNIQUEMENT avec du JSON valide.
''';

    final user = '''
Matière : $matiere

Génère exactement $count questions à choix multiples à partir du texte ci-dessous.

FORMAT OBLIGATOIRE :

{
  "questions": [
    {
      "question": "...",
      "options": [
        "...",
        "...",
        "...",
        "..."
      ],
      "correct_index": 0,
      "explanation": "...",
      "difficulty": 1
    }
  ]
}

Le champ correct_index correspond à l'index de la bonne réponse :
0 = première option
1 = deuxième option
2 = troisième option
3 = quatrième option

TEXTE SOURCE :
$text
''';

    final content = await _chat(
      system: system,
      userContent: user,
      temperature: 0.3,
      maxTokens: 2500,
    );

    final parsed = _extractJson(content);

    final questions = _validateQuestions(
      parsed['questions'],
    );

    return questions;
  }

  // ============================================================
  // GÉNÉRATION D'ÉPREUVE
  // ============================================================

  /// Génère une épreuve complète de concours blanc.
  Future<Map<String, dynamic>> generateExam({
    required String matiere,
    required String cycle,
    required String inspiration,
    int durationMins = 120,
  }) async {
    _validateConfiguration();

    final insp = _limitText(
      inspiration,
      12000,
    );

    const system = '''
Tu es concepteur d'épreuves pour les concours de la Police Nationale du Burkina Faso.

Tu dois créer une épreuve INÉDITE inspirée du style et du niveau des annales fournies.

IMPORTANT :
- Ne recopie jamais une annale.
- Ne reprends pas exactement les noms, lieux, dates ou chiffres.
- Respecte le niveau du concours.
- Le sujet doit être cohérent.
- Le corrigé doit répondre précisément au sujet.
- Réponds uniquement avec un objet JSON valide.
''';

    final user = '''
Cycle : $cycle
Matière : $matiere
Durée : $durationMins minutes

À partir du style des annales ci-dessous, rédige une épreuve complète et inédite avec son corrigé.

FORMAT JSON OBLIGATOIRE :

{
  "title": "...",
  "statement": "...",
  "correction": "...",
  "duration_mins": $durationMins
}

ANNALES :

$insp
''';

    final content = await _chat(
      system: system,
      userContent: user,
      temperature: 0.5,
      maxTokens: 3500,
    );

    return _extractJson(content);
  }

  // ============================================================
  // CHAT À PARTIR DE LA BANQUE
  // ============================================================

  /// Répond à une question uniquement à partir des extraits fournis.
  Future<String> chatAnswer({
    required String question,
    required String context,
    String? imageDataUrl,
  }) async {
    _validateConfiguration();

    final ctx = _limitText(
      context,
      12000,
    );

    const system = '''
Tu es un assistant de préparation aux concours de la Police Nationale du Burkina Faso.

RÈGLE FONDAMENTALE :
Tu dois répondre UNIQUEMENT à partir des extraits fournis.

Tu ne dois jamais utiliser tes connaissances générales pour compléter une réponse.

FORMAT OBLIGATOIRE :

Texte :
"Citation exacte du passage qui permet de répondre."

Source :
"Nom ou intitulé de la source si disponible."

Explication :
Explication courte et claire fondée uniquement sur le passage cité.

Si aucun extrait ne permet de répondre, réponds exactement :

Aucun texte de la banque de données ne fonde de réponse à cette question.

Ne réponds pas aux questions sans rapport avec la préparation aux concours.
''';

    final userText = '''
EXTRAITS DE LA BANQUE :

$ctx

QUESTION :

$question
''';

    Object userContent = userText;

    if (imageDataUrl != null && imageDataUrl.trim().isNotEmpty) {
      userContent = [
        {
          'type': 'text',
          'text': userText,
        },
        {
          'type': 'image_url',
          'image_url': {
            'url': imageDataUrl,
          },
        },
      ];
    }

    return await _chat(
      system: system,
      userContent: userContent,
      temperature: 0.2,
      maxTokens: 2000,
    );
  }

  // ============================================================
  // GÉNÉRATION DE SUJET ORIGINAL
  // ============================================================

  /// Génère un sujet entièrement inédit.
  Future<Map<String, dynamic>> generateOriginalExam({
    required String matiere,
    required String cycle,
    required String inspiration,
    String sources = '',
    String instructions = '',
  }) async {
    _validateConfiguration();

    final insp = _limitText(
      inspiration,
      6000,
    );

    final src = _limitText(
      sources,
      6000,
    );

    final isProfessional = matiere.toLowerCase().contains('professionnelle');

    final format = isProfessional
        ? '''
FORME :
Une étude de cas pratique OU un sujet de synthèse portant sur la police judiciaire, administrative ou les renseignements.

Le corrigé doit présenter :
- les qualifications juridiques ;
- les procédures applicables ;
- le raisonnement juridique ;
- les fondements tirés des sources fournies.
'''
        : '''
FORME :
Une dissertation portant sur la déontologie, la discipline ou l'organisation de la Police Nationale.

Le corrigé doit présenter :
- une introduction ;
- une problématique ;
- un plan détaillé ;
- deux ou trois parties ;
- des sous-parties ;
- une conclusion ;
- des arguments précis.
''';

    const system = '''
Tu es concepteur d'épreuves pour les concours de la Police Nationale du Burkina Faso.

Ta mission est de créer un sujet ENTIÈREMENT NOUVEAU.

INTERDICTIONS :
- Ne recopie pas les annales.
- Ne réutilise pas leurs noms.
- Ne réutilise pas leurs lieux.
- Ne réutilise pas leurs dates.
- Ne réutilise pas leurs chiffres.
- Ne réutilise pas leurs questions.
- N'invente aucune règle juridique absente des sources.

Les annales servent uniquement à déterminer :
- le style ;
- le niveau ;
- la structure ;
- le type d'épreuve.

Le contenu juridique doit être fondé sur les sources fournies.

Réponds UNIQUEMENT avec un objet JSON valide.
''';

    final instructionPart = instructions.trim().isEmpty
        ? ''
        : '''

CONSIGNES SUPPLÉMENTAIRES :
${instructions.trim()}
''';

    final user = '''
Cycle : $cycle
Matière : $matiere

$format

$instructionPart

Crée une épreuve totalement inédite et son corrigé indicatif détaillé.

FORMAT JSON OBLIGATOIRE :

{
  "title": "...",
  "statement": "...",
  "correction": "...",
  "duration_mins": 120
}

SOURCES JURIDIQUES :

${src.isEmpty ? '(Aucune source fournie)' : src}

ANNALES — INSPIRATION DE STYLE UNIQUEMENT :

$insp
''';

    final content = await _chat(
      system: system,
      userContent: user,
      temperature: 0.7,
      maxTokens: 4000,
    );

    return _extractJson(content);
  }

  // ============================================================
  // RETOUCHE D'UN SUJET
  // ============================================================

  /// Retouche un sujet existant selon une instruction.
  Future<Map<String, dynamic>> refineExam({
    required String cycle,
    required String matiere,
    required String statement,
    required String correction,
    required String instruction,
  }) async {
    _validateConfiguration();

    String cut(String text) {
      return _limitText(text, 5000);
    }

    const system = '''
Tu es concepteur d'épreuves pour les concours de la Police Nationale du Burkina Faso.

Tu dois modifier un sujet existant selon la demande de l'utilisateur.

RÈGLES :
- conserve la cohérence entre sujet et corrigé ;
- conserve le niveau du concours ;
- respecte le format demandé ;
- ne supprime pas les éléments importants sans raison ;
- corrige les incohérences éventuelles ;
- réponds uniquement en JSON valide.
''';

    final user = '''
Concours : $cycle
Matière : $matiere

DEMANDE :
$instruction

Applique cette demande au sujet et à son corrigé.

FORMAT JSON OBLIGATOIRE :

{
  "title": "...",
  "statement": "...",
  "correction": "..."
}

SUJET ACTUEL :

${cut(statement)}

CORRIGÉ ACTUEL :

${cut(correction)}
''';

    final content = await _chat(
      system: system,
      userContent: user,
      temperature: 0.4,
      maxTokens: 3500,
    );

    return _extractJson(content);
  }
}
