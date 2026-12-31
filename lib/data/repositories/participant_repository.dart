import 'package:uuid/uuid.dart';

import '../../models/participant.dart';
import '../account_service.dart';
import '../app_database.dart';

/// CRUD local des participants d'un formateur.
class ParticipantRepository {
  final _uuid = const Uuid();

  Future<List<Participant>> all({bool admittedOnly = false}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'participants',
      where: admittedOnly ? 'admitted = 1' : null,
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Participant.fromMap).toList();
  }

  Future<List<Participant>> allForFormateurCode(
    String formateurCode, {
    bool admittedOnly = false,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'participants',
      where: admittedOnly
          ? 'formateur_code = ? AND admitted = 1'
          : 'formateur_code = ?',
      whereArgs: [formateurCode],
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map(Participant.fromMap).toList();
  }

  Future<Participant> add(
    Participant p, {
    String? formateurCode,
  }) async {
    final db = await AppDatabase.instance.database;
    final withId = Participant(
      id: p.id.isEmpty ? _uuid.v4() : p.id,
      name: p.name,
      phone: p.phone,
      email: p.email,
      cycle: p.cycle,
      concoursType: p.concoursType,
      formateurCode: formateurCode ?? p.formateurCode,
      groupe: p.groupe,
      note: p.note,
      admitted: p.admitted,
      rankLabel: p.rankLabel,
      createdAt: p.createdAt ?? DateTime.now().toIso8601String(),
    );
    await db.insert('participants', withId.toMap());
    return withId;
  }

  Future<void> update(Participant p) async {
    final db = await AppDatabase.instance.database;
    await db
        .update('participants', p.toMap(), where: 'id = ?', whereArgs: [p.id]);
  }

  /// Inscription validée sur le serveur : elle se retire depuis la session.
  Future<bool> isEnrolledOnline(String id) async {
    if (AccountService.instance == null) return false;
    final db = await AppDatabase.instance.database;
    final rows = await db.query('formation_participants',
        where: "participant_id = ? AND enrollment_status = 'APPROVED'",
        whereArgs: [id],
        limit: 1);
    return rows.isNotEmpty;
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('participants', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setAdmitted(String id, bool admitted,
      {String? rankLabel}) async {
    final db = await AppDatabase.instance.database;
    await db.update(
        'participants', {'admitted': admitted ? 1 : 0, 'rank_label': rankLabel},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<int> count() async {
    final db = await AppDatabase.instance.database;
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM participants');
    return (r.first['n'] as int?) ?? 0;
  }
}
