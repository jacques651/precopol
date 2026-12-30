import '../../models/formation.dart';
import '../../models/formation_participant.dart';
import '../app_database.dart';

class CandidateTraining {
  final Formation formation;
  final FormationParticipant enrollment;
  const CandidateTraining({required this.formation, required this.enrollment});
}

/// Liste durable des formations : le candidat peut en suivre plusieurs.
class CandidateTrainingRepository {
  Future<List<CandidateTraining>> allForParticipant(
      String participantId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT f.*, fp.id AS fp_id, fp.participant_id, fp.enrollment_status,
        fp.access_status_v2, fp.decision_note, fp.joined_at, fp.updated_at
      FROM formations f INNER JOIN formation_participants fp ON fp.formation_id = f.id
      WHERE fp.participant_id = ? ORDER BY fp.joined_at DESC
    ''', [participantId]);
    return rows.map((row) {
      return CandidateTraining(
        formation: Formation.fromMap(row),
        enrollment: FormationParticipant.fromMap({
          'id': row['fp_id'],
          'formation_id': row['id'],
          'participant_id': row['participant_id'],
          'enrollment_status': row['enrollment_status'],
          'access_status_v2': row['access_status_v2'],
          'decision_note': row['decision_note'],
          'joined_at': row['joined_at'],
          'updated_at': row['updated_at'],
        }),
      );
    }).toList();
  }
}
