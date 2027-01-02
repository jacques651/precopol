import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/local_subject_generator.dart';
import 'package:police_concours_bf/models/knowledge_entry.dart';
import 'package:police_concours_bf/models/past_paper.dart';

void main() {
  test('compose un sujet hors ligne sans reprendre une annale', () {
    const generator = LocalSubjectGenerator();
    final result = generator.generate(
      matiere: 'Matière Professionnelle',
      cycle: 'Commissaire',
      annales: const [
        PastPaper(
          year: 2025,
          title: 'Annale de référence',
          cycleRestrict: 'COMMISSAIRE',
          subject: 'Matière Professionnelle',
          statement: 'Texte d annale a ne pas recopier.',
          correction: 'Corrigé de référence.',
        ),
      ],
      sources: const [
        KnowledgeEntry(
          id: 1,
          rubrique: 'Police judiciaire',
          title: 'Procédure applicable',
          content: 'Texte juridique de référence.',
          sourceRef: 'Article 1',
        ),
      ],
      variation: 1,
    );

    expect(result['statement'], contains('CAS PRATIQUE INÉDIT'));
    expect(result['statement'],
        isNot(contains('Texte d annale a ne pas recopier')));
    expect(result['correction'], contains('Procédure applicable'));
  });
}
