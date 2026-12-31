import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/study.dart';
import 'account_service.dart';
import 'repositories/study_repository.dart';

typedef _Json = Map<String, Object?>;

/// Réunit le carnet de révision d'un compte ouvert sur plusieurs appareils.
///
/// Une question ou un cours ajouté par l'administrateur n'a pas le même numéro
/// partout : le carnet partagé utilise donc les clés de `content_sync`. La
/// dernière version commune, gardée ici, distingue une erreur corrigée sur cet
/// appareil d'une erreur ajoutée sur un autre.
class StudySync {
  static const _course = 'cours:';

  /// Cours inconnu de l'autre appareil : la journée compte quand même.
  static const _unknownCourse = '${_course}0';

  final _study = StudyRepository();

  Future<void> sync(AccountService service, String userId) async {
    // Un autre appareil peut écrire entre la lecture et l'envoi.
    for (var attempt = 0; attempt < 3; attempt++) {
      final saved = await service.studyLog();
      final merged =
          await _study.exclusive((txn) => _apply(txn, userId, saved?.log));
      if (merged == null) return;
      final version = await service.saveStudyLog(saved?.version ?? 0, merged);
      if (version == 0) continue;
      await _study.exclusive(
          (txn) async => _keepBase(txn, userId, merged, await _Keys.read(txn)));
      return;
    }
  }

  /// Écrit le carnet réuni sur l'appareil. Renvoie ce qu'il faut envoyer, ou
  /// null si le serveur a déjà tout.
  Future<_Json?> _apply(Transaction txn, String userId, _Json? saved) async {
    final keys = await _Keys.read(txn);
    final log = await StudyRepository.read(txn, userId);
    final local = _share(log, keys);
    final remote = _normalize(saved ?? const {});
    final base = _normalize(saved == null
        ? const {}
        : await StudyRepository.readBase(txn, userId) ?? const {});

    Object? pick(String field) =>
        jsonEncode(local[field]) == jsonEncode(base[field])
            ? remote[field]
            : local[field];
    List<String> mistakes(_Json from) => from['erreurs']! as List<String>;
    final before = mistakes(base).toSet();
    final now = mistakes(local).toSet();
    final fixed = before.where(
        (key) => keys.questionIds.containsKey(key) && !now.contains(key));
    final days = <String, List<String>>{};
    for (final source in [remote, local]) {
      (source['days']! as Map<String, List<String>>).forEach(
          (day, done) => days[day] = {...?days[day], ...done}.toList());
    }
    final merged = _normalize({
      'exam': pick('exam'),
      'days': days,
      'results': [
        ...remote['results']! as List,
        ...local['results']! as List,
      ],
      'plan': _latestPlan(pick('plan') as _Json?, remote['plan'] as _Json?),
      'erreurs': {
        ...mistakes(local).where((key) => !before.contains(key)),
        ...mistakes(remote),
      }.difference(fixed.toSet()).toList(),
    });

    await StudyRepository.write(txn, userId, _localize(merged, log, keys));
    await _keepBase(txn, userId, remote, keys);
    return jsonEncode(merged) == jsonEncode(remote) ? null : merged;
  }

  /// Le programme d'un autre jour ne remplace pas un programme plus récent.
  static _Json? _latestPlan(_Json? picked, _Json? remote) {
    if (picked == null || remote == null) return picked ?? remote;
    return '${remote['date']}'.compareTo('${picked['date']}') > 0
        ? remote
        : picked;
  }

  /// Une question absente de l'appareil n'y sera pas prise pour une erreur
  /// corrigée le jour où elle arrivera.
  static Future<void> _keepBase(
          Transaction txn, String userId, _Json log, _Keys keys) =>
      StudyRepository.writeBase(txn, userId, {
        ...log,
        'erreurs': [
          for (final key in log['erreurs']! as List<String>)
            if (keys.questionIds.containsKey(key)) key,
        ],
      });

