import 'package:uuid/uuid.dart';

import '../../models/account.dart';
import '../../models/app_user.dart';
import '../../models/enums.dart';
import 'package:sqflite/sqflite.dart';

import '../app_database.dart';
import 'study_repository.dart';

/// Accès aux données utilisateur (profil local).
class UserRepository {
  final _uuid = const Uuid();

  Future<AppUser?> currentUser() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('users', limit: 1);
    if (rows.isEmpty) return null;
    return AppUser.fromMap(rows.first);
  }

  /// Crée ou met à jour le profil (cycle + type de concours).
  Future<AppUser> saveProfile(Cycle cycle, ConcoursType type,
      {String name = 'Candidat'}) async {
    final db = await AppDatabase.instance.database;
    final existing = await currentUser();
    if (existing == null) {
      final user =
          AppUser(id: _uuid.v4(), name: name, cycle: cycle, concoursType: type);
      await db.insert('users', user.toMap());
      return user;
    }
    final updated = AppUser(
      id: existing.id,
      name: existing.name,
      email: existing.email,
      cycle: cycle,
      concoursType: type,
    );
    await db.update('users', updated.toMap(),
        where: 'id = ?', whereArgs: [existing.id]);
    return updated;
  }

  Future<AppUser> saveCycle(Cycle cycle, {String name = 'Candidat'}) =>
      saveProfile(cycle, ConcoursType.professionnel, name: name);

  /// Tables dont les lignes appartiennent à un utilisateur.
  static const _ownedTables = [
    'exam_sessions',
    'ai_generated_exams',
    'premium_subscriptions',
    'trainer_applications',
  ];

  /// Utilise le compte connecté comme profil de l'appareil.
  ///
  /// Un profil créé sans compte lui est rattaché, avec ses résultats. Celui
  /// d'un AUTRE compte ([previousAccountId]) reste séparé.
  Future<AppUser> adopt(Account account, {String? previousAccountId}) async {
    final user = AppUser(
      id: account.id,
      name: account.name,
      email: account.email,
      cycle: account.cycle,
      concoursType: account.concoursType,
    );
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final rows = await txn.query('users', limit: 1);
      final localId = rows.isEmpty ? null : rows.first['id'] as String;
      if (localId != null &&
          localId != account.id &&
          localId != previousAccountId) {
        for (final table in _ownedTables) {
          await txn.update(table, {'user_id': account.id},
              where: 'user_id = ?', whereArgs: [localId]);
        }
        await _mergeProgress(txn, from: localId, to: account.id);
        await StudyRepository.move(txn, from: localId, to: account.id);
      }
      await txn.delete('users');
      await txn.insert('users', user.toMap());
    });
    return user;
  }

  /// Additionne les résultats, car il n'existe qu'une ligne par thème.
  Future<void> _mergeProgress(Transaction txn,
      {required String from, required String to}) async {
    final rows = await txn
        .query('user_progress', where: 'user_id = ?', whereArgs: [from]);
    for (final row in rows) {
      final existing = await txn.query('user_progress',
          where: 'user_id = ? AND category_id = ?',
          whereArgs: [to, row['category_id']]);
      if (existing.isEmpty) {
        await txn.update('user_progress', {'user_id': to},
            where: 'id = ?', whereArgs: [row['id']]);
        continue;
      }
      final other = existing.first;
      final answered = (row['questions_answered'] as int) +
          (other['questions_answered'] as int);
      final correct =
          (row['correct_answers'] as int) + (other['correct_answers'] as int);
      final dates = [row['last_practiced_at'], other['last_practiced_at']]
          .whereType<String>()
          .toList()
        ..sort();
      await txn.update(
        'user_progress',
        {
          'questions_answered': answered,
          'correct_answers': correct,
          'success_rate': answered == 0 ? 0.0 : correct / answered * 100,
          'last_practiced_at': dates.isEmpty ? null : dates.last,
        },
        where: 'id = ?',
        whereArgs: [other['id']],
      );
      await txn
          .delete('user_progress', where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  /// Efface de l'appareil les résultats d'un compte supprimé.
  Future<void> erase(String userId) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.delete('exam_results',
          where:
              'session_id IN (SELECT id FROM exam_sessions WHERE user_id = ?)',
          whereArgs: [userId]);
      for (final table in [
        ..._ownedTables,
        'user_progress',
        'remote_progress'
      ]) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
      await StudyRepository.erase(txn, userId);
      await txn.delete('users', where: 'id = ?', whereArgs: [userId]);
    });
  }

  /// Efface le profil local (déconnexion / changement d'identité).
  Future<void> clear() async {
    final db = await AppDatabase.instance.database;
    await db.delete('users');
  }
}
