import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../models/study.dart';
import '../../utils/app_logger.dart';
import '../app_database.dart';

/// Carnet de révision, gardé sur l'appareil : une ligne de réglage par
/// utilisateur.
class StudyRepository {
  static String _key(String userId) => 'study_$userId';

  /// Une écriture relit le carnet : elles passent donc l'une après l'autre.
  static Future<void> _queue = Future<void>.value();

  Future<StudyLog> load(String userId) async =>
      _read(await AppDatabase.instance.database, userId);

  Future<void> setExamDate(String userId, DateTime? date) =>
      _update(userId, (log) => log.withExamDate(date));

  Future<void> savePlan(String userId, StudyPlan plan) =>
      _update(userId, (log) => log.withPlan(plan));

  /// [answers] donne, pour chaque question, si la réponse était bonne.
  Future<void> record(String userId, String activity,
          {StudyResult? result,
          Map<int, bool> answers = const {},
          List<String> also = const []}) =>
      _update(userId, (log) {
        final now = DateTime.now();
        var next = log.withAnswers(answers).withActivity(activity, now, result);
        for (final other in also) {
          next = next.withActivity(other, now);
        }
        return next;
      });

  Future<void> _update(String userId, StudyLog Function(StudyLog) change) {
    final done = _queue.then((_) async {
      final db = await AppDatabase.instance.database;
      await _write(db, userId, change(await _read(db, userId)));
    });
    _queue = done.catchError((_) {});
    return done;
  }

  static Future<StudyLog> _read(DatabaseExecutor db, String userId) async {
    final rows = await db.query('app_settings',
        where: 'key = ?', whereArgs: [_key(userId)], limit: 1);
    if (rows.isEmpty) return const StudyLog();
    try {
      return StudyLog.fromJson(
          (jsonDecode(rows.first['value'] as String) as Map)
              .cast<String, Object?>());
    } catch (error, stackTrace) {
      // Un carnet illisible ne doit pas empêcher de réviser.
      logRecoverableError('study_repository', error, stackTrace);
      return const StudyLog();
    }
  }

  static Future<void> _write(
          DatabaseExecutor db, String userId, StudyLog log) =>
      db.insert(
        'app_settings',
        {'key': _key(userId), 'value': jsonEncode(log.toJson())},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  /// Rattache le carnet d'un profil local au compte qui vient de l'adopter.
  static Future<void> move(DatabaseExecutor db,
      {required String from, required String to}) async {
    await _write(db, to, (await _read(db, to)).merge(await _read(db, from)));
    await erase(db, from);
  }

  static Future<void> erase(DatabaseExecutor db, String userId) =>
      db.delete('app_settings', where: 'key = ?', whereArgs: [_key(userId)]);
}