  static _Json _share(StudyLog log, _Keys keys) => _normalize({
        ...log.toJson(),
        'days': log.days.map((day, done) => MapEntry(day, [
              for (final activity in done)
                if (activity.startsWith(_course))
                  switch (keys.courseKeys[
                      int.tryParse(activity.substring(_course.length))]) {
                    final key? => '$_course$key',
                    null => _unknownCourse,
                  }
                else
                  activity,
            ])),
        'plan': switch (log.plan) {
          null => null,
          final plan => {
              ...plan.toJson(),
              'cours': keys.courseKeys[plan.courseId],
            },
        },
        'erreurs': [
          for (final id in log.mistakes)
            if (keys.questionKeys[id] case final key?) key,
        ],
      });

  /// Garde aussi ce que [own] contient et qui ne se partage pas.
  static StudyLog _localize(_Json shared, StudyLog own, _Keys keys) {
    final plan = shared['plan'] as _Json?;
    final samePlan = jsonEncode(plan) == jsonEncode(_share(own, keys)['plan']);
    return StudyLog.fromJson({
      ...shared,
      'days': {
        for (final MapEntry(key: day, value: done)
            in (shared['days']! as Map<String, List<String>>).entries)
          day: {
            ...?own.days[day],
            for (final activity in done)
              if (activity.startsWith(_course))
                switch (keys.courseIds[activity.substring(_course.length)]) {
                  final id? => StudyLog.course(id),
                  null => _unknownCourse,
                }
              else
                activity,
          }.toList(),
      },
      'plan': samePlan
          ? own.plan?.toJson()
          : {...plan!, 'cours': keys.courseIds[plan['cours']]},
      'erreurs': [
        for (final id in own.mistakes)
          if (!keys.questionKeys.containsKey(id)) id,
        for (final key in shared['erreurs']! as List<String>)
          if (keys.questionIds[key] case final id?) id,
      ],
    });
  }

  /// Même contenu, même écriture : le serveur ne garde pas l'ordre des champs.
  static _Json _normalize(_Json log) {
    final days = (log['days'] as Map? ?? const {}).cast<String, List>();
    final newest = days.keys.toList()..sort((a, b) => b.compareTo(a));
    final results = {
      for (final item in log['results'] as List? ?? const [])
        '${(item as Map)['date']} ${item['title']}': {
          for (final field in const ['title', 'correct', 'total', 'date'])
            field: item[field],
        },
    };
    final recent = results.keys.toList()..sort((a, b) => b.compareTo(a));
    final plan = log['plan'] as Map?;
    return {
      'exam': log['exam'],
      'days': {
        for (final day in newest.take(StudyLog.maxDays))
          day: days[day]!.cast<String>().toSet().toList()..sort(),
      },
      'results': [
        for (final key in recent.take(StudyLog.maxResults)) results[key],
      ],
      'plan': plan == null
          ? null
          : <String, Object?>{
              for (final field in const ['date', 'theme', 'fiche', 'cours'])
                field: plan[field],
            },
      'erreurs': (log['erreurs'] as List? ?? const [])
          .cast<String>()
          .take(StudyLog.maxMistakes)
          .toList(),
    };
  }
}

/// Correspondance entre les numéros de cet appareil et les clés partagées.
class _Keys {
  final questionKeys = <int, String>{};
  final questionIds = <String, int>{};
  final courseKeys = <int?, String>{};
  final courseIds = <Object?, int>{};

  static Future<_Keys> read(DatabaseExecutor db) async {
    final keys = _Keys();
    // Une clé sans contenu commun attend encore son premier envoi.
    for (final row in await db.query('content_sync',
        where: "kind IN ('question', 'knowledge') AND synced <> ''")) {
      final id = row['local_id']! as int;
      final key = row['key']! as String;
      if (row['kind'] == 'question') {
        keys.questionKeys[id] = key;
        keys.questionIds[key] = id;
      } else {
        keys.courseKeys[id] = key;
        keys.courseIds[key] = id;
      }
    }
    return keys;
  }
}
