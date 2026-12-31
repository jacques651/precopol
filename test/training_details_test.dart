import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/models/training_document.dart';
import 'package:police_concours_bf/widgets/exam_date.dart';
import 'package:police_concours_bf/widgets/training_details_dialog.dart';

void main() {
  test('les dates et heures saisies sont comprises ou refusées', () {
    expect(
        TrainingDetailsDialog.parseDay(' 9/1/2027 '), DateTime.utc(2027, 1, 9));
    expect(TrainingDetailsDialog.parseDay('31/02/2027'), isNull);
    expect(TrainingDetailsDialog.parseDay('demain'), isNull);
    const half = Duration(hours: 9, minutes: 30);
    for (final text in ['9 h 30', '9h30', '09:30', '9 H 30']) {
      expect(TrainingDetailsDialog.parseTime(text), half);
    }
    expect(TrainingDetailsDialog.parseTime('9 h'), const Duration(hours: 9));
    expect(TrainingDetailsDialog.parseTime('25 h'), isNull);
  });

  test('la séance et la période se lisent en toutes lettres', () {
    expect(meetingDate(DateTime.utc(2027, 1, 9, 9)), 'Samedi 9 janvier, 9 h');
    expect(meetingDate(DateTime.utc(2027, 1, 9, 9, 5)),
        'Samedi 9 janvier, 9 h 05');
    expect(period(null, null), isNull);
    expect(period(DateTime(2027, 1, 1), null), 'À partir du 1er janvier 2027');
  });

  test('un titre donne un nom de fichier valable', () {
    const document = TrainingDocument(
        id: 'd',
        sessionId: 's',
        title: 'Sujet 1/2 : droit',
        kind: DocumentKind.sujet,
        extension: 'pdf');
    expect(document.fileName, 'Sujet 1 2   droit.pdf');
  });
}
