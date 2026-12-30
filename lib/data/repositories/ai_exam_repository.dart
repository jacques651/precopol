import '../../models/ai_generated_exam.dart';
import '../app_database.dart';

/// Sujets inédits générés par l'IA et sauvegardés localement.
class AiExamRepository {
  Future<void> save(AiGeneratedExam e) async {
    final db = await AppDatabase.instance.database;
    await db.insert('ai_generated_exams', e.toMap());
  }

  Future<List<AiGeneratedExam>> forUser(String userId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('ai_generated_exams',
        where: 'user_id = ?', whereArgs: [userId], orderBy: 'created_at DESC');
    return rows.map(AiGeneratedExam.fromMap).toList();
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('ai_generated_exams', where: 'id = ?', whereArgs: [id]);
  }
}
