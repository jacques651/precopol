import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../models/enums.dart';
import '../../models/formation.dart';
import '../account_service.dart';
import '../app_database.dart';
import '../training_sync.dart';

/// Référentiel local des sessions de formation encadrée.
class FormationRepository {
  final _uuid = const Uuid();
  final _rnd = Random.secure();

  static const _chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  String _randomBlock(int length) => List.generate(
        length,
        (_) => _chars[_rnd.nextInt(_chars.length)],
      ).join();

  Future<List<Formation>> all() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('formations', orderBy: 'created_at DESC');
    return rows.map(Formation.fromMap).toList();
  }

  Future<List<Formation>> allForFormateur(String formateurCode) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'formations',
      where: 'formateur_code = ?',
      whereArgs: [formateurCode],
      orderBy: 'created_at DESC',
    );
    return rows.map(Formation.fromMap).toList();
  }

  Future<List<Formation>> discoverableFor({
    required String concoursType,
    String? cycle,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'formations',
      where: '''
        active = 1
        AND session_status = 'OPEN'
        AND concours_type = ?
        AND (cycle IS NULL OR cycle = '' OR cycle = ?)
      ''',
      whereArgs: [concoursType, cycle],
      orderBy: 'created_at DESC',
    );
    return rows.map(Formation.fromMap).toList();
  }

  Future<Formation?> findById(String id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('formations', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Formation.fromMap(rows.first);
  }

  Future<Formation?> findByCode(String code) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'formations',
      where: 'UPPER(code) = ? AND active = 1',
      whereArgs: [code.trim().toUpperCase()],
      limit: 1,
    );
    return rows.isEmpty ? null : Formation.fromMap(rows.first);
  }

  Future<Formation> create({
    required String formateurCode,
    required String name,
    String? description,
    double feeAmount = 0,
    String? cycle,
    String concoursType = 'PRO',
    TrainingSessionStatus sessionStatus = TrainingSessionStatus.draft,
    String? startsAt,
    String? endsAt,
    int? capacity,
  }) async {
    final service = AccountService.instance;
    if (service != null) {
      final id = await service.createTrainingSession(
        name: name,
        concoursType: concoursType,
        cycle: cycle,
        feeAmount: feeAmount,
      );
      await TrainingSync.instance.refresh();
      return (await findById(id))!;
    }
    final db = await AppDatabase.instance.database;
    var code = '';
    for (var i = 0; i < 30; i++) {
      code = 'FORM-${_randomBlock(4)}-${_randomBlock(4)}';
      final exists = await db.query(
        'formations',
        columns: ['id'],
        where: 'UPPER(code) = ?',
        whereArgs: [code],
        limit: 1,
      );
      if (exists.isEmpty) break;
    }
    final formation = Formation(
      id: _uuid.v4(),
      formateurCode: formateurCode,
      code: code,
      name: name.trim(),
      description: description?.trim(),
      feeAmount: feeAmount,
      cycle: cycle,
      concoursType: concoursType,
      sessionStatus: sessionStatus,
      startsAt: startsAt,
      endsAt: endsAt,
      capacity: capacity,
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.insert('formations', formation.toMap());
    return formation;
  }

  Future<void> setSessionStatus(
    String id,
    TrainingSessionStatus next,
  ) async {
    final current = await findById(id);
    if (current == null) throw StateError('Session introuvable.');
    if (!_canTransition(current.sessionStatus, next)) {
      throw StateError(
          'Transition ${current.sessionStatus.label} -> ${next.label} impossible.');
    }
    final service = AccountService.instance;
    if (service != null) {
      await service.setTrainingSessionStatus(id, next.code);
      await TrainingSync.instance.refresh();
      return;
    }
    final db = await AppDatabase.instance.database;
    await db.update(
      'formations',
      {
        'session_status': next.code,
        'active': next == TrainingSessionStatus.archived ? 0 : 1
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (next == TrainingSessionStatus.closed ||
        next == TrainingSessionStatus.archived) {
      await db.update(
        'formation_participants',
        {
          'access_status_v2': TrainingAccessStatus.readOnly.code,
          'access_status': 'active',
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: "formation_id = ? AND enrollment_status = 'APPROVED'",
        whereArgs: [id],
      );
    }
  }

  /// Informations pratiques et annonce aux candidats. Demande une connexion.
  Future<void> setDetails(
    String id, {
    required bool listed,
    String? center,
    DateTime? startsOn,
    DateTime? endsOn,
    DateTime? nextMeetingAt,
  }) async {
    String? day(DateTime? date) => date?.toIso8601String().substring(0, 10);
    final service = AccountService.instance;
    if (service == null) {
      final db = await AppDatabase.instance.database;
      await db.update(
          'formations',
          {
            'listed': listed ? 1 : 0,
            'center': center,
            'starts_at': day(startsOn),
            'ends_at': day(endsOn),
            'next_meeting_at': nextMeetingAt?.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id]);
      return;
    }
    await service.setTrainingDetails(id, {
      'listed': listed,
      'center': center,
      'starts_on': day(startsOn),
      'ends_on': day(endsOn),
      'next_meeting_at': nextMeetingAt?.toIso8601String(),
    });
    await TrainingSync.instance.refresh();
  }

  bool _canTransition(TrainingSessionStatus from, TrainingSessionStatus to) {
    if (from == to) return true;
    return switch (from) {
      TrainingSessionStatus.draft => to == TrainingSessionStatus.open ||
          to == TrainingSessionStatus.archived,
      TrainingSessionStatus.open => to == TrainingSessionStatus.active ||
          to == TrainingSessionStatus.draft ||
          to == TrainingSessionStatus.archived,
      TrainingSessionStatus.active => to == TrainingSessionStatus.closed,
      TrainingSessionStatus.closed => to == TrainingSessionStatus.archived,
      TrainingSessionStatus.archived => false,
    };
  }

  Future<void> setActive(String id, bool active) async {
    final db = await AppDatabase.instance.database;
    await db.update('formations', {'active': active ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('formations', where: 'id = ?', whereArgs: [id]);
  }
}
