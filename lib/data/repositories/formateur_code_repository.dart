import 'dart:math';

import '../../models/formateur_code.dart';
import '../app_database.dart';

/// Gestion des codes d'accès des formateurs.
///
/// Chaque code est créé par l'administrateur.
class FormateurCodeRepository {
  static const _chars =
      'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  final _rnd = Random.secure();

  static const List<Map<String, String>> defaultCodes = [
    {
      'code': 'FORM-BF-2026',
      'label': 'Code par défaut 1',
    },
    {
      'code': 'FORM-DEMO-01',
      'label': 'Code par défaut 2',
    },
    {
      'code': 'FORM-DEMO-02',
      'label': 'Code par défaut 3',
    },
  ];

  Future<List<FormateurCode>> all() async {
    final db = await AppDatabase.instance.database;

    final rows = await db.query(
      'formateur_codes',
      orderBy: 'created_at DESC',
    );

    return rows.map(FormateurCode.fromMap).toList();
  }

  Future<void> ensureDefaults() async {
    final db = await AppDatabase.instance.database;

    final existing = await db.query(
      'formateur_codes',
      limit: 1,
    );

    if (existing.isNotEmpty) {
      return;
    }

    final now =
        DateTime.now().toIso8601String();

    for (final c in defaultCodes) {
      await db.insert(
        'formateur_codes',
        {
          'code': c['code'],
          'label': c['label'],
          'active': 1,
          'created_at': now,
        },
      );
    }
  }

  String _randomBlock(int n) {
    return List.generate(
      n,
      (_) => _chars[
        _rnd.nextInt(_chars.length)
      ],
    ).join();
  }

  Future<FormateurCode> generate({
    String? label,
  }) async {
    final db = await AppDatabase.instance.database;

    String code = '';

    for (var i = 0; i < 30; i++) {
      code =
          'FORM-${_randomBlock(4)}-${_randomBlock(4)}';

      final exists = await db.query(
        'formateur_codes',
        where: 'UPPER(code) = ?',
        whereArgs: [
          code.toUpperCase(),
        ],
      );

      if (exists.isEmpty) {
        break;
      }
    }

    final fc = FormateurCode(
      code: code,
      label: label,
      active: true,
      createdAt:
          DateTime.now().toIso8601String(),
    );

    await db.insert(
      'formateur_codes',
      fc.toMap(),
    );

    return fc;
  }

  Future<bool> isValid(String input) async {
    final db = await AppDatabase.instance.database;

    final code =
        input.trim().toUpperCase();

    if (code.isEmpty) {
      return false;
    }

    final rows = await db.query(
      'formateur_codes',
      where: '''
        UPPER(code) = ?
        AND active = 1
      ''',
      whereArgs: [code],
      limit: 1,
    );

    return rows.isNotEmpty;
  }

  Future<void> markUsed(
    String input,
    String usedBy,
  ) async {
    if (usedBy.trim().isEmpty) {
      return;
    }

    final db = await AppDatabase.instance.database;

    await db.update(
      'formateur_codes',
      {
        'used_by': usedBy.trim(),
        'used_at':
            DateTime.now().toIso8601String(),
      },
      where: 'UPPER(code) = ?',
      whereArgs: [
        input.trim().toUpperCase(),
      ],
    );
  }

  Future<void> setActive(
    String code,
    bool active,
  ) async {
    final db = await AppDatabase.instance.database;

    await db.update(
      'formateur_codes',
      {
        'active': active ? 1 : 0,
      },
      where: 'UPPER(code) = ?',
      whereArgs: [
        code.trim().toUpperCase(),
      ],
    );
  }

  Future<void> delete(String code) async {
    final db = await AppDatabase.instance.database;

    await db.delete(
      'formateur_codes',
      where: 'UPPER(code) = ?',
      whereArgs: [
        code.trim().toUpperCase(),
      ],
    );
  }
}