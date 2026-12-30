import 'package:uuid/uuid.dart';

import '../../models/app_user.dart';
import '../../models/enums.dart';
import '../app_database.dart';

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
      final user = AppUser(
          id: _uuid.v4(), name: name, cycle: cycle, concoursType: type);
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

  /// Efface le profil local (déconnexion / changement d'identité).
  Future<void> clear() async {
    final db = await AppDatabase.instance.database;
    await db.delete('users');
  }
}
