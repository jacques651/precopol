import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/source_selection.dart';
import 'package:police_concours_bf/models/knowledge_entry.dart';
import 'package:police_concours_bf/models/past_paper.dart';

KnowledgeEntry entry(int id, String rubrique, String content,
        {bool closed = false}) =>
    KnowledgeEntry(
        id: id,
        rubrique: rubrique,
        title: 'Texte $id',
        content: closed ? '' : content,
        closed: closed);

void main() {
  // « Déontologie » et « Maintien » passent avant « Police judiciaire » dans
  // l'ordre de la banque : avant, eux seuls arrivaient au modèle.
  final bank = [
    for (var i = 1; i <= 8; i++)
      entry(i, 'Déontologie', 'La police agit avec dignité. ' * 300),
    for (var i = 9; i <= 12; i++)
      entry(i, 'Maintien de l\'ordre', 'La police disperse la foule. ' * 300),
    for (var i = 13; i <= 18; i++)
      entry(i, 'Police judiciaire', 'La police constate les crimes. ' * 300),
  ];
  const professional = 'Matière Professionnelle';
  const culture = 'Culture Générale de la Police';

  List<KnowledgeEntry> pick(String matiere, String instructions, int seed) =>
      SourceSelection(
              matiere: matiere,
              instructions: instructions,
              random: Random(seed))
          .entries(bank);

  test('la consigne choisit les textes, quelle que soit la matière', () {
    for (final matiere in [professional, culture]) {
      for (var seed = 0; seed < 20; seed++) {
        for (final wish in [
          'plus de sujets de police judiciaire',
          'POLICES JUDICIAIRES !'
        ]) {
          expect(pick(matiere, wish, seed).map((e) => e.rubrique).toSet(),
              {'Police judiciaire'});
        }
      }
    }
  });

  test('sans consigne, la matière oriente et les textes changent', () {
    final seen = <int>{};
    for (var seed = 0; seed < 30; seed++) {
      expect(pick(culture, '', seed).map((e) => e.rubrique).toSet(),
          {'Déontologie'});
      final chosen = pick(professional, '', seed);
      expect(chosen.map((e) => e.id).toSet(), hasLength(4));
      expect(chosen.any((e) => e.rubrique == 'Déontologie'), isFalse);
      seen.addAll(chosen.map((e) => e.id!));
    }
    expect(seen.length, greaterThan(6));
  });

  test('deux thèmes demandés : les deux sortent', () {
    final seen = {
      for (var seed = 0; seed < 20; seed++)
        for (final e in pick(culture, 'maintien et judiciaire', seed))
          e.rubrique,
    };
    expect(seen, {'Maintien de l\'ordre', 'Police judiciaire'});
  });

  test('chaque texte choisi a sa part, dans la limite', () {
    final selection = SourceSelection(
        matiere: professional, instructions: 'police judiciaire');
    final text = selection.sources(bank);
    expect(text.length, lessThanOrEqualTo(SourceSelection.budget));
    expect(text.length, greaterThan(SourceSelection.budget - 50));
    expect(RegExp(r'^Texte 1[3-8]$', multiLine: true).allMatches(text),
        hasLength(4));
  });

  test('un texte court laisse sa place, un cours fermé n\'est pas pris', () {
    final text = SourceSelection(matiere: culture).sources([
      entry(1, 'A', 'court'),
      entry(2, 'B', 'x' * 9000),
      entry(3, 'C', 'secret', closed: true),
    ]);
    expect(text, contains('court'));
    expect(text, isNot(contains('Texte 3')));
    expect(text.length, SourceSelection.budget);
    expect(SourceSelection(matiere: culture).sources(const []), '');
  });

  test('dans un long texte, le passage demandé et non le début', () {
    final law = [
      for (var i = 1; i <= 200; i++)
        'Article $i : ${i == 150 ? 'la garde à vue dure 72 heures' : 'disposition générale sans rapport'}.',
    ].join('\n');
    final text =
        SourceSelection(matiere: professional, instructions: 'la garde à vue')
            .sources([entry(1, 'Code', law)], budget: 1000);
    expect(text, contains('72 heures'));
    expect(text.length, lessThanOrEqualTo(1000));
  });

  test('anciens sujets : ceux de la matière, énoncé et corrigé', () {
    PastPaper paper(int id, String subject) => PastPaper(
        id: id,
        year: 2020 + id,
        title: 'Sujet $id',
        cycleRestrict: 'TOUS',
        subject: subject,
        statement: 'E' * 5000,
        correction: 'C' * 5000);
    final text = SourceSelection(matiere: professional).papers([
      paper(1, culture),
      paper(2, culture),
      paper(3, professional),
      paper(4, professional),
      paper(5, professional),
    ]);
    expect(text.length, lessThanOrEqualTo(SourceSelection.budget));
    expect('ENONCE:'.allMatches(text), hasLength(2));
    expect('CORRIGE:'.allMatches(text), hasLength(2));
    expect(text, isNot(contains(RegExp('Sujet [12]'))));
    expect(SourceSelection(matiere: culture).papers(const []), '');
  });
}
