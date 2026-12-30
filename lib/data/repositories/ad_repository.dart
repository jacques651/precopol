import 'package:uuid/uuid.dart';

import '../../models/ad.dart';
import '../app_database.dart';

/// CRUD local de l'espace publicitaire.
class AdRepository {
  final _uuid = const Uuid();

  Future<List<Ad>> all({bool activeOnly = false}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'ads',
      where: activeOnly ? 'active = 1' : null,
      orderBy: 'created_at DESC',
    );
    return rows.map(Ad.fromMap).toList();
  }

  Future<Ad> add(Ad a) async {
    final db = await AppDatabase.instance.database;
    final withId = Ad(
      id: a.id.isEmpty ? _uuid.v4() : a.id,
      title: a.title,
      body: a.body,
      link: a.link,
      imagePath: a.imagePath,
      active: a.active,
      createdAt: a.createdAt ?? DateTime.now().toIso8601String(),
    );
    await db.insert('ads', withId.toMap());
    return withId;
  }

  Future<void> update(Ad a) async {
    final db = await AppDatabase.instance.database;
    await db.update('ads', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
  }

  Future<void> delete(String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('ads', where: 'id = ?', whereArgs: [id]);
  }
}
