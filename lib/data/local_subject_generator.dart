import '../models/knowledge_entry.dart';
import '../models/past_paper.dart';

/// Compose des sujets d'entrainement hors ligne sans reproduire les annales.
///
/// Les textes de la banque servent uniquement a choisir les notions et les
/// references attendues dans le corrige. Le recit et les questions sont ecrits
/// par gabarit afin de ne jamais copier une annale ou son corrige.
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
        'La banque de donnees ne contient aucun texte exploitable pour creer un sujet hors ligne.',
      );
    }

    final seed = _seed(
        '$matiere|$cycle|$instructions|$variation|${DateTime.now().microsecondsSinceEpoch}');
    final selected = _selectSources(usable, seed);
    final professional = matiere.toLowerCase().contains('professionnelle');
    final title = professional
        ? 'Cas pratique d\'entrainement - ${selected.first.rubrique}'
        : 'Sujet de reflexion - ${selected.first.rubrique}';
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

  List<KnowledgeEntry> _selectSources(List<KnowledgeEntry> entries, int seed) {
    final count = entries.length < 3 ? entries.length : 3;
    final result = <KnowledgeEntry>[];
    for (var offset = 0; result.length < count; offset++) {
      final candidate = entries[(seed + offset * 7) % entries.length];
      if (!result.any((entry) => entry.id == candidate.id)) {
        result.add(candidate);
      }
    }
    return result;
  }

  String _styleFromAnnales(List<PastPaper> annales, bool professional) {
    final matching = annales.where((paper) {
      final subject = (paper.subject ?? '').toLowerCase();
      return professional
          ? subject.contains('professionnelle')
          : subject.contains('culture');
    });
    return matching.isEmpty
        ? 'Sujet structure, niveau concours.'
        : 'Format inspire des annales du cycle, sans reprise de contenu.';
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
        : '\nConsigne complementaire : ${instructions.trim()}';
    return '''
CONCOURS BLANC - $cycle
EPREUVE : MATIERE PROFESSIONNELLE
Duree indicative : 2 heures

CAS PRATIQUE INEDIT

Lors d'une operation de securisation organisee a la suite de plusieurs signalements, une equipe est confrontee a une situation evolutive impliquant des usagers, des temoins et une autorite locale. Les agents doivent proteger les personnes et les biens, recueillir les informations utiles et prendre les mesures adaptees dans le respect de leurs missions.

En vous appuyant exclusivement sur les textes de la banque relatifs aux themes suivants : $themes, analysez la situation.

Travail demande :
1. Identifiez les enjeux et les missions prioritaires des agents.
2. Distinguez les mesures de prevention, les constatations utiles et les suites a donner.
3. Expliquez les garanties professionnelles et deontologiques a respecter.
4. Proposez une conduite operationnelle argumentee en citant les textes pertinents.$extra

Note pedagogique : $style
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
        : '\nOrientation demandee : ${instructions.trim()}';
    return '''
CONCOURS BLANC - $cycle
EPREUVE : CULTURE GENERALE DE LA POLICE
Duree indicative : 2 heures

SUJET DE REFLEXION INEDIT

En vous fondant uniquement sur les textes disponibles dans la banque de donnees, montrez comment les notions suivantes concourent a une action publique de securite responsable : $themes.

Votre developpement presentera les definitions et principes utiles, leurs articulations dans l'action des services, puis les exigences professionnelles qui en resultent. Illustrez chaque idee par les references presentes dans la banque, sans ajouter de regle non sourcee.$extra

Note pedagogique : $style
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
1. Relever les enjeux a partir du cas et qualifier les missions en cause.
2. Distinguer prevention, intervention, constatations et transmission selon les textes applicables.
3. Justifier toute mesure par les principes de necessite, de proportionnalite et de respect des personnes lorsque les sources les prevoient.
4. Construire une reponse chronologique et citer les references correspondantes.
'''
        : '''
Introduction : definir les notions a partir des sources.
I. Presenter les missions et principes pertinents.
II. Montrer leur articulation dans l'action de securite.
III. Degager les exigences de responsabilite et de professionnalisme.
Conclusion : synthetiser sans extrapoler au-dela des textes.
''';
    return '''
CORRIGE INDICATIF HORS LIGNE

Ce corrige est une grille de travail, pas une reproduction ni un corrige officiel. Les reponses doivent etre fondees sur les textes suivants :
$references

Elements attendus :
$expected
Controle final : verifier les citations dans la banque de donnees avant toute utilisation pedagogique ou diffusion.

Format de reference : $style
''';
  }
}
