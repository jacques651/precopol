import '../../models/enums.dart';
import '../../models/mock_exam.dart';
import '../app_database.dart';

/// Accès aux épreuves de concours blanc.
class MockExamRepository {
  Future<MockExam?> byId(int id) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('mock_exams',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : MockExam.fromMap(rows.first);
  }

  /// =============================================================
  /// CANDIDAT
  /// =============================================================
  ///
  /// Retourne les épreuves publiées correspondant :
  ///
  /// - au cycle demandé ;
  /// - au type PRO ou DIRECT demandé ;
  /// - OU au type TOUS.
  ///
  /// Exemple :
  ///
  /// concoursType = PRO
  /// => PRO + TOUS
  ///
  /// concoursType = DIRECT
  /// => DIRECT + TOUS
  ///
  /// concoursType = TOUS
  /// => toutes les épreuves publiées.
  ///
  Future<List<MockExam>> forCycle(
    Cycle cycle, {
    String concoursType = 'TOUS',
    String? rubrique,
  }) async {
    final db = await AppDatabase.instance.database;

    final normalizedType = MockExam.normalizeConcoursType(
      concoursType,
    );

    final conditions = <String>[
      'cycle = ?',
      'is_draft = 0',
    ];

    final args = <Object?>[
      cycle.code,
    ];

    // -------------------------------------------------------------
    // FILTRE PRO / DIRECT / TOUS
    // -------------------------------------------------------------
    if (normalizedType != 'TOUS') {
      conditions.add(
        "(concours_type = 'TOUS' OR concours_type = ?)",
      );

      args.add(normalizedType);
    }

    // -------------------------------------------------------------
    // FILTRE RUBRIQUE FACULTATIF
    // -------------------------------------------------------------
    if (rubrique != null && rubrique.trim().isNotEmpty) {
      conditions.add(
        'rubrique = ?',
      );

      args.add(rubrique.trim());
    }

    final rows = await db.query(
      'mock_exams',
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'rubrique ASC, subject ASC, id DESC',
    );

    return rows
        .map(
          (row) => MockExam.fromMap(row),
        )
        .toList();
  }

  /// =============================================================
  /// ADMINISTRATION
  /// =============================================================
  ///
  /// Toutes les épreuves d'un cycle.
  Future<List<MockExam>> adminForCycle(
    String cycleCode, {
    String concoursType = 'TOUS',
    String? rubrique,
  }) async {
    final db = await AppDatabase.instance.database;

    final normalizedType = MockExam.normalizeConcoursType(
      concoursType,
    );

    final conditions = <String>[
      'cycle = ?',
    ];

    final args = <Object?>[
      cycleCode.trim().toUpperCase(),
    ];

    // -------------------------------------------------------------
    // PRO / DIRECT / TOUS
    // -------------------------------------------------------------
    if (normalizedType != 'TOUS') {
      conditions.add(
        "(concours_type = 'TOUS' OR concours_type = ?)",
      );

      args.add(normalizedType);
    }

    // -------------------------------------------------------------
    // RUBRIQUE
    // -------------------------------------------------------------
    if (rubrique != null && rubrique.trim().isNotEmpty) {
      conditions.add(
        'rubrique = ?',
      );

      args.add(rubrique.trim());
    }

    final rows = await db.query(
      'mock_exams',
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'rubrique ASC, subject ASC, id DESC',
    );

    return rows
        .map(
          (row) => MockExam.fromMap(row),
        )
        .toList();
  }

  /// =============================================================
  /// TOUTES LES ÉPREUVES
  /// =============================================================

  Future<List<MockExam>> all({
    String concoursType = 'TOUS',
    String? cycle,
    String? rubrique,
  }) async {
    final db = await AppDatabase.instance.database;

    final normalizedType = MockExam.normalizeConcoursType(
      concoursType,
    );

    final conditions = <String>[];
    final args = <Object?>[];

    // Cycle
    if (cycle != null && cycle.trim().isNotEmpty) {
      conditions.add('cycle = ?');

      args.add(
        cycle.trim().toUpperCase(),
      );
    }

    // PRO / DIRECT / TOUS
    if (normalizedType != 'TOUS') {
      conditions.add(
        "(concours_type = 'TOUS' OR concours_type = ?)",
      );

      args.add(normalizedType);
    }

    // Rubrique
    if (rubrique != null && rubrique.trim().isNotEmpty) {
      conditions.add(
        'rubrique = ?',
      );

      args.add(rubrique.trim());
    }

    final rows = await db.query(
      'mock_exams',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'rubrique ASC, subject ASC, id DESC',
    );

    return rows
        .map(
          (row) => MockExam.fromMap(row),
        )
        .toList();
  }

  /// =============================================================
  /// AJOUT
  /// =============================================================

  Future<int> add(MockExam exam) async {
    final db = await AppDatabase.instance.database;

    final data = exam.toMap(
      includeCreatedAt: true,
    );

    return db.insert(
      'mock_exams',
      data,
    );
  }

  /// =============================================================
  /// MODIFICATION
  /// =============================================================

  Future<void> update(MockExam exam) async {
    if (exam.id == null) {
      throw ArgumentError(
        'Impossible de modifier une épreuve sans ID.',
      );
    }

    final db = await AppDatabase.instance.database;

    final data = exam.toMap();

    await db.update(
      'mock_exams',
      data,
      where: 'id = ?',
      whereArgs: [exam.id],
    );
  }

  /// =============================================================
  /// SUPPRESSION
  /// =============================================================

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;

    await db.delete(
      'mock_exams',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// =============================================================
  /// PUBLICATION
  /// =============================================================

  Future<void> publish(int id) async {
    final db = await AppDatabase.instance.database;

    await db.update(
      'mock_exams',
      {
        'is_draft': 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// =============================================================
  /// REMETTRE EN BROUILLON
  /// =============================================================

  Future<void> unpublish(int id) async {
    final db = await AppDatabase.instance.database;

    await db.update(
      'mock_exams',
      {
        'is_draft': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// =============================================================
  /// CHANGER LE TYPE DE CONCOURS
  /// =============================================================

  Future<void> updateConcoursType(
    int id,
    String concoursType,
  ) async {
    final db = await AppDatabase.instance.database;

    final type = MockExam.normalizeConcoursType(
      concoursType,
    );

    await db.update(
      'mock_exams',
      {
        'concours_type': type,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// =============================================================
  /// CHANGER LA RUBRIQUE
  /// =============================================================

  Future<void> updateRubrique(
    int id,
    String? rubrique,
  ) async {
    final db = await AppDatabase.instance.database;

    await db.update(
      'mock_exams',
      {
        'rubrique': rubrique?.trim().isEmpty == true ? null : rubrique?.trim(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
