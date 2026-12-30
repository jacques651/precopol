import 'package:uuid/uuid.dart';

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

class PremiumSubscription {
  final String id, userId, planId, status;
  final String? expiresAt;
  const PremiumSubscription(
      {required this.id,
      required this.userId,
      required this.planId,
      required this.status,
      this.expiresAt});
  bool get isActive =>
      status == 'ACTIVE' &&
      (expiresAt == null ||
          DateTime.tryParse(expiresAt!)?.isAfter(DateTime.now()) == true);
}

/// Premium autonome : séparé du rôle candidat et des formations encadrées.
class PremiumRepository {
  final _uuid = const Uuid();

  Future<List<PremiumPlan>> plans({bool activeOnly = true}) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('premium_plans',
        where: activeOnly ? 'active = 1' : null, orderBy: 'price ASC');
    return rows.map(PremiumPlan.fromMap).toList();
  }

  Future<PremiumPlan> createPlan(
      {required String name,
      required int durationDays,
      required double price,
      String? benefits}) async {
    final db = await AppDatabase.instance.database;
    final plan = PremiumPlan(
        id: _uuid.v4(),
        name: name.trim(),
        durationDays: durationDays,
        price: price,
        benefits: benefits);
    await db.insert('premium_plans', {
      'id': plan.id,
      'name': plan.name,
      'duration_days': plan.durationDays,
      'price': plan.price,
      'benefits': plan.benefits,
      'active': 1,
      'created_at': DateTime.now().toIso8601String()
    });
    return plan;
  }

  Future<PremiumSubscription?> currentFor(String userId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('premium_subscriptions',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'requested_at DESC',
        limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final subscription = PremiumSubscription(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        planId: row['plan_id'] as String,
        status: row['status'] as String,
        expiresAt: row['expires_at'] as String?);
    if (subscription.status == 'ACTIVE' && !subscription.isActive) {
      await db.update('premium_subscriptions', {'status': 'EXPIRED'},
          where: 'id = ?', whereArgs: [subscription.id]);
      return PremiumSubscription(
          id: subscription.id,
          userId: userId,
          planId: subscription.planId,
          status: 'EXPIRED',
          expiresAt: subscription.expiresAt);
    }
    return subscription;
  }

  Future<void> request({required String userId, required String planId}) async {
    final db = await AppDatabase.instance.database;
    await db.insert('premium_subscriptions', {
      'id': _uuid.v4(),
      'user_id': userId,
      'plan_id': planId,
      'status': 'PENDING',
      'requested_at': DateTime.now().toIso8601String()
    });
  }

  Future<List<Map<String, Object?>>> pendingRequests() async {
    final db = await AppDatabase.instance.database;
    return db.rawQuery(
        '''SELECT s.*, u.name AS user_name, p.name AS plan_name FROM premium_subscriptions s INNER JOIN users u ON u.id=s.user_id INNER JOIN premium_plans p ON p.id=s.plan_id WHERE s.status='PENDING' ORDER BY s.requested_at ASC''');
  }

  Future<void> review(
      {required String id,
      required bool approved,
      required int durationDays}) async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now();
    await db.update(
        'premium_subscriptions',
        {
          'status': approved ? 'ACTIVE' : 'REFUSED',
          'reviewed_at': now.toIso8601String(),
          'starts_at': approved ? now.toIso8601String() : null,
          'expires_at': approved
              ? now.add(Duration(days: durationDays)).toIso8601String()
              : null
        },
        where: 'id = ?',
        whereArgs: [id]);
  }
}
