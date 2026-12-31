import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/enums.dart';
import '../app_database.dart';

/// Matière, module ou chapitre d'un programme.
class ProgramNode {
  const ProgramNode(this.name, [this.children = const []]);

  final String name;
  final List<ProgramNode> children;
}

/// Administration de la hiérarchie programme > matière > module > chapitre.
class LearningRepository {
  static const _uuid = Uuid();

  /// Tables d'un programme, de la matière au chapitre, et leur parent.
  static const _levels = [
    (table: 'learning_subjects', parent: 'program_id'),
    (table: 'learning_modules', parent: 'subject_id'),
    (table: 'learning_chapters', parent: 'module_id'),
  ];

  /// Numéro fixe d'un programme : il n'y en a qu'un par concours et par corps.
  static int numberOf(String type, String cycle) =>
      ConcoursTypeX.fromCode(type).index * 10 +
      CycleX.fromCode(cycle).index +
      1;

  /// Programmes sous la forme envoyée aux candidats.
  static Future<List<Map<String, Object?>>> payloads(
          DatabaseExecutor db) async =>
      [
        for (final row in await db.query('learning_programs',
            orderBy: 'concours_type, cycle'))
          {
            'concours_type': row['concours_type'],
            'cycle': row['cycle'],
            'subjects': await _nodes(db, 0, row['id'] as String),
          },
      ];

  static Future<List<Object?>> _nodes(
          DatabaseExecutor db, int level, String parent) async =>
      [
        for (final row in await db.query(_levels[level].table,
            where: '${_levels[level].parent} = ?',
            whereArgs: [parent],
            orderBy: 'sort_order, name'))
          if (level == _levels.length - 1)
            row['name']
          else
            {
              'name': row['name'],
              'items': await _nodes(db, level + 1, row['id'] as String),
            },
      ];

  /// Remplace le programme de ce concours par celui reçu du serveur.
  static Future<void> replace(
      DatabaseExecutor db, Map<String, Object?> payload) async {
    final type = ConcoursTypeX.fromCode('${payload['concours_type']}');
    final cycle = CycleX.fromCode('${payload['cycle']}');
    await remove(db, numberOf(type.code, cycle.code));
    final id = await _insertProgram(db, type, cycle);
    await _insertNodes(db, 0, id, payload['subjects'] as List? ?? const []);
  }

  static Future<void> _insertNodes(DatabaseExecutor db, int level,
      String parent, List<dynamic> nodes) async {
    for (final (index, node) in nodes.indexed) {
      final id = _uuid.v4();
      await db.insert(_levels[level].table, {
        'id': id,
        _levels[level].parent: parent,
        'name': '${node is Map ? node['name'] : node}',
        'sort_order': index,
        'active': 1,
      });
      if (node is Map && level + 1 < _levels.length) {
        await _insertNodes(
            db, level + 1, id, node['items'] as List? ?? const []);
      }
    }
  }

  static Future<void> remove(DatabaseExecutor db, int number) async {
    for (final row in await db.query('learning_programs')) {
      if (numberOf('${row['concours_type']}', '${row['cycle']}') == number) {
        await db.delete('learning_programs',
            where: 'id = ?', whereArgs: [row['id']]);
      }
    }
  }

  /// Matières du programme d'un candidat. Vide s'il n'est pas publié.
  Future<List<ProgramNode>> forCandidate(ConcoursType type, Cycle cycle) async {
    ProgramNode read(Object? node) => node is Map
        ? ProgramNode('${node['name']}',
            [for (final child in node['items'] as List) read(child)])
        : ProgramNode('$node');
    final db = await AppDatabase.instance.database;
    for (final program in await payloads(db)) {
      if (program['concours_type'] == type.code &&
          program['cycle'] == cycle.code) {
        return [for (final node in program['subjects'] as List) read(node)];
      }
    }
    return const [];
  }

  Future<String> ensureProgram(ConcoursType type, Cycle cycle) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('learning_programs',
        where: 'concours_type = ? AND cycle = ?',
        whereArgs: [type.code, cycle.code],
        limit: 1);
    if (rows.isNotEmpty) return rows.first['id'] as String;
    return _insertProgram(db, type, cycle);
  }

  static Future<String> _insertProgram(
      DatabaseExecutor db, ConcoursType type, Cycle cycle) async {
    final id = _uuid.v4();
    await db.insert('learning_programs', {
      'id': id,
      'concours_type': type.code,
      'cycle': cycle.code,
      'name': 'Programme ${type.short} · ${cycle.label}',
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
    // À la suite des autres : un programme se lit dans l'ordre voulu.
    final last = (await db.rawQuery(
            'SELECT MAX(sort_order) AS n FROM $table WHERE $foreignKey = ?',
            [parent]))
        .single['n'] as int?;
    await db.insert(table, {
      'id': id,
      foreignKey: parent,
      'name': name.trim(),
      'sort_order': (last ?? -1) + 1,
      'active': 1
    });
    return id;
  }

  Future<void> rename(String table, String id, String name) async {
    final db = await AppDatabase.instance.database;
    await db.update(table, {'name': name.trim()},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Supprime aussi ce que l'élément contient.
  Future<void> delete(String table, String id) async {
    final db = await AppDatabase.instance.database;
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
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
