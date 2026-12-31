import 'package:uuid/uuid.dart';

import '../../models/enums.dart';
import '../../models/progress.dart';
import '../app_database.dart';

/// Mise à jour et lecture du suivi de progression (table user_progress).
class ProgressRepository {
  final _uuid = const Uuid();

  /// Enregistre le résultat d'une série de QCM pour un thème.
  Future<void> recordBatch({
    required String userId,
    required int categoryId,
    required int answered,
    required int correct,
  }) async {
    final db = await AppDatabase.instance.database;
    final existing = await db.query('user_progress',
        where: 'user_id = ? AND category_id = ?',
        whereArgs: [userId, categoryId]);

    if (existing.isEmpty) {
      final rate = answered == 0 ? 0.0 : correct / answered * 100;
      await db.insert('user_progress', {
        'id': _uuid.v4(),
        'user_id': userId,
        'category_id': categoryId,
        'questions_answered': answered,
        'correct_answers': correct,
        'success_rate': rate,
        'last_practiced_at': DateTime.now().toIso8601String(),
      });
    } else {
      final row = existing.first;
      final newAnswered = (row['questions_answered'] as int) + answered;
      final newCorrect = (row['correct_answers'] as int) + correct;
      final rate = newAnswered == 0 ? 0.0 : newCorrect / newAnswered * 100;
      await db.update(
        'user_progress',
        {
          'questions_answered': newAnswered,
          'correct_answers': newCorrect,
          'success_rate': rate,
          'last_practiced_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  /// Résultats par thème, limités aux thèmes du concours si [cycle] est donné.
  Future<List<CategoryProgress>> progressForUser(String userId,
      {Cycle? cycle}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT c.id AS category_id, c.name AS name,
             COALESCE(up.questions_answered, 0)
               + COALESCE(rp.answered, 0) AS questions_answered,
             COALESCE(up.correct_answers, 0)
               + COALESCE(rp.correct, 0) AS correct_answers,
             up.last_practiced_at AS last_practiced_at
      FROM categories c
      LEFT JOIN user_progress up
        ON up.category_id = c.id AND up.user_id = ?
      LEFT JOIN remote_progress rp
        ON rp.category_id = c.id AND rp.user_id = ?
      ${cycle == null ? '' : "WHERE c.cycle_restrict IN ('TOUS', ?)"}
      ORDER BY c.id
    ''', [userId, userId, if (cycle != null) cycle.code]);
    return rows.map(CategoryProgress.fromMap).toList();
  }
}
