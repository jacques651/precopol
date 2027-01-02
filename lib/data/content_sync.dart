import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/shared_content.dart';
import '../utils/app_logger.dart';
import 'account_service.dart';
import 'app_database.dart';
import 'content_importer.dart';
import 'repositories/learning_repository.dart';
import 'repositories/settings_repository.dart';

/// Ce que l'administrateur a changé sur son appareil depuis le dernier envoi.
class ContentChanges {
  const ContentChanges({
    this.added = 0,
    this.modified = 0,
    this.removed = 0,
    this.heldBack = 0,
  });

  final int added;
  final int modified;
  final int removed;

  /// Contenus impossibles à partager : document joint sans texte, ou trop long.
  final int heldBack;

  int get total => added + modified + removed;
}

/// Partage les contenus de l'administrateur avec tous les appareils.
///
/// La base locale reste la source des écrans, qui fonctionnent sans réseau.
/// La table `content_sync` garde la dernière version commune avec le serveur :
/// tout écart avec elle est un changement local.
class ContentSync {
  ContentSync._();
  static final ContentSync instance = ContentSync._();

  static const _kCursor = 'content_sync_cursor';
  static const _kBaseline = 'content_sync_baseline';
  static const _kFlashcards = 'content_sync_baseline_fiches';
  static const _pageSize = 50;
  static const _batchSize = 50;
  static const _maxBytes = 900000;

  /// Colonnes partagées par type de contenu. Les pièces jointes n'en font pas
  /// partie : leur chemin n'a de sens que sur l'appareil d'origine.
  static const Map<String, ({String table, List<String> columns})> _kinds = {
    'question': (
      table: 'questions',
      columns: [
        'category_id',
        'question_text',
        'explanation',
        'difficulty',
        'concours_type',
      ],
    ),
    'past_paper': (
      table: 'past_papers',
      columns: [
        'year',
        'title',
        'cycle_restrict',
        'subject',
        'statement',
        'correction',
        'concours_type',
      ],
    ),
    'knowledge': (
      table: 'knowledge_entries',
      columns: ['rubrique', 'title', 'content', 'source_ref'],
    ),
    'flashcard': (
      table: 'flashcards',
      columns: [
        'category_id',
        'cycle_restrict',
        'title',
        'content',
        'article_ref',
      ],
    ),
    'mock_exam': (
      table: 'mock_exams',
      columns: [
        'cycle',
        'subject',
        'rubrique',
        'title',
        'duration_mins',
        'statement',
        'correction',
        'concours_type',
      ],
    ),
  };

  /// Champs que le serveur garde pour les abonnés d'un contenu réservé. Ce sont
  /// des colonnes, sauf « options », rangées dans leur propre table.
  static const Map<String, List<String>> _reserved = {
    'past_paper': ['correction'],
    'mock_exam': ['statement', 'correction'],
    'knowledge': ['content'],
    'flashcard': ['content'],
    'question': ['question_text', 'explanation', 'options'],
  };

  final _settings = SettingsRepository();
  final _uuid = const Uuid();
  Future<void> _queue = Future<void>.value();

  /// Une seule opération à la fois : deux envois simultanés se doubleraient.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  /// Reçoit les nouveautés. Sans serveur ou sans réseau, rien ne change.
  Future<void> pull({required bool isAdmin}) async {
    final service = AccountService.instance;
    if (service == null) return;
    try {
      await _exclusive(() => _pull(service, isAdmin));
    } on AccountException {
      // Hors ligne : nouvel essai à la prochaine ouverture.
    } catch (error, stackTrace) {
      logRecoverableError('content_sync', error, stackTrace);
    }
  }

  /// Compte les changements de l'administrateur restant à envoyer.
  Future<ContentChanges> pendingChanges() => _exclusive(() async {
        final db = await AppDatabase.instance.database;
        await _ensureBaseline(db);
        return (await _diff(db)).changes;
      });

