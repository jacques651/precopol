import 'dart:math';

import '../models/knowledge_entry.dart';
import '../models/library.dart' show foldAccents;
import '../models/past_paper.dart';

/// Choisit les textes et les anciens sujets qui servent à créer un sujet.
///
/// Un modèle ne lit que quelques pages. Envoyer toute la banque puis la couper
/// revenait à toujours donner les mêmes premiers textes : ici, la consigne
/// (« plus de police judiciaire ») et la matière décident, et le hasard
/// départage, pour que deux sujets ne se ressemblent pas.
class SourceSelection {
  SourceSelection({
    required String matiere,
    String instructions = '',
    Random? random,
  })  : _wanted = _keywords(instructions),
        _subject = _subjectWords(matiere),
        _paperWord = _isProfessional(matiere) ? 'professionnel' : 'culture',
        _random = random ?? Random();

  /// Ce que le modèle reçoit de textes, puis d'anciens sujets, en caractères.
  static const budget = 6000;

  final Set<String> _wanted;
  final Set<String> _subject;
  final String _paperWord;
  final Random _random;

  static bool _isProfessional(String matiere) =>
      foldAccents(matiere).contains('professionnelle');

  /// Mots qui n'indiquent pas un thème.
  static const _ignored = {
    'plus', 'moins', 'sujet', 'sujets', 'texte', 'textes', 'avec', 'sans', //
    'pour', 'dans', 'dont', 'sont', 'mais', 'cette', 'faire', 'fais', 'mets',
    'mettre', 'davantage', 'surtout', 'beaucoup', 'question', 'questions',
    'propose', 'proposer', 'niveau', 'concours', 'epreuve', 'matiere', 'entre',
    'theme', 'themes', 'porter', 'portant', 'axer', 'facile',
    'difficile', 'toutes', 'toute', 'rubrique', 'rubriques', 'leur', 'leurs',
  };

  /// Début des mots utiles, pour que « judiciaires » trouve « judiciaire ».
  static Set<String> _keywords(String text) => {
        for (final word in foldAccents(text).split(RegExp('[^a-z0-9]+')))
          if (word.length > 3 && !_ignored.contains(word))
            word.replaceFirst(RegExp(r'(es|s|x)$'), ''),
      };

  /// Thèmes habituels des deux matières ; une autre matière cherche ses mots.
  static Set<String> _subjectWords(String matiere) {
    if (_isProfessional(matiere)) {
      return {
        'judiciair',
        'administrativ',
        'renseignement',
        'maintien',
        'penal'
      };
    }
    if (foldAccents(matiere).contains('culture')) {
      return {'deontologi', 'disciplin', 'organisation', 'national'};
    }
    return _keywords(matiere);
  }

  /// Un mot présent presque partout, comme « police », ne distingue guère. Les
  /// autres se valent : deux thèmes demandés ont chacun leur chance.
  static Map<String, double> _weights(Set<String> words, List<String> texts) =>
      {
        for (final word in words)
          word: texts.where((text) => text.contains(word)).length * 2 >
                  texts.length
              ? 0.1
              : 1,
      };

  static double _score(String text, Map<String, double> weights) =>
      weights.entries.fold(0,
          (sum, entry) => text.contains(entry.key) ? sum + entry.value : sum);

  /// Du plus utile au moins utile ; l'ordre des ex æquo change à chaque fois.
  List<T> _ranked<T>(List<T> items, String Function(T item) heading,
      String Function(T item) body, Set<String> subject) {
    final headings = [for (final item in items) foldAccents(heading(item))];
    final texts = [
      for (final (index, item) in items.indexed)
        '${headings[index]} ${foldAccents(body(item))}',
    ];
    final wanted = _weights(_wanted, texts);
    final wantedTitles = _weights(_wanted, headings);
    final usual = _weights(subject, headings);
    final scored = [
      for (final (index, item) in items.indexed)
        (
          item: item,
          // La consigne passe avant la matière, et un titre avant une mention.
          score: 10 * _score(headings[index], wantedTitles) +
              3 * _score(texts[index], wanted) +
              _score(headings[index], usual),
        ),
    ]..shuffle(_random);
    // Le tri de Dart ne garde pas l'ordre des ex æquo : le rang le fixe.
    final ranks = {for (final (rank, entry) in scored.indexed) entry: rank};
    scored.sort((a, b) => a.score == b.score
        ? ranks[a]!.compareTo(ranks[b]!)
        : b.score.compareTo(a.score));
    return [for (final entry in scored) entry.item];
  }

