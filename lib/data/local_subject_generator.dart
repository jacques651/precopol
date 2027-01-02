import 'dart:math';

import '../models/knowledge_entry.dart';
import '../models/past_paper.dart';
import 'source_selection.dart';

/// Compose des sujets d'entraînement hors ligne sans reproduire les annales.
///
/// Les textes de la banque servent uniquement à choisir les notions et les
/// références attendues dans le corrigé. Le récit et les questions sont écrits
/// par gabarit afin de ne jamais copier une annale ou son corrigé.
class LocalSubjectGenerator {
  const LocalSubjectGenerator();

  Map<String, String> generate({
    required String matiere,
    required String cycle,
    required List<PastPaper> annales,
    required List<KnowledgeEntry> sources,
    String instructions = '',
    int variation = 0,
  }) {
    final usable =
        sources.where((entry) => entry.content.trim().isNotEmpty).toList();
    if (usable.isEmpty) {
      throw StateError(
        'La banque de données ne contient aucun texte exploitable pour créer un sujet hors ligne.',
      );
    }

    final seed = _seed(
        '$matiere|$cycle|$instructions|$variation|${DateTime.now().microsecondsSinceEpoch}');
    final selected = SourceSelection(
            matiere: matiere, instructions: instructions, random: Random(seed))
        .entries(usable, max: 3);
    final professional = matiere.toLowerCase().contains('professionnelle');
    final title = professional
        ? 'Cas pratique d\'entraînement · ${selected.first.rubrique}'
        : 'Sujet de réflexion · ${selected.first.rubrique}';
    final style = _styleFromAnnales(annales, professional);

    return {
      'title': title,
      'statement': professional
          ? _professionalStatement(
              cycle: cycle,
              selected: selected,
              instructions: instructions,
              style: style,
            )
          : _cultureStatement(
              cycle: cycle,
              selected: selected,
              instructions: instructions,
              style: style,
            ),
      'correction': _correction(
        professional: professional,
        selected: selected,
        style: style,
      ),
    };
  }

  int _seed(String value) =>
      value.codeUnits.fold(17, (sum, code) => (sum * 31 + code) & 0x7fffffff);

  String _styleFromAnnales(List<PastPaper> annales, bool professional) {
    final matching = annales.where((paper) {
      final subject = (paper.subject ?? '').toLowerCase();
      return professional
          ? subject.contains('professionnelle')
          : subject.contains('culture');
    });
    return matching.isEmpty
        ? 'Sujet structuré, niveau concours.'
        : 'Format inspiré des annales du cycle, sans reprise de contenu.';
  }

  String _professionalStatement({
    required String cycle,
    required List<KnowledgeEntry> selected,
    required String instructions,
    required String style,
  }) {
    final themes = selected.map((entry) => entry.rubrique).join(', ');
    final extra = instructions.trim().isEmpty
        ? ''
        : '\nConsigne complémentaire : ${instructions.trim()}';
    return '''
CONCOURS BLANC · $cycle
ÉPREUVE : MATIÈRE PROFESSIONNELLE
Durée indicative : 2 heures

CAS PRATIQUE INÉDIT

Lors d'une opération de sécurisation organisée à la suite de plusieurs signalements, une équipe est confrontée à une situation évolutive impliquant des usagers, des témoins et une autorité locale. Les agents doivent protéger les personnes et les biens, recueillir les informations utiles et prendre les mesures adaptees dans le respect de leurs missions.

En vous appuyant exclusivement sur les textes de la banque relatifs aux thèmes suivants : $themes, analysez la situation.

Travail demandé :
1. Identifiez les enjeux et les missions prioritaires des agents.
2. Distinguez les mesures de prévention, les constatations utiles et les suites à donner.
3. Expliquez les garanties professionnelles et déontologiques à respecter.
4. Proposez une conduite opérationnelle argumentée en citant les textes pertinents.$extra

Note pédagogique : $style
''';
  }

  String _cultureStatement({
    required String cycle,
    required List<KnowledgeEntry> selected,
    required String instructions,
    required String style,
  }) {
    final themes = selected.map((entry) => entry.rubrique).join(', ');
    final extra = instructions.trim().isEmpty
        ? ''
        : '\nOrientation demandée : ${instructions.trim()}';
    return '''
CONCOURS BLANC · $cycle
ÉPREUVE : CULTURE GÉNÉRALE DE LA POLICE
Durée indicative : 2 heures

SUJET DE RÉFLEXION INÉDIT

En vous fondant uniquement sur les textes disponibles dans la banque de données, montrez comment les notions suivantes concourent à une action publique de sécurité responsable : $themes.

Votre développement présentera les définitions et principes utiles, leurs articulations dans l'action des services, puis les exigences professionnelles qui en résultent. Illustrez chaque idée par les références présentes dans la banque, sans ajouter de règle non sourcée.$extra

Note pédagogique : $style
''';
  }

  String _correction({
    required bool professional,
    required List<KnowledgeEntry> selected,
    required String style,
  }) {
    final references = selected.map((entry) {
      final ref = (entry.sourceRef ?? '').trim();
      return '- ${entry.title}${ref.isEmpty ? '' : ' ($ref)'}';
    }).join('\n');
    final expected = professional
        ? '''
1. Relever les enjeux à partir du cas et qualifier les missions en cause.
2. Distinguer prévention, intervention, constatations et transmission selon les textes applicables.
3. Justifier toute mesure par les principes de nécessité, de proportionnalité et de respect des personnes lorsque les sources les prévoient.
4. Construire une réponse chronologique et citer les références correspondantes.
'''
        : '''
Introduction : définir les notions à partir des sources.
I. Présenter les missions et principes pertinents.
II. Montrer leur articulation dans l'action de sécurité.
III. Dégager les exigences de responsabilité et de professionnalisme.
Conclusion : synthétiser sans extrapoler au-delà des textes.
''';
    return '''
CORRIGÉ INDICATIF HORS LIGNE

Ce corrigé est une grille de travail, pas une reproduction ni un corrigé officiel. Les réponses doivent être fondées sur les textes suivants :
$references

Éléments attendus :
$expected
Contrôle final : vérifier les citations dans la banque de données avant toute utilisation pédagogique ou diffusion.

Format de référence : $style
''';
  }
}
