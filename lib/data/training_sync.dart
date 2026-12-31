import 'package:sqflite/sqflite.dart';

import '../models/account.dart';
import '../models/enums.dart';
import '../utils/app_logger.dart';
import 'account_service.dart';
import 'app_database.dart';

/// Copie sur l'appareil les sessions et les demandes gardées par le serveur.
///
/// Le serveur décide ; la copie locale permet de lire les écrans sans réseau.
/// Seuls les paiements saisis par le formateur, même hors ligne, et l'accès qui
/// en découle remontent vers le serveur (`pending` et `access_pending`).
class TrainingSync {
  TrainingSync._();
  static final TrainingSync instance = TrainingSync._();

  static const _freshFor = Duration(seconds: 15);

  Future<void> _queue = Future<void>.value();
  DateTime? _lastPull;
  String? _lastAccount;

  /// Vrai si la copie locale a pu être mise à jour. N'échoue jamais : hors
  /// ligne, les écrans gardent la dernière copie.
  Future<bool> pull({bool force = false}) async {
    try {
      return await refresh(force: force);
    } on AccountException {
      return false;
    } catch (error, stackTrace) {
      logRecoverableError('training_sync', error, stackTrace);
      return false;
    }
  }

  /// Comme [pull], mais signale une coupure à l'appelant.
  Future<bool> refresh({bool force = true}) {
    final result = _queue.then((_) => _refresh(force));
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<bool> _refresh(bool force) async {
    final service = AccountService.instance;
    final me = await service?.cached();
    if (service == null || me == null) return false;
    final last = _lastPull;
    if (!force &&
        _lastAccount == me.id &&
        last != null &&
        DateTime.now().difference(last) < _freshFor) {
      return false;
    }
    final db = await AppDatabase.instance.database;
    await _pushAccess(db, service);
    await _pushPayments(db, service, me);
    final data = await service.trainings();
    await db.transaction((txn) async {
      final trainers = <String, String>{};
      for (final row in data.sessions) {
        final trainer = row['trainer_id'] as String;
        trainers[row['id'] as String] = trainer;
        await _upsert(txn, 'formations', row['id'] as String, {
          'formateur_code': trainer,
          'code': row['code'],
          'name': row['name'],
          'concours_type': row['concours_type'],
          'cycle': row['cycle'],
          'fee_amount': (row['fee_amount'] as num?)?.toDouble() ?? 0,
          'session_status': row['status'],
          'center': row['center'],
          'starts_at': row['starts_on'],
          'ends_at': row['ends_on'],
          'next_meeting_at': row['next_meeting_at'],
          'listed': row['listed'] == true ? 1 : 0,
          'active': row['status'] == 'ARCHIVED' ? 0 : 1,
          'created_at': row['created_at'],
        });
      }
      final received = <String>{};
      for (final row in data.enrollments) {
        final trainer = trainers[row['session_id']];
        // Session créée entre les deux lectures : prochaine mise à jour.
        if (trainer == null) continue;
        received.add(row['id'] as String);
        await _applyEnrollment(txn, row, trainer);
      }
      await _applyPayments(txn, data, trainers, me);
      // Compte supprimé : son inscription disparaît chez le formateur.
      for (final MapEntry(key: session, value: trainer) in trainers.entries) {
        if (trainer != me.id) continue;
        for (final row in await txn.query('formation_participants',
            columns: ['id'], where: 'formation_id = ?', whereArgs: [session])) {
          if (!received.contains(row['id'])) {
            await txn.delete('formation_participants',
                where: 'id = ?', whereArgs: [row['id']]);
          }
        }
      }
    });
    _lastPull = DateTime.now();
    _lastAccount = me.id;
    return true;
  }

  Future<void> _applyEnrollment(
      Transaction txn, Map<String, dynamic> row, String trainer) async {
    final candidate = row['candidate_id'] as String;
    final approved = row['status'] == 'APPROVED';
    final known = await txn
        .query('participants', where: 'id = ?', whereArgs: [candidate]);
    if (known.isEmpty) {
      await txn.insert('participants', {
        'id': candidate,
        'name': row['candidate_name'],
        'cycle': row['candidate_cycle'],
        'concours_type': row['candidate_type'] ?? 'PRO',
        // La liste des participants ne montre que les inscriptions validées.
        'formateur_code': approved ? trainer : null,
        'created_at': row['requested_at'],
      });
    } else if (approved && known.first['formateur_code'] == null) {
      await txn.update('participants', {'formateur_code': trainer},
          where: 'id = ?', whereArgs: [candidate]);
    }

    final local = await txn.query('formation_participants',
        columns: ['access_pending'], where: 'id = ?', whereArgs: [row['id']]);
    // Paiement enregistré pendant la lecture : son accès n'est pas écrasé.
    final keepAccess =
        local.isNotEmpty && local.first['access_pending'] == 1 && approved;
    await _upsert(txn, 'formation_participants', row['id'] as String, {
      'formation_id': row['session_id'],
      'participant_id': candidate,
      'status': switch (row['status']) {
        'APPROVED' => 'active',
        'PENDING' => 'pending',
        _ => 'removed',
      },
      'enrollment_status': row['status'],
      if (!keepAccess) ...{
        'access_status': row['access'] == 'LOCKED' ? 'suspended' : 'active',
        'access_status_v2': row['access'],
      },
      'joined_at': row['requested_at'],
      'updated_at': row['updated_at'],
    });
  }

  Future<void> _applyPayments(Transaction txn, TrainingRows data,
      Map<String, String> trainers, Account me) async {
    final enrollments = {for (final row in data.enrollments) row['id']: row};
    final deleted = {
      for (final row in await txn.query('payment_deletions')) row['id']
    };
    final pending = {
      for (final row in await txn.query('payments',
          columns: ['id'], where: 'pending IS NOT NULL'))
        row['id']
    };
    final received = <Object?>{};
    for (final row in data.payments) {
      final id = row['id'] as String;
      final enrollment = enrollments[row['enrollment_id']];
      final trainer = trainers[enrollment?['session_id']];
      received.add(id);
      // Modifié ou supprimé ici entre-temps : la version locale partira.
      if (enrollment == null ||
          trainer == null ||
          pending.contains(id) ||
          deleted.contains(id)) {
        continue;
      }
      // La note du formateur reste sur son appareil.
      await _upsert(txn, 'payments', id, {
        'participant_id': enrollment['candidate_id'],
        'formation_id': enrollment['session_id'],
        'participant_name': enrollment['candidate_name'],
        'formateur_code': trainer,
        'amount': (row['amount'] as num).toDouble(),
        'expected_amount': (row['expected_amount'] as num).toDouble(),
        'status': row['status'],
        'method': row['method'],
        'period': row['period'],
        'paid_at': row['paid_at'],
        'created_at': row['created_at'],
        'pending': null,
      });
    }
    // Supprimé par le formateur sur un autre appareil.
    for (final row in await txn.query('payments',
        columns: ['id', 'formation_id', 'participant_id'],
        where: 'pending IS NULL')) {
      final trainer = trainers[row['formation_id']];
      final mine = trainer == me.id || row['participant_id'] == me.id;
      if (trainer != null && mine && !received.contains(row['id'])) {
        await txn.delete('payments', where: 'id = ?', whereArgs: [row['id']]);
      }
    }
  }

  /// Envoie seulement les paiements des sessions de ce compte : sur un appareil
  /// partagé, ceux d'un autre formateur attendent son retour.
  Future<void> _pushPayments(
      Database db, AccountService service, Account me) async {
    final all = me.role == UserRole.admin ? 1 : 0;
    for (final row in await db.rawQuery('''
      SELECT d.id FROM payment_deletions d
      INNER JOIN formations f ON f.id = d.formation_id
      WHERE f.formateur_code = ? OR ? = 1
    ''', [me.id, all])) {
      try {
        await service.deleteTrainingPayment(row['id'] as String);
      } on AccountException catch (error) {
        if (error.offline) rethrow;
      }
      await db
          .delete('payment_deletions', where: 'id = ?', whereArgs: [row['id']]);
    }
    for (final row in await db.rawQuery('''
      SELECT p.*, fp.id AS enrollment_id FROM payments p
      INNER JOIN formations f ON f.id = p.formation_id
      INNER JOIN formation_participants fp
        ON fp.formation_id = p.formation_id
        AND fp.participant_id = p.participant_id
      WHERE p.pending IS NOT NULL AND p.pending <> 'REFUSE'
        AND (f.formateur_code = ? OR ? = 1)
    ''', [me.id, all])) {
      String? next;
      try {
        await service.saveTrainingPayment({
          'id': row['id'],
          'enrollment_id': row['enrollment_id'],
          'amount': row['amount'],
          'expected_amount': row['expected_amount'],
          'status': row['status'],
          'method': row['method'],
          'period': row['period'],
          'paid_at': _utc(row['paid_at']),
          'created_at': _utc(row['created_at']),
        });
      } on AccountException catch (error) {
        if (error.offline) rethrow;
        // Reste sur l'appareil, et repart après une modification.
        next = 'REFUSE';
      }
      // Modifié pendant l'envoi : sa nouvelle marque est gardée.
      await db.update('payments', {'pending': next},
          where: 'id = ? AND pending = ?',
          whereArgs: [row['id'], row['pending']]);
    }
  }

  static String? _utc(Object? date) =>
      DateTime.tryParse((date as String?) ?? '')?.toUtc().toIso8601String();

  Future<void> _pushAccess(Database db, AccountService service) async {
    for (final row in await db.query('formation_participants',
        where: 'access_pending = 1')) {
      final access = row['access_status_v2'];
      try {
        await service.setTrainingAccess(row['id'] as String,
            opensAccess: access == 'ACTIVE');
      } on AccountException catch (error) {
        if (error.offline) rethrow;
        // Refusé (autre compte, inscription retirée) : ne pas insister.
      }
      // Un paiement saisi entre-temps garde son propre envoi.
      await db.update('formation_participants', {'access_pending': 0},
          where: 'id = ? AND access_status_v2 = ?',
          whereArgs: [row['id'], access]);
    }
  }

  /// Sans `REPLACE`, qui effacerait en cascade les lignes liées.
  static Future<void> _upsert(Transaction txn, String table, String id,
      Map<String, Object?> values) async {
    final count =
        await txn.update(table, values, where: 'id = ?', whereArgs: [id]);
    if (count == 0) await txn.insert(table, {'id': id, ...values});
  }
}