  /// Envoie les changements de l'administrateur à tous les candidats.
  Future<void> publish() async {
    final service = AccountService.instance;
    if (service == null) return;
    await _exclusive(() async {
      // D'abord recevoir, pour ne pas ignorer un autre administrateur.
      await _pull(service, true);
      final db = await AppDatabase.instance.database;
      final items = (await _diff(db)).items;
      var start = 0;
      while (start < items.length) {
        var end = start;
        var bytes = 0;
        while (end < items.length &&
            end - start < _batchSize &&
            (end == start || bytes + items[end].json.length <= _maxBytes)) {
          bytes += items[end].json.length;
          end++;
        }
        await _send(db, service, items.sublist(start, end));
        start = end;
      }
    });
  }

  Future<void> _send(
      Database db, AccountService service, List<_Change> batch) async {
    // La clé est gardée avant l'envoi : si la réponse se perd, le prochain
    // essai remplace le contenu au lieu de le doubler.
    await db.transaction((txn) async {
      for (final change in batch.where((change) => change.isNew)) {
        await _remember(txn, change.kind, change.localId, change.key, '');
      }
    });
    await service.publishContents([
      for (final change in batch)
        SharedContent(
          key: change.key,
          kind: change.kind,
          payload: change.payload ?? const {},
          deleted: change.payload == null,
        ),
    ]);
    await db.transaction((txn) async {
      for (final change in batch) {
        if (change.payload == null) {
          await txn.delete('content_sync',
              where: 'key = ?', whereArgs: [change.key]);
        } else {
          await _remember(
              txn, change.kind, change.localId, change.key, change.json);
        }
      }
    });
  }

