import '../../models/enums.dart';
import '../../models/past_paper.dart';
import '../app_database.dart';

/// Accès aux anciens sujets (annales) et corrigés.
class PastPaperRepository {
  Future<List<PastPaper>> forCycle(Cycle cycle,
      {String concoursType = 'TOUS'}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'past_papers',
      where:
          "(cycle_restrict = 'TOUS' OR cycle_restrict = ?) AND (concours_type = 'TOUS' OR concours_type = ?)",
      whereArgs: [cycle.code, concoursType],
      orderBy: 'year DESC, subject ASC',
    );
    return rows.map(PastPaper.fromMap).toList();
  }

  Future<PastPaper?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('past_papers',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : PastPaper.fromMap(rows.first);
  }

  /// Tous les sujets d'un cycle donné (pour l'administration).
  Future<List<PastPaper>> adminForCycle(String cycleCode) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'past_papers',
      where: 'cycle_restrict = ?',
      whereArgs: [cycleCode],
      orderBy: 'year DESC, subject ASC',
    );
    return rows.map(PastPaper.fromMap).toList();
  }

  Future<int> add(PastPaper p) async {
    final db = await AppDatabase.instance.database;
    return db.insert('past_papers', p.toMap());
  }

  Future<void> update(PastPaper p) async {
    final db = await AppDatabase.instance.database;
    await db
        .update('past_papers', p.toMap(), where: 'id = ?', whereArgs: [p.id]);
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('past_papers', where: 'id = ?', whereArgs: [id]);
  }
}
