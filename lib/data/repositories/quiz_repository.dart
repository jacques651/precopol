import '../../models/content.dart';
import '../../models/enums.dart';
import '../app_database.dart';

/// Accès aux thèmes, questions et fiches (100 % offline).
class QuizRepository {
  /// Thèmes disponibles pour un cycle donné (filtre cycle_restrict).
  Future<List<Category>> categoriesForCycle(Cycle cycle,
      {int? subjectId}) async {
    final db = await AppDatabase.instance.database;
    final where =
        StringBuffer("(cycle_restrict = 'TOUS' OR cycle_restrict = ?)");
    final args = <Object?>[cycle.code];
    if (subjectId != null) {
      where.write(' AND subject_id = ?');
      args.add(subjectId);
    }
    final rows = await db.query('categories',
        where: where.toString(), whereArgs: args, orderBy: 'id');
    return rows.map(Category.fromMap).toList();
  }

  /// Série de questions (avec options) pour un thème, limitée et mélangée.
  Future<List<Question>> questionsForCategory(int categoryId,
      {int limit = 10, String concoursType = 'TOUS'}) async {
    final db = await AppDatabase.instance.database;
    final qRows = await db.query(
      'questions',
      where:
          'category_id = ? AND is_draft = 0 AND (concours_type = ? OR concours_type = ?)',
      whereArgs: [categoryId, concoursType, 'TOUS'],
      orderBy: 'RANDOM()',
      limit: limit,
    );
    return _attachOptions(qRows);
  }

  /// Questions mélangées de tous les thèmes du concours. Avec [ids], seulement
  /// celles-là : une question retirée entre-temps est ignorée.
  Future<List<Question>> questionsForCycle(Cycle cycle,
      {int? limit, List<int>? ids, String concoursType = 'TOUS'}) async {
    if (ids != null && ids.isEmpty) return const [];
    final db = await AppDatabase.instance.database;
    final qRows = await db.rawQuery('''
      SELECT q.* FROM questions q
      JOIN categories c ON c.id = q.category_id
      WHERE q.is_draft = 0
        AND c.cycle_restrict IN ('TOUS', ?)
        AND q.concours_type IN ('TOUS', ?)
        ${ids == null ? '' : 'AND q.id IN (${List.filled(ids.length, '?').join(',')})'}
      ORDER BY RANDOM() LIMIT ?
    ''', [cycle.code, concoursType, ...?ids, limit ?? -1]);
    return _attachOptions(qRows);
  }

