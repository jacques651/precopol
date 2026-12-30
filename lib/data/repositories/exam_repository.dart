import 'package:uuid/uuid.dart';

import '../../models/exam.dart';
import '../app_database.dart';

/// Persistance des sessions d'examen blanc.
class ExamRepository {
  final _uuid = const Uuid();

  String newId() => _uuid.v4();

  /// Enregistre une session complète et ses résultats par épreuve.
  Future<void> saveSession(ExamSession session) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.insert('exam_sessions', {
        'id': session.id,
        'user_id': session.userId,
        'cycle': session.cycle,
        'started_at': session.startedAt.toIso8601String(),
        'finished_at': session.finishedAt?.toIso8601String(),
        'global_score': session.globalScore,
        'is_eliminated': session.isEliminated ? 1 : 0,
        'mention': session.mention,
      });
      for (final r in session.results) {
        await txn.insert('exam_results', {
          'id': r.id,
          'session_id': session.id,
          'subject_id': r.subjectId,
          'score': r.score,
          'coefficient': r.coefficient,
          'is_eliminatory': r.isEliminatory ? 1 : 0,
        });
      }
    });
  }
}
