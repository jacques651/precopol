import 'dart:convert';

import 'package:uuid/uuid.dart';
import '../../config/public_test.dart';
import '../../models/account.dart';
import '../../models/trainer_card.dart';
import '../account_service.dart';
import '../app_database.dart';
import '../local_sharing.dart';
import 'formateur_code_repository.dart';
import 'settings_repository.dart';

class TrainerApplication {
  final String id, userId, name, status;
  final String? code;
  final String? candidateName;

  /// Renseignements donnés avec la demande.
  final TrainerCard card;
  const TrainerApplication(
      {required this.id,
      required this.userId,
      required this.name,
      required this.status,
      this.code,
      this.candidateName,
      required this.card});
  factory TrainerApplication.fromMap(
          Map<String, Object?> m, Map<String, dynamic> details) =>
      TrainerApplication(
          id: m['id'] as String,
          userId: m['user_id'] as String,
          name: m['display_name'] as String,
          status: m['status'] as String,
          code: m['formateur_code'] as String?,
          candidateName: m['candidate_name'] as String?,
          card: TrainerCard.fromMap({...details, 'name': m['display_name']}));
}

/// Demandes d'accès formateur : sur le serveur s'il est configuré, sinon dans
/// la base de l'appareil.
class TrainerApplicationRepository {
  AccountService? get _server => AccountService.instance;

  static TrainerApplication _fromServer(TrainerRequest r) => TrainerApplication(
      id: r.id,
      userId: r.userId,
      name: r.displayName,
      status: r.status,
      code: r.status == 'APPROVED' ? r.userId : null,
      candidateName: r.candidateName,
      card: r.card ?? TrainerCard(name: r.displayName, listed: false));

  final _uuid = const Uuid();
  final _codes = FormateurCodeRepository();
  final _settings = SettingsRepository();

  static String _detailsKey(String id) => 'trainer_application_$id';

  Future<TrainerApplication> _local(Map<String, Object?> row) async {
    final saved = await _settings.get(_detailsKey(row['id'] as String));
    return TrainerApplication.fromMap(
        row,
        saved == null || saved.isEmpty
            ? const {}
            : jsonDecode(saved) as Map<String, dynamic>);
  }

  Future<TrainerApplication?> latest(String userId) async {
    final server = _server;
    if (server != null) {
      final request = await server.latestTrainerRequest();
      // Accès retiré : la personne peut déposer une nouvelle demande.
      if (request == null || request.status == 'REVOKED') return null;
      return _fromServer(request);
    }
    final db = await AppDatabase.instance.database;
    final r = await db.rawQuery('''
      SELECT ta.*, u.name AS candidate_name
      FROM trainer_applications ta
      LEFT JOIN users u ON u.id = ta.user_id
      WHERE ta.user_id = ?
      ORDER BY ta.requested_at DESC
      LIMIT 1
    ''', [userId]);
    return r.isEmpty ? null : _local(r.first);
  }

  Future<void> request(String userId, TrainerCard card) async {
    final server = _server;
    if (server != null) return server.requestTrainerAccess(card);
    final db = await AppDatabase.instance.database;
    final id = _uuid.v4();
    await _settings.set(_detailsKey(id),
        jsonEncode({...card.details(), 'experience': card.experience.trim()}));
    await db.insert('trainer_applications', {
      'id': id,
      'user_id': userId,
      'display_name': card.name.trim(),
      'status': 'PENDING',
      'requested_at': DateTime.now().toIso8601String()
    });
  }

  Future<int> pendingCount() async => (await pending()).length;

  Future<List<TrainerApplication>> pending() async {
    final server = _server;
    if (server != null) {
      return (await server.pendingTrainerRequests()).map(_fromServer).toList();
    }
    final db = await AppDatabase.instance.database;
    final r = await db.rawQuery('''
      SELECT ta.*, u.name AS candidate_name
      FROM trainer_applications ta
      LEFT JOIN users u ON u.id = ta.user_id
      WHERE ta.status = 'PENDING'
      ORDER BY ta.requested_at ASC
    ''');
    return [for (final row in r) await _local(row)];
  }

  Future<void> review(TrainerApplication a, bool approved) async {
    final server = _server;
    if (server != null) {
      return server.reviewTrainerRequest(a.id, approved: approved);
    }
    final db = await AppDatabase.instance.database;
    String? code;
    if (approved && kPublicTest) {
      code = LocalSharing.trainerCode;
      await LocalSharing().approveTrainer(a.card);
    } else if (approved) {
      code = (await _codes.generate(label: a.name)).code;
    }
    await db.update(
        'trainer_applications',
        {
          'status': approved ? 'APPROVED' : 'REFUSED',
          'formateur_code': code,
          'reviewed_at': DateTime.now().toIso8601String()
        },
        where: 'id = ?',
        whereArgs: [a.id]);
  }
}
