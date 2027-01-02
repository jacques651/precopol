import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../models/trainer_terms.dart';
import '../account_service.dart';
import '../app_database.dart';

class PremiumPlan {
  final String id, name;
  final int durationDays;
  final double price;
  final String? benefits;
  final bool active;
  const PremiumPlan(
      {required this.id,
      required this.name,
      required this.durationDays,
      required this.price,
      this.benefits,
      this.active = true});
  factory PremiumPlan.fromMap(Map<String, Object?> map) => PremiumPlan(
      id: map['id'] as String,
      name: map['name'] as String,
      durationDays: map['duration_days'] as int,
      price: (map['price'] as num).toDouble(),
      benefits: map['benefits'] as String?,
      active: (map['active'] as int? ?? 1) == 1);
}

/// Situation Premium d'un candidat.
class PremiumStatus {
  const PremiumStatus({this.activeUntil, this.pending = false});

  /// Fin de la dernière période validée, si elle n'est pas passée.
  final DateTime? activeUntil;
  final bool pending;

  bool get isActive => activeUntil != null;
}

class PremiumRequest {
  const PremiumRequest(
      {required this.id,
      required this.userName,
      required this.planName,
      this.price,
      this.reference = ''});

  final String id, userName, planName;

  /// Montant attendu, et référence du paiement notée par le candidat.
  final num? price;
  final String reference;
}

enum PaymentStatus { pending, paid, failed }

class PremiumPayment {
  const PremiumPayment(
      {required this.id,
      required this.userName,
      required this.planName,
      required this.amount,
      required this.status,
      required this.test,
      required this.createdAt});

  factory PremiumPayment.fromMap(Map<String, dynamic> map) => PremiumPayment(
      id: map['id'] as String,
      userName: map['user_name'] as String,
      planName: map['plan_name'] as String,
      amount: (map['amount'] as num).toInt(),
      status: switch (map['status']) {
        'PAID' => PaymentStatus.paid,
        'FAILED' => PaymentStatus.failed,
        _ => PaymentStatus.pending,
      },
      test: map['test'] as bool,
      createdAt: DateTime.parse(map['created_at'] as String).toLocal());

  final String id, userName, planName;
  final int amount;
  final PaymentStatus status;

  /// Paiement d'essai, sans argent réel.
  final bool test;
  final DateTime createdAt;
}

/// Premium autonome : séparé du rôle candidat et des formations encadrées.
///
/// Avec un serveur, les tables locales sont une copie, lisible hors ligne.
class PremiumRepository {
  final _uuid = const Uuid();

