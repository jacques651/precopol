import 'dart:async';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/payment.dart';
import '../account_service.dart';
import '../app_database.dart';
import '../training_sync.dart';
import 'settings_repository.dart';

/// CRUD local du suivi des paiements.
class PaymentRepository {
  final _uuid = const Uuid();
  final _settings = SettingsRepository();

  Future<List<Payment>> all() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('payments', orderBy: 'created_at DESC');
    return rows.map(Payment.fromMap).toList();
  }

  Future<List<Payment>> allForFormateurCode(String formateurCode) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'payments',
      where: 'formateur_code = ?',
      whereArgs: [formateurCode],
      orderBy: 'created_at DESC',
    );
    return rows.map(Payment.fromMap).toList();
  }

  Future<List<Payment>> allForFormation(String formationId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'payments',
      where: 'formation_id = ?',
      whereArgs: [formationId],
      orderBy: 'created_at DESC',
    );
    return rows.map(Payment.fromMap).toList();
  }

  /// Encaissé, et attendu de tous les inscrits d'une formation payante.
  static ({double paid, double total}) formationTotals(
      List<Payment> payments, double fee, int enrolled) {
    var paid = 0.0;
    for (final payment in payments) {
      if (payment.status != 'DU') paid += payment.amount;
    }
    final expected = fee * enrolled;
    return (paid: paid, total: expected > paid ? expected : paid);
  }

  /// Versements d'un candidat pour une formation, du plus récent au plus ancien.
  Future<List<Payment>> forTraining(
      {required String participantId, required String formationId}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'payments',
      where: 'participant_id = ? AND formation_id = ? AND amount > 0',
      whereArgs: [participantId, formationId],
      orderBy: 'COALESCE(paid_at, created_at) DESC',
    );
    return rows.map(Payment.fromMap).toList();
  }

  /// Marque la ligne à envoyer. Chaque modification a sa propre marque.
  Map<String, Object?> _toSend(Payment p) =>
      {...p.toMap(), 'pending': _uuid.v4()};

  Future<Payment> add(
    Payment p, {
    String? formateurCode,
  }) async {
    final db = await AppDatabase.instance.database;
    final withId = Payment(
      id: p.id.isEmpty ? _uuid.v4() : p.id,
      participantId: p.participantId,
      formationId: p.formationId,
      participantName: p.participantName,
      amount: p.amount,
      expectedAmount: p.expectedAmount,
      formateurCode: formateurCode ?? p.formateurCode,
      method: p.method,
      status: p.status,
      period: p.period,
      note: p.note,
      paidAt: p.paidAt,
      createdAt: p.createdAt ?? DateTime.now().toIso8601String(),
    );
    await db.insert('payments', _toSend(withId));
    await _syncAccessStatus(
      db,
      participantId: withId.participantId,
      formationId: withId.formationId,
    );
    return withId;
  }

  Future<void> update(Payment p) async {
    final db = await AppDatabase.instance.database;
    final existing = await db.query(
      'payments',
      columns: ['participant_id', 'formation_id'],
      where: 'id = ?',
      whereArgs: [p.id],
      limit: 1,
    );

    await db.update('payments', _toSend(p), where: 'id = ?', whereArgs: [p.id]);

    if (existing.isNotEmpty) {
      await _syncAccessStatus(
        db,
        participantId: existing.first['participant_id'] as String?,
        formationId: existing.first['formation_id'] as String?,
      );
    }

    await _syncAccessStatus(
      db,
      participantId: p.participantId,
      formationId: p.formationId,
    );
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    final existing = await db.query(
      'payments',
      columns: ['participant_id', 'formation_id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    final formation = existing.firstOrNull?['formation_id'] as String?;
    await db.transaction((txn) async {
      await txn.delete('payments', where: 'id = ?', whereArgs: [id]);
      if (formation != null && AccountService.instance != null) {
        await txn.insert(
            'payment_deletions', {'id': id, 'formation_id': formation},
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });

    if (existing.isNotEmpty) {
      await _syncAccessStatus(
        db,
        participantId: existing.first['participant_id'] as String?,
        formationId: existing.first['formation_id'] as String?,
      );
    }
  }

  /// Totaux (encaissé / attendu) pour le tableau de bord.
  Future<({double paid, double total})> totals() async {
    final list = await all();
    return _computeTotals(list);
  }

  Future<({double paid, double total})> totalsForFormateurCode(
    String formateurCode,
  ) async {
    final list = await allForFormateurCode(formateurCode);
    return _computeTotals(list);
  }

  ({double paid, double total}) _computeTotals(List<Payment> list) {
    var paid = 0.0, total = 0.0;
    for (final p in list) {
      final expected = p.expectedAmount > 0 ? p.expectedAmount : p.amount;
      total += expected;

      if (p.status == 'PAYE' || p.status == 'PARTIEL') {
        paid += p.amount;
      }
    }
    return (paid: paid, total: total);
  }

  Future<void> _syncAccessStatus(
    dynamic db, {
    String? participantId,
    String? formationId,
  }) async {
    final participant = participantId?.trim() ?? '';
    final formation = formationId?.trim() ?? '';

    if (participant.isEmpty || formation.isEmpty) {
      return;
    }

    final formationRows = await db.query(
      'formations',
      columns: ['fee_amount'],
      where: 'id = ?',
      whereArgs: [formation],
      limit: 1,
    );

    if (formationRows.isEmpty) {
      return;
    }

    final fee = (formationRows.first['fee_amount'] as num?)?.toDouble() ?? 0;

    final enrollmentRows = await db.query(
      'formation_participants',
      columns: ['enrollment_status'],
      where: 'formation_id = ? AND participant_id = ?',
      whereArgs: [formation, participant],
      limit: 1,
    );
    final enrollmentApproved = enrollmentRows.isNotEmpty &&
        enrollmentRows.first['enrollment_status'] == 'APPROVED';
    var accessStatus = enrollmentApproved ? 'active' : 'suspended';

    if (enrollmentApproved && fee > 0) {
      final latestRows = await db.query(
        'payments',
        columns: ['status', 'amount', 'expected_amount'],
        where: '''
          participant_id = ?
          AND formation_id = ?
        ''',
        whereArgs: [
          participant,
          formation,
        ],
        orderBy: 'created_at DESC',
        limit: 1,
      );

      if (latestRows.isEmpty) {
        accessStatus = 'suspended';
      } else {
        final latest = Payment.fromMap({
          'id': '',
          'participant_id': participant,
          'formation_id': formation,
          'participant_name': '',
          'amount': latestRows.first['amount'],
          'expected_amount': latestRows.first['expected_amount'],
          'status': latestRows.first['status'],
        });

        accessStatus = latest.status == 'DU' ? 'suspended' : 'active';
      }
    }

    await db.update(
      'formation_participants',
      {
        'access_status': accessStatus,
        'access_status_v2': accessStatus == 'active' ? 'ACTIVE' : 'LOCKED',
        if (AccountService.instance != null) 'access_pending': 1,
      },
      where: '''
        formation_id = ?
        AND participant_id = ?
      ''',
      whereArgs: [
        formation,
        participant,
      ],
    );
    if (AccountService.instance != null) {
      // Hors ligne, l'envoi se fera à la prochaine mise à jour.
      unawaited(TrainingSync.instance.pull(force: true));
      return;
    }

    final selfId = await _settings.get('participant_self_id');

    if (selfId == participant) {
      await _settings.setParticipantFormationStatus(
        accessStatus == 'active' ? 'actif' : 'suspendu',
      );
    }
  }
}