  Future<void> _pull(AccountService service, bool isAdmin) async {
    final db = await AppDatabase.instance.database;
    await _ensureBaseline(db);
    var cursor = int.tryParse(await _settings.get(_kCursor) ?? '') ?? 0;
    while (true) {
      final page = await service.contentsAfter(cursor, limit: _pageSize);
      if (page.isEmpty) return _receivePremium(db, service);
      cursor = page.last.version;
      await db.transaction((txn) async {
        for (final item in page) {
          try {
            await _apply(txn, item, isAdmin);
          } catch (error, stackTrace) {
            // Un contenu illisible ne doit pas bloquer les suivants.
            logRecoverableError('content_sync', error, stackTrace);
          }
        }
        await txn.insert(
          'app_settings',
          {'key': _kCursor, 'value': '$cursor'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    }
  }

  /// Complète les contenus dont la partie réservée manque encore. Le serveur ne
  /// l'envoie qu'aux abonnés et à l'administrateur.
  Future<void> _receivePremium(Database db, AccountService service) async {
    for (final kind in _reserved.keys) {
      final table = _kinds[kind]!.table;
      final rows = await db.rawQuery('''
        SELECT s.key, s.local_id FROM content_sync s
        INNER JOIN $table c ON c.id = s.local_id
        WHERE s.kind = ? AND c.premium_locked = 1
      ''', [kind]);
      for (var i = 0; i < rows.length; i += _pageSize) {
        final page = rows.skip(i).take(_pageSize);
        final parts = await service
            .premiumContents([for (final row in page) row['key'] as String]);
        if (parts.isEmpty) return;
        await db.transaction((txn) async {
          for (final row in page) {
            final part = parts[row['key']];
            if (part == null) continue;
            final id = row['local_id'] as int;
            await txn.update(
                table,
                {
                  for (final column in _reserved[kind]!)
                    if (column != 'options') column: part[column] ?? '',
                  'premium_locked': 0,
                },
                where: 'id = ?',
                whereArgs: [id]);
            if (kind == 'question') await _writeOptions(txn, id, part);
            final saved =
                await txn.query(table, where: 'id = ?', whereArgs: [id]);
            await _remember(txn, kind, id, row['key'] as String,
                _encode(await _payloadOf(txn, kind, saved.first)));
          }
        });
      }
    }
  }

  /// Un programme tient dans quatre tables : il est remplacé en entier.
  static const _program = 'program';

  static bool _isEmptyProgram(Map<String, Object?> payload) =>
      (payload['subjects'] as List).isEmpty;

  static String _programKey(Map<String, Object?> payload) =>
      'program-${payload['concours_type']}-${payload['cycle']}';

  /// Programmes de l'appareil, par numéro.
  static Future<Map<int, Map<String, Object?>>> _programs(
          DatabaseExecutor db) async =>
      {
        for (final payload in await LearningRepository.payloads(db))
          LearningRepository.numberOf(
              '${payload['concours_type']}', '${payload['cycle']}'): payload,
      };

  Future<void> _applyProgram(
      Transaction txn, SharedContent item, bool isAdmin) async {
    final known = (await txn.query('content_sync',
            where: 'key = ?', whereArgs: [item.key], limit: 1))
        .firstOrNull;
    if (item.deleted && known == null) return;
    final number = known?['local_id'] as int? ??
        LearningRepository.numberOf(
            '${item.payload['concours_type']}', '${item.payload['cycle']}');
    if (isAdmin) {
      final local = (await _programs(txn))[number];
      // Changement local pas encore envoyé : il sera publié, pas écrasé.
      if (known != null
          ? (local == null ? null : _encode(local)) != known['synced']
          : local != null && !_isEmptyProgram(local)) {
        return;
      }
    }
    if (item.deleted) {
      await LearningRepository.remove(txn, number);
      await txn.delete('content_sync', where: 'key = ?', whereArgs: [item.key]);
      return;
    }
    // Identique : garder les lignes, une page ouverte peut les modifier.
    final current = (await _programs(txn))[number];
    if (jsonEncode(_sorted(current)) != jsonEncode(_sorted(item.payload))) {
      await LearningRepository.replace(txn, item.payload);
    }
    await _remember(txn, _program, number, item.key,
        _encode((await _programs(txn))[number]!));
  }

  Future<void> _apply(Transaction txn, SharedContent item, bool isAdmin) async {
    if (item.kind == _program) return _applyProgram(txn, item, isAdmin);
    final kind = _kinds[item.kind];
    // Type ajouté par une version plus récente de l'application.
    if (kind == null) return;
    final known = await txn.query('content_sync',
        where: 'key = ?', whereArgs: [item.key], limit: 1);
    var localId = known.isEmpty ? null : known.first['local_id'] as int;

    final rows = localId == null
        ? const <Map<String, Object?>>[]
        : await txn.query(kind.table, where: 'id = ?', whereArgs: [localId]);
    if (isAdmin && known.isNotEmpty) {
      final local = rows.isEmpty || rows.first['is_draft'] == 1
          ? null
          : _encode(await _payloadOf(txn, item.kind, rows.first));
      // Changement local pas encore envoyé : il sera publié, pas écrasé.
      if (local != known.first['synced']) return;
    }

    if (item.deleted) {
      if (localId == null) return;
      if (item.kind == 'question') {
        await txn
            .delete('options', where: 'question_id = ?', whereArgs: [localId]);
      }
      await txn.delete(kind.table, where: 'id = ?', whereArgs: [localId]);
      await txn.delete('content_sync', where: 'key = ?', whereArgs: [item.key]);
      return;
    }

    final reserved = _reserved[item.kind]!;
    final isPremium = item.payload['is_premium'] == 1;
    final values = <String, Object?>{
      for (final column in kind.columns) column: item.payload[column],
      'is_premium': isPremium ? 1 : 0,
      'premium_locked':
          isPremium && !item.payload.containsKey(reserved.first) ? 1 : 0,
      if (isPremium)
        for (final column in reserved)
          if (column != 'options') column: item.payload[column] ?? '',
      if (item.kind == 'question' || item.kind == 'mock_exam') 'is_draft': 0,
      if (item.kind == 'knowledge')
        'updated_at': DateTime.now().toIso8601String(),
    };
    if (rows.isEmpty) {
      localId = await txn.insert(kind.table, {
        if (localId != null) 'id': localId,
        ...values,
        if (item.kind == 'mock_exam')
          'created_at': DateTime.now().toIso8601String(),
      });
    } else {
      await txn
          .update(kind.table, values, where: 'id = ?', whereArgs: [localId]);
    }
    if (item.kind == 'question') {
      await _writeOptions(txn, localId!, item.payload);
    }
    final saved =
        await txn.query(kind.table, where: 'id = ?', whereArgs: [localId]);
    await _remember(txn, item.kind, localId!, item.key,
        _encode(await _payloadOf(txn, item.kind, saved.first)));
  }

  static Future<void> _writeOptions(
      Transaction txn, int questionId, Map<String, Object?> payload) async {
    await txn
        .delete('options', where: 'question_id = ?', whereArgs: [questionId]);
    for (final option in (payload['options'] as List?) ?? const []) {
      await txn.insert('options', {
        'question_id': questionId,
        'option_text': '${(option as Map)['text']}',
        'is_correct': option['correct'] == true ? 1 : 0,
      });
    }
  }

  Future<({List<_Change> items, ContentChanges changes})> _diff(
      Database db) async {
    final items = <_Change>[];
    var added = 0, modified = 0, removed = 0, heldBack = 0;
    for (final MapEntry(key: name, value: kind) in _kinds.entries) {
      final synced = {
        for (final row in await db
            .query('content_sync', where: 'kind = ?', whereArgs: [name]))
          row['local_id'] as int: row,
      };
      for (final row in await db.query(kind.table, orderBy: 'id')) {
        if (row['is_draft'] == 1) continue;
        final id = row['id'] as int;
        final previous = synced.remove(id);
        final payload = await _payloadOf(db, name, row);
        final json = _encode(payload);
        if (previous?['synced'] == json) continue;
        // Sans sa partie réservée, le contenu serait publié vide.
        if (row['premium_locked'] == 1 ||
            _isOnlyFile(name, row) ||
            utf8.encode(json).length > _maxBytes) {
          heldBack++;
          continue;
        }
        // Clé vide de contenu : premier envoi interrompu.
        previous == null || previous['synced'] == '' ? added++ : modified++;
        items.add(_Change(
          kind: name,
          localId: id,
          key: previous?['key'] as String? ?? _uuid.v4(),
          payload: payload,
          json: json,
          isNew: previous == null,
        ));
      }
      // Supprimé, ou remis en brouillon.
      for (final MapEntry(key: id, value: row) in synced.entries) {
        removed++;
        items.add(_Change(kind: name, localId: id, key: row['key'] as String));
      }
    }
    final synced = {
      for (final row in await db
          .query('content_sync', where: 'kind = ?', whereArgs: [_program]))
        row['local_id'] as int: row,
    };
    for (final MapEntry(key: id, value: payload)
        in (await _programs(db)).entries) {
      final previous = synced.remove(id);
      final json = _encode(payload);
      if (previous?['synced'] == json) continue;
      // Créé mais pas encore rempli : rien à montrer aux candidats.
      if (previous == null && _isEmptyProgram(payload)) continue;
      if (utf8.encode(json).length > _maxBytes) {
        heldBack++;
        continue;
      }
      previous == null || previous['synced'] == '' ? added++ : modified++;
      items.add(_Change(
        kind: _program,
        localId: id,
        key: _programKey(payload),
        payload: payload,
        json: json,
        isNew: previous == null,
      ));
    }
    for (final MapEntry(key: id, value: row) in synced.entries) {
      removed++;
      items
          .add(_Change(kind: _program, localId: id, key: row['key'] as String));
    }
    return (
      items: items,
      changes: ContentChanges(
          added: added,
          modified: modified,
          removed: removed,
          heldBack: heldBack),
    );
  }

  static bool _isOnlyFile(String kind, Map<String, Object?> row) {
    if ((row['file_path'] as String? ?? '').isEmpty) return false;
    final text = kind == 'knowledge' ? row['content'] : row['statement'];
    return (text as String? ?? '').trim().isEmpty;
  }

  /// Toujours les mêmes champs dans le même ordre, pour pouvoir comparer.
  Future<Map<String, Object?>> _payloadOf(
      DatabaseExecutor db, String kind, Map<String, Object?> row) async {
    return {
      for (final column in _kinds[kind]!.columns) column: row[column],
      if (row['is_premium'] == 1) 'is_premium': 1,
      if (kind == 'question')
        'options': [
          for (final option in await db.query('options',
              where: 'question_id = ?', whereArgs: [row['id']], orderBy: 'id'))
            {
              'text': option['option_text'],
              'correct': option['is_correct'] == 1,
            },
        ],
    };
  }

  static String _encode(Map<String, Object?> payload) => jsonEncode(payload);

  /// Le serveur ne garde pas l'ordre des champs.
  static Object? _sorted(Object? value) => switch (value) {
        Map() => {
            for (final key in value.keys.cast<String>().toList()..sort())
              key: _sorted(value[key]),
          },
        List() => [for (final item in value) _sorted(item)],
        _ => value,
      };

  static Future<void> _remember(DatabaseExecutor db, String kind, int localId,
          String key, String synced) =>
      db.insert(
        'content_sync',
        {'kind': kind, 'local_id': localId, 'key': key, 'synced': synced},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  /// Les contenus livrés avec l'application existent déjà partout sous le même
  /// numéro : ils ont une clé fixe et ne sont envoyés que s'ils ont changé.
  Future<void> _ensureBaseline(Database db) async {
    if (await _settings.get(_kFlashcards) != null) return;
    // Les fiches sont partagées depuis la version 26 : un appareil plus ancien
    // n'a que les leurs à noter.
    final onlyFlashcards = await _settings.get(_kBaseline) != null;
    final data =
        json.decode(await rootBundle.loadString(ContentImporter.assetPath))
            as Map<String, dynamic>;
    final original = <(String, int), Map<String, Object?>>{
      for (final q in (data['questions'] as List?) ?? const [])
        ('question', q['id'] as int): {
          'category_id': q['category_id'],
          'question_text': q['question'],
          'explanation': q['explanation'] ?? '',
          'difficulty': q['difficulty'] ?? 1,
          'concours_type': q['concours_type'] ?? 'TOUS',
          'options': [
            for (final o in (q['options'] as List?) ?? const [])
              {'text': o['text'], 'correct': o['correct'] == true},
          ],
        },
      for (final p in (data['past_papers'] as List?) ?? const [])
        ('past_paper', p['id'] as int): {
          'year': p['year'],
          'title': p['title'],
          'cycle_restrict': p['cycle_restrict'] ?? 'TOUS',
          'subject': p['subject'],
          'statement': p['statement'] ?? '',
          'correction': p['correction'] ?? '',
          'concours_type': p['concours_type'] ?? 'TOUS',
        },
      for (final k in (data['knowledge_base'] as List?) ?? const [])
        ('knowledge', k['id'] as int): {
          'rubrique': k['rubrique'] ?? 'Autre',
          'title': k['title'],
          'content': k['content'],
          'source_ref': k['source_ref'],
        },
      for (final f in (data['flashcards'] as List?) ?? const [])
        ('flashcard', f['id'] as int): {
          'category_id': f['category_id'],
          'cycle_restrict': f['cycle_restrict'] ?? 'TOUS',
          'title': f['title'],
          'content': f['content'],
          'article_ref': f['article_ref'],
        },
    };
    await db.transaction((txn) async {
      for (final MapEntry(key: (kind, id), value: payload)
          in original.entries) {
        if (onlyFlashcards && kind != 'flashcard') continue;
        final rows = await txn.query(_kinds[kind]!.table,
            columns: ['id'], where: 'id = ?', whereArgs: [id]);
        // Absent : une installation incomplète ne doit pas passer pour une
        // suppression voulue par l'administrateur.
        if (rows.isEmpty) continue;
        await _remember(txn, kind, id, 'asset-$kind-$id', _encode(payload));
      }
      for (final key in [_kBaseline, _kFlashcards]) {
        await txn.insert('app_settings', {'key': key, 'value': '1'},
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      // L'ancienne version a pu passer des fiches sans les comprendre : tout est
      // relu une fois.
      if (onlyFlashcards) {
        await txn
            .delete('app_settings', where: 'key = ?', whereArgs: [_kCursor]);
      }
    });
  }
}

class _Change {
  const _Change({
    required this.kind,
    required this.localId,
    required this.key,
    this.payload,
    this.json = '',
    this.isNew = false,
  });

  final String kind;
  final int localId;
  final String key;

  /// Null pour une suppression.
  final Map<String, Object?>? payload;
  final String json;
  final bool isNew;
}
