import 'package:uuid/uuid.dart';

import '../utils/app_logger.dart';
import 'account_service.dart';
import 'app_database.dart';
import 'repositories/settings_repository.dart';
import 'study_sync.dart';

/// Rassemble les progrès d'un compte ouvert sur plusieurs appareils.
///
/// `user_progress` contient les totaux obtenus ici, `remote_progress` ceux des
/// autres appareils. Les écrans affichent leur somme. Le carnet de révision
/// suit dans le même échange.
class ProgressSync {
  ProgressSync._();
  static final ProgressSync instance = ProgressSync._();

  static const kDeviceId = 'progress_device_id';
  static const _freshFor = Duration(seconds: 15);

  Future<void> _queue = Future<void>.value();
  DateTime? _last;
  String? _lastAccount;

  /// Vrai si les progrès affichés peuvent avoir changé. N'échoue jamais : hors
  /// ligne, les totaux partiront à la prochaine occasion.
  Future<bool> sync({bool force = false}) {
    final result = _queue.then((_) async {
      try {
        return await _sync(force);
      } on AccountException {
        return false;
      } catch (error, stackTrace) {
        logRecoverableError('progress_sync', error, stackTrace);
        return false;
      }
    });
    _queue = result;
    return result;
  }

  Future<bool> _sync(bool force) async {
    final service = AccountService.instance;
    final me = await service?.cached();
    if (service == null || me == null) return false;
    final last = _last;
    if (!force &&
        _lastAccount == me.id &&
        last != null &&
        DateTime.now().difference(last) < _freshFor) {
      return false;
    }
    final settings = SettingsRepository();
    var device = await settings.get(kDeviceId);
    if (device == null) {
      device = const Uuid().v4();
      await settings.set(kDeviceId, device);
    }
    final db = await AppDatabase.instance.database;
    final own = await db
        .query('user_progress', where: 'user_id = ?', whereArgs: [me.id]);
    final others = await service.syncProgress(device, [
      for (final row in own)
        {
          'category_id': row['category_id'],
          'answered': row['questions_answered'],
          'correct': row['correct_answers'],
        }
    ]);
    await db.transaction((txn) async {
      await txn
          .delete('remote_progress', where: 'user_id = ?', whereArgs: [me.id]);
      for (final row in others) {
        await txn.insert('remote_progress', {
          'user_id': me.id,
          'category_id': row['category_id'],
          'answered': row['answered'],
          'correct': row['correct'],
        });
      }
    });
    await StudySync().sync(service, me.id);
    _last = DateTime.now();
    _lastAccount = me.id;
    return true;
  }
}