  /// Copie les offres et la situation du compte. Hors ligne, lève une
  /// [AccountException] et garde la dernière copie.
  Future<void> refresh() async {
    final service = AccountService.instance;
    if (service == null) return;
    final plans = await service.premiumPlans();
    final mine = await service.myPremium();
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      await txn.delete('premium_subscriptions');
      await txn.delete('premium_plans');
      for (final plan in plans) {
        await txn.insert('premium_plans', {
          for (final column in const [
            'id',
            'name',
            'duration_days',
            'price',
            'benefits',
            'created_at'
          ])
            column: plan[column],
          'active': plan['active'] == true ? 1 : 0,
        });
      }
      for (final row in mine) {
        // Offre créée entre les deux lectures : prochaine mise à jour.
        if (!plans.any((plan) => plan['id'] == row['plan_id'])) continue;
        await txn.insert('premium_subscriptions', {
          for (final column in const [
            'id',
            'user_id',
            'plan_id',
            'status',
            'requested_at',
            'reviewed_at',
            'starts_at',
            'expires_at'
          ])
            column: row[column],
        });
      }
    });
  }

  Future<List<PremiumPlan>> plans({bool activeOnly = true}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('premium_plans',
        where: activeOnly ? 'active = 1' : null, orderBy: 'price ASC');
    return rows.map(PremiumPlan.fromMap).toList();
  }

  Future<void> createPlan(
      {required String name,
      required int durationDays,
      required double price,
      String? benefits}) async {
    final service = AccountService.instance;
    if (service != null) {
      await service.createPremiumPlan(
          name: name,
          durationDays: durationDays,
          price: price,
          benefits: benefits);
      return refresh();
    }
    final db = await AppDatabase.instance.database;
    await db.insert('premium_plans', {
      'id': _uuid.v4(),
      'name': name.trim(),
      'duration_days': durationDays,
      'price': price,
      'benefits': benefits,
      'active': 1,
      'created_at': DateTime.now().toIso8601String()
    });
  }

  /// Une offre retirée n'est plus proposée ; les abonnements continuent.
  Future<void> setPlanActive(String id, {required bool active}) async {
    final service = AccountService.instance;
    if (service != null) {
      await service.setPremiumPlanActive(id, active: active);
      return refresh();
    }
    final db = await AppDatabase.instance.database;
    await db.update('premium_plans', {'active': active ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<PremiumStatus> statusFor(String userId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('premium_subscriptions',
        where: 'user_id = ?', whereArgs: [userId]);
    final now = DateTime.now();
    DateTime? until;
    for (final row in rows) {
      final end = DateTime.tryParse(row['expires_at'] as String? ?? '');
      if (row['status'] == 'ACTIVE' &&
          end != null &&
          end.isAfter(until ?? now)) {
        until = end.toLocal();
      }
    }
    return PremiumStatus(
        activeUntil: until,
        pending: rows.any((row) => row['status'] == 'PENDING'));
  }

  Future<void> request({required String userId, required String planId}) async {
    final service = AccountService.instance;
    if (service != null) {
      await service.requestPremium(planId);
      return refresh();
    }
    final db = await AppDatabase.instance.database;
    await db.insert('premium_subscriptions', {
      'id': _uuid.v4(),
      'user_id': userId,
      'plan_id': planId,
      'status': 'PENDING',
      'requested_at': DateTime.now().toIso8601String()
    });
  }

  /// Numéros sur lesquels payer. Vide sans serveur ou sans compte.
  Future<PremiumPaymentInfo> paymentInfo() async => PremiumPaymentInfo.fromMap(
      await AccountService.instance?.premiumPaymentInfo() ?? const {});

  Future<void> savePaymentInfo(PremiumPaymentInfo info) async =>
      AccountService.instance?.savePremiumPaymentInfo(info);

  /// Référence reçue après le paiement, pour que l'administrateur le retrouve.
  Future<void> setReference(String reference) async =>
      AccountService.instance?.setPremiumReference(reference);

  /// Vrai si ce compte peut payer en ligne. Demande Internet.
  Future<bool> paymentsOpen() async =>
      await AccountService.instance?.paymentsOpen() ?? false;

  /// Relit les paiements que ce compte a laissés en cours, par exemple si
  /// l'application a été fermée avant la confirmation. Renvoie vrai s'il y en
  /// avait.
  Future<bool> settlePayments() async {
    final service = AccountService.instance;
    if (service == null) return false;
    final rows = await service.premiumPayments(mine: true);
    if (!rows.any((row) => row['status'] == 'PENDING')) return false;
    await service.checkPayments();
    return true;
  }

  /// Fait vérifier un paiement, puis met à jour la copie locale.
  Future<PaymentStatus> checkPayment(String id) async {
    final service = AccountService.instance!;
    await service.checkPayments();
    final payments = await service.premiumPayments(mine: true);
    await refresh();
    for (final row in payments) {
      if (row['id'] == id) return PremiumPayment.fromMap(row).status;
    }
    return PaymentStatus.pending;
  }

  Future<List<PremiumPayment>> payments() async => [
        for (final row
            in await AccountService.instance!.premiumPayments(mine: false))
          PremiumPayment.fromMap(row)
      ];

  Future<List<PremiumRequest>> pendingRequests() async {
    final service = AccountService.instance;
    final List<Map<String, Object?>> rows;
    if (service != null) {
      rows = await service.pendingPremiumRequests();
    } else {
      final db = await AppDatabase.instance.database;
      rows = await db.rawQuery('''
        SELECT s.id, u.name AS user_name, p.name AS plan_name, p.price
        FROM premium_subscriptions s
        INNER JOIN users u ON u.id = s.user_id
        INNER JOIN premium_plans p ON p.id = s.plan_id
        WHERE s.status = 'PENDING' ORDER BY s.requested_at ASC
      ''');
    }
    return [
      for (final row in rows)
        PremiumRequest(
            id: row['id'] as String,
            userName: row['user_name'] as String? ?? 'Candidat',
            planName: row['plan_name'] as String,
            price: row['price'] as num?,
            reference: row['payment_reference'] as String? ?? ''),
    ];
  }

  Future<void> review({required String id, required bool approved}) async {
    final service = AccountService.instance;
    if (service != null) {
      return service.reviewPremium(id, approved: approved);
    }
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final now = DateTime.now();
      await txn.update(
          'premium_subscriptions',
          {
            'status': approved ? 'ACTIVE' : 'REFUSED',
            'reviewed_at': now.toIso8601String(),
            if (approved) ...await _period(txn, id, now),
          },
          where: 'id = ?',
          whereArgs: [id]);
    });
  }

  /// Un renouvellement s'ajoute à la période en cours.
  static Future<Map<String, Object?>> _period(
      Transaction txn, String id, DateTime now) async {
    final request = (await txn.rawQuery('''
      SELECT s.user_id, p.duration_days FROM premium_subscriptions s
      INNER JOIN premium_plans p ON p.id = s.plan_id WHERE s.id = ?
    ''', [id])).single;
    var start = now;
    for (final row in await txn.query('premium_subscriptions',
        where: "user_id = ? AND status = 'ACTIVE'",
        whereArgs: [request['user_id']])) {
      final end = DateTime.tryParse(row['expires_at'] as String? ?? '');
      if (end != null && end.isAfter(start)) start = end;
    }
    return {
      'starts_at': start.toIso8601String(),
      'expires_at': start
          .add(Duration(days: request['duration_days'] as int))
          .toIso8601String(),
    };
  }
}
