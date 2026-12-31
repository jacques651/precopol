import 'package:uuid/uuid.dart';

import '../../models/enums.dart';
import '../../models/formation.dart';
import '../../models/formation_participant.dart';
import '../../models/participant.dart';
import '../account_service.dart';
import '../app_database.dart';
import '../training_sync.dart';
import 'formation_repository.dart';
import 'settings_repository.dart';

/// Référentiel des demandes et accès aux sessions encadrées.
class FormationParticipantRepository {
  final _uuid = const Uuid();
  final _settings = SettingsRepository();

  /// Demande envoyée au serveur, qui connaît toutes les sessions.
  Future<void> requestOnline(String code) async {
    await AccountService.instance!.requestTraining(code);
    await TrainingSync.instance.refresh();
  }

  /// Demande faite depuis « Autres formations ouvertes », sans code.
  Future<void> requestListed(String sessionId) async {
    await AccountService.instance!.requestOpenTraining(sessionId);
    await TrainingSync.instance.refresh();
  }

  Future<FormationParticipant> requestEnrollment({
    required Formation formation,
    required String participantId,
  }) async {
    if (!formation.acceptsEnrollments) {
      throw StateError('Cette session n’accepte pas de nouvelles demandes.');
    }
    final db = await AppDatabase.instance.database;
    final existing = await db.query(
      'formation_participants',
      where: 'formation_id = ? AND participant_id = ?',
      whereArgs: [formation.id, participantId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final row = existing.first;
      final status = TrainingEnrollmentStatusX.fromCode(
          row['enrollment_status'] as String?);
      if (status == TrainingEnrollmentStatus.pending ||
          status == TrainingEnrollmentStatus.approved) {
        return FormationParticipant.fromMap(row);
      }
      await db.update(
        'formation_participants',
        {
          'status': 'pending',
          'enrollment_status': TrainingEnrollmentStatus.pending.code,
          'access_status': 'suspended',
          'access_status_v2': TrainingAccessStatus.locked.code,
          'decision_note': null,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
      final updated = await db.query('formation_participants',
          where: 'id = ?', whereArgs: [row['id']]);
      return FormationParticipant.fromMap(updated.first);
    }
    final now = DateTime.now().toIso8601String();
    final id = _uuid.v4();
    await db.insert('formation_participants', {
      'id': id,
      'formation_id': formation.id,
      'participant_id': participantId,
      'status': 'pending',
      'access_status': 'suspended',
      'enrollment_status': TrainingEnrollmentStatus.pending.code,
      'access_status_v2': TrainingAccessStatus.locked.code,
      'joined_at': now,
      'updated_at': now,
    });
    return FormationParticipant(
      id: id,
      formationId: formation.id,
      participantId: participantId,
      joinedAt: now,
      updatedAt: now,
    );
  }

  Future<void> reviewEnrollment({
    required String enrollmentId,
    required bool approved,
    String? note,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT fp.participant_id, f.id AS formation_id, f.fee_amount
      FROM formation_participants fp
      INNER JOIN formations f ON f.id = fp.formation_id
      WHERE fp.id = ?
      LIMIT 1
    ''', [enrollmentId]);
    if (rows.isEmpty) throw StateError('Demande introuvable.');
    final row = rows.first;
    final participantId = row['participant_id'] as String;
    final formationId = row['formation_id'] as String;
    final fee = (row['fee_amount'] as num?)?.toDouble() ?? 0;
    final hasPayment = fee <= 0 ||
        (await db.query(
          'payments',
          where:
              '''participant_id = ? AND formation_id = ? AND status IN ('PAYE', 'PARTIEL')''',
          whereArgs: [participantId, formationId],
          limit: 1,
        ))
            .isNotEmpty;
    final service = AccountService.instance;
    if (service != null) {
      await service.reviewTraining(enrollmentId,
          approved: approved, opensAccess: approved && hasPayment);
      await TrainingSync.instance.refresh();
      return;
    }
    final access = !approved
        ? TrainingAccessStatus.locked
        : (hasPayment
            ? TrainingAccessStatus.active
            : TrainingAccessStatus.locked);
    await db.update(
      'formation_participants',
      {
        'status': approved ? 'active' : 'removed',
        'enrollment_status': approved
            ? TrainingEnrollmentStatus.approved.code
            : TrainingEnrollmentStatus.refused.code,
        'access_status':
            access == TrainingAccessStatus.active ? 'active' : 'suspended',
        'access_status_v2': access.code,
        'decision_note': note?.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [enrollmentId],
    );
    final selfId = await _settings.get('participant_self_id');
    if (selfId == participantId) {
      await _settings.setParticipantFormationStatus(
        !approved
            ? 'refuse'
            : (access == TrainingAccessStatus.active ? 'actif' : 'accepte'),
      );
    }
  }

  Future<void> cancelEnrollment(String enrollmentId) async {
    final service = AccountService.instance;
    if (service != null) {
      await service.cancelTraining(enrollmentId);
      await TrainingSync.instance.refresh();
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.update(
      'formation_participants',
      {
        'status': 'removed',
        'enrollment_status': TrainingEnrollmentStatus.cancelled.code,
        'access_status': 'suspended',
        'access_status_v2': TrainingAccessStatus.locked.code,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [enrollmentId],
    );
  }

  Future<List<FormationParticipant>> enrollmentsForFormation(
      String formationId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('formation_participants',
        where: 'formation_id = ?',
        whereArgs: [formationId],
        orderBy: 'joined_at DESC');
    return rows.map(FormationParticipant.fromMap).toList();
  }

  Future<FormationParticipant?> enrollmentFor(
      {required String formationId, required String participantId}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('formation_participants',
        where: 'formation_id = ? AND participant_id = ?',
        whereArgs: [formationId, participantId],
        limit: 1);
    return rows.isEmpty ? null : FormationParticipant.fromMap(rows.first);
  }

  Future<int> pendingCountForFormateur(String formateurCode) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT COUNT(*) AS total
      FROM formation_participants fp
      INNER JOIN formations f ON f.id = fp.formation_id
      WHERE f.formateur_code = ? AND fp.enrollment_status = 'PENDING'
    ''', [formateurCode]);
    return (rows.first['total'] as int?) ?? 0;
  }

  Future<String?> firstPendingFormationIdForFormateur(
      String formateurCode) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT fp.formation_id
      FROM formation_participants fp
      INNER JOIN formations f ON f.id = fp.formation_id
      WHERE f.formateur_code = ? AND fp.enrollment_status = 'PENDING'
      ORDER BY fp.joined_at ASC
      LIMIT 1
    ''', [formateurCode]);
    return rows.isEmpty ? null : rows.first['formation_id'] as String?;
  }

  Future<void> add(
      {required String formationId,
      required String participantId,
      String accessStatus = 'active'}) async {
    final formation = await FormationRepository().findById(formationId);
    if (formation == null) {
      throw StateError('Session introuvable.');
    }
    final enrollment = await requestEnrollment(
        formation: formation, participantId: participantId);
    if (accessStatus == 'active') {
      await reviewEnrollment(enrollmentId: enrollment.id, approved: true);
    }
  }

  Future<bool> isMember(
      {required String formationId, required String participantId}) async {
    final enrollment = await enrollmentFor(
        formationId: formationId, participantId: participantId);
    return enrollment?.canUsePrivateSpace ?? false;
  }

  Future<void> remove(
      {required String formationId, required String participantId}) async {
    final enrollment = await enrollmentFor(
        formationId: formationId, participantId: participantId);
    if (enrollment != null) await cancelEnrollment(enrollment.id);
  }

  Future<List<Participant>> participantsOf(String formationId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT p.* FROM participants p
      INNER JOIN formation_participants fp ON fp.participant_id = p.id
      WHERE fp.formation_id = ? AND fp.enrollment_status = 'APPROVED'
      ORDER BY p.name COLLATE NOCASE ASC
    ''', [formationId]);
    return rows.map(Participant.fromMap).toList();
  }

  Future<Formation?> joinFormation(
      {required String code,
      required String participantId,
      String accessStatus = 'active'}) async {
    final formation = await FormationRepository().findByCode(code);
    if (formation == null) return null;
    await add(
        formationId: formation.id,
        participantId: participantId,
        accessStatus: accessStatus);
    return formation;
  }

  Future<List<({FormationParticipant enrollment, Participant participant})>>
      enrollmentDetails(
    String formationId,
  ) async {
    final db = await AppDatabase.instance.database;
    final enrollmentRows = await db.query(
      'formation_participants',
      where: 'formation_id = ?',
      whereArgs: [formationId],
      orderBy: 'joined_at DESC',
    );
    final details =
        <({FormationParticipant enrollment, Participant participant})>[];
    for (final row in enrollmentRows) {
      final participantRows = await db.query(
        'participants',
        where: 'id = ?',
        whereArgs: [row['participant_id']],
        limit: 1,
      );
      if (participantRows.isNotEmpty) {
        details.add((
          enrollment: FormationParticipant.fromMap(row),
          participant: Participant.fromMap(participantRows.first),
        ));
      }
    }
    return details;
  }
}