  /// Textes de la banque à utiliser. Un cours fermé n'a pas de texte : il n'est
  /// jamais choisi.
  List<KnowledgeEntry> entries(List<KnowledgeEntry> all, {int max = 4}) =>
      _ranked(
        all.where((entry) => entry.content.trim().isNotEmpty).toList(),
        (entry) => '${entry.rubrique} ${entry.title}',
        (entry) => entry.content,
        _subject,
      ).take(max).toList();

  /// Extraits des textes choisis, avec leur titre et leur référence.
  String sources(List<KnowledgeEntry> all, {int max = 4, int budget = budget}) {
    final chosen = entries(all, max: max);
    return _share(
      [
        for (final entry in chosen)
          (
            title: [entry.title, entry.sourceRef?.trim() ?? '']
                .where((part) => part.isNotEmpty)
                .join(' · '),
            text: entry.content.trim(),
          ),
      ],
      budget,
      '\n\n---\n\n',
    );
  }

  /// Anciens sujets de la matière, pour le style. L'énoncé d'abord.
  String papers(List<PastPaper> all, {int max = 2, int budget = budget}) {
    final readable = all
        .where((paper) =>
            paper.statement.trim().isNotEmpty ||
            paper.correction.trim().isNotEmpty)
        .toList();
    final same = readable
        .where((paper) => foldAccents(paper.subject ?? '').contains(_paperWord))
        .toList();
    final chosen = _ranked(
      same.isEmpty ? readable : same,
      (paper) => paper.title,
      (paper) => paper.statement,
      const {},
    ).take(max).toList();
    if (chosen.isEmpty) return '';
    const separator = '\n\n=====\n\n';
    final part =
        (budget - separator.length * (chosen.length - 1)) ~/ chosen.length;
    return chosen.map((paper) {
      final statement = _start(
          '${paper.title}\nENONCE: ${paper.statement.trim()}', part * 3 ~/ 5);
      final correction = _start(
          '\nCORRIGE: ${paper.correction.trim()}', part - statement.length);
      return '$statement$correction';
    }).join(separator);
  }

  static String _start(String text, int length) =>
      text.length <= length ? text : text.substring(0, length);

  /// Partage la place : ce qu'un texte court n'utilise pas va aux autres.
  String _share(
      List<({String title, String text})> items, int budget, String separator) {
    if (items.isEmpty) return '';
    var left = budget - separator.length * (items.length - 1);
    final order = [for (var i = 0; i < items.length; i++) i]
      ..sort((a, b) => items[a].text.length.compareTo(items[b].text.length));
    final parts = List.filled(items.length, '');
    for (final (done, index) in order.indexed) {
      final item = items[index];
      final title = '${item.title}\n';
      final room = left ~/ (items.length - done);
      parts[index] = _start(
          '$title${_excerpt(item.text, max(0, room - title.length))}', room);
      left -= parts[index].length;
    }
    return parts.join(separator);
  }

  /// Passage d'un long texte qui répond le mieux à la consigne, et non toujours
  /// son début.
  String _excerpt(String text, int length) {
    if (text.length <= length || length == 0) return _start(text, length);
    final last = text.length - length;
    final starts = [0];
    // Un passage commence au début d'une ligne.
    var line = text.indexOf('\n');
    while (line >= 0 && line < last) {
      starts.add(line + 1);
      line = text.indexOf('\n', line + 1 + length ~/ 4);
    }
    final passages = [
      for (final start in starts)
        foldAccents(text.substring(start, start + length)),
    ];
    final weights = _weights(_wanted.isEmpty ? _subject : _wanted, passages);
    final scores = [for (final passage in passages) _score(passage, weights)];
    final best = scores.reduce(max);
    final ties = [
      for (final (index, start) in starts.indexed)
        if (scores[index] == best) start,
    ];
    final start = ties[_random.nextInt(ties.length)];
    return text.substring(start, start + length);
  }
}