  /// Nombre de questions publiées par thème.
  Future<Map<int, int>> questionCounts({String concoursType = 'TOUS'}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT category_id, COUNT(*) AS total FROM questions
      WHERE is_draft = 0 AND concours_type IN ('TOUS', ?)
      GROUP BY category_id
    ''', [concoursType]);
    return {
      for (final row in rows) row['category_id'] as int: row['total'] as int,
    };
  }

  /// Questions tirées sur l'ensemble d'une épreuve (pour l'examen blanc).
  Future<List<Question>> questionsForSubject(
    int subjectId, {
    int limit = 10,
    required Cycle cycle,
    String concoursType = 'TOUS',
  }) async {
    final db = await AppDatabase.instance.database;
    final qRows = await db.rawQuery('''
      SELECT q.* FROM questions q
      JOIN categories c ON c.id = q.category_id
      WHERE c.subject_id = ?
        AND q.is_draft = 0
        AND (c.cycle_restrict = 'TOUS' OR c.cycle_restrict = ?)
        AND (q.concours_type = 'TOUS' OR q.concours_type = ?)
      ORDER BY RANDOM() LIMIT ?
    ''', [subjectId, cycle.code, concoursType, limit]);
    return _attachOptions(qRows);
  }

  Future<List<Question>> _attachOptions(
      List<Map<String, Object?>> qRows) async {
    final db = await AppDatabase.instance.database;
    final questions = <Question>[];
    for (final qr in qRows) {
      final oRows = await db.query('options',
          where: 'question_id = ?', whereArgs: [qr['id']], orderBy: 'id');
      final options = oRows.map(AnswerOption.fromMap).toList();
      questions.add(Question.fromMap(qr, options: options));
    }
    return questions;
  }

  Future<List<Flashcard>> flashcardsForCycle(Cycle cycle) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'flashcards',
      where: "cycle_restrict = 'TOUS' OR cycle_restrict = ?",
      whereArgs: [cycle.code],
      orderBy: 'id',
    );
    return rows.map(Flashcard.fromMap).toList();
  }

  Future<List<Subject>> allSubjects() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('subjects', orderBy: 'id');
    return rows.map(Subject.fromMap).toList();
  }

  /// Tous les thèmes (pour l'administration), quel que soit le cycle.
  Future<List<Category>> allCategories() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('categories', orderBy: 'subject_id, id');
    return rows.map(Category.fromMap).toList();
  }

  /// Toutes les questions d'un thème (avec options), pour l'administration.
  Future<List<Question>> adminQuestionsForCategory(int categoryId) async {
    final db = await AppDatabase.instance.database;
    final qRows = await db.query('questions',
        where: 'category_id = ?', whereArgs: [categoryId], orderBy: 'id');
    return _attachOptions(qRows);
  }

  /// Crée ou met à jour une question et ses options (transaction).
  Future<void> saveQuestion({
    int? id,
    required int categoryId,
    required String text,
    required String explanation,
    required int difficulty,
    required List<Map<String, Object?>> options,
    bool isDraft = false,
    String concoursType = 'TOUS',
  }) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      int qid;
      if (id == null) {
        qid = await txn.insert('questions', {
          'category_id': categoryId,
          'question_text': text,
          'explanation': explanation,
          'difficulty': difficulty,
          'is_draft': isDraft ? 1 : 0,
          'concours_type': concoursType,
        });
      } else {
        qid = id;
        await txn.update(
          'questions',
          {
            'category_id': categoryId,
            'question_text': text,
            'explanation': explanation,
            'difficulty': difficulty,
            'is_draft': isDraft ? 1 : 0,
            'concours_type': concoursType,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        await txn.delete('options', where: 'question_id = ?', whereArgs: [id]);
      }
      for (final o in options) {
        await txn.insert('options', {
          'question_id': qid,
          'option_text': o['text'],
          'is_correct': (o['correct'] == true) ? 1 : 0,
        });
      }
    });
  }

  Future<void> deleteQuestion(int id) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.delete('options', where: 'question_id = ?', whereArgs: [id]);
      await txn.delete('questions', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> publishQuestion(int id) async {
    final db = await AppDatabase.instance.database;
    await db.update('questions', {'is_draft': 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> publishAllDrafts(int categoryId) async {
    final db = await AppDatabase.instance.database;
    await db.update('questions', {'is_draft': 0},
        where: 'category_id = ? AND is_draft = 1', whereArgs: [categoryId]);
  }

  /// Insère des questions générées par IA en tant que BROUILLONS.
  Future<int> insertDrafts(int categoryId, List<Map<String, Object?>> generated,
      {String concoursType = 'TOUS'}) async {
    final db = await AppDatabase.instance.database;
    var n = 0;
    await db.transaction((txn) async {
      for (final g in generated) {
        final qid = await txn.insert('questions', {
          'category_id': categoryId,
          'question_text': g['question'],
          'explanation': g['explanation'] ?? '',
          'difficulty': g['difficulty'] ?? 1,
          'is_draft': 1,
          'concours_type': concoursType,
        });
        final opts = (g['options'] as List?) ?? const [];
        final correct = (g['correct_index'] as int?) ?? 0;
        for (var i = 0; i < opts.length; i++) {
          await txn.insert('options', {
            'question_id': qid,
            'option_text': '${opts[i]}',
            'is_correct': i == correct ? 1 : 0,
          });
        }
        n++;
      }
    });
    return n;
  }
}
