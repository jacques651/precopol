import 'package:uuid/uuid.dart';

import '../../models/enums.dart';
import '../app_database.dart';

/// Administration de la hiérarchie programme > matière > module > chapitre.
class LearningRepository {
  final _uuid = const Uuid();
  Future<String> ensureProgram(ConcoursType type, Cycle cycle) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('learning_programs',
        where: 'concours_type = ? AND cycle = ?',
        whereArgs: [type.code, cycle.code],
        limit: 1);
    if (rows.isNotEmpty) return rows.first['id'] as String;
    final id = _uuid.v4();
    await db.insert('learning_programs', {
      'id': id,
      'concours_type': type.code,
      'cycle': cycle.code,
      'name': 'Programme ${type.short} - ${cycle.label}',
      'version': '1',
      'created_at': DateTime.now().toIso8601String()
    });
    return id;
  }

  Future<String> addSubject(String programId, String name) =>
      _add('learning_subjects', 'program_id', programId, name);
  Future<String> addModule(String subjectId, String name) =>
      _add('learning_modules', 'subject_id', subjectId, name);
  Future<String> addChapter(String moduleId, String name) =>
      _add('learning_chapters', 'module_id', moduleId, name);
  Future<String> _add(
      String table, String foreignKey, String parent, String name) async {
    final db = await AppDatabase.instance.database;
    final id = _uuid.v4();
    await db.insert(table, {
      'id': id,
      foreignKey: parent,
      'name': name.trim(),
      'sort_order': 0,
      'active': 1
    });
    return id;
  }

  Future<List<Map<String, Object?>>> programs() async {
    final db = await AppDatabase.instance.database;
    return db.query('learning_programs', orderBy: 'concours_type, cycle');
  }

  Future<List<Map<String, Object?>>> children(
      String table, String foreignKey, String parentId) async {
    final db = await AppDatabase.instance.database;
    return db.query(table,
        where: '$foreignKey = ?',
        whereArgs: [parentId],
        orderBy: 'sort_order, name');
  }
}
