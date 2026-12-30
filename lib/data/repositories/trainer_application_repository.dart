import 'package:uuid/uuid.dart';
import '../app_database.dart';
import 'formateur_code_repository.dart';

class TrainerApplication {
  final String id, userId, name, status;
  final String? code;
  final String? candidateName;
  const TrainerApplication(
      {required this.id,
      required this.userId,
      required this.name,
      required this.status,
      this.code,
      this.candidateName});
  factory TrainerApplication.fromMap(Map<String, Object?> m) =>
      TrainerApplication(
          id: m['id'] as String,
          userId: m['user_id'] as String,
          name: m['display_name'] as String,
          status: m['status'] as String,
          code: m['formateur_code'] as String?,
          candidateName: m['candidate_name'] as String?);
}

class TrainerApplicationRepository {
  final _uuid = const Uuid();
  final _codes = FormateurCodeRepository();
  Future<TrainerApplication?> latest(String userId) async {
    final db = await AppDatabase.instance.database;
    final r = await db.rawQuery('''
      SELECT ta.*, u.name AS candidate_name
      FROM trainer_applications ta
      LEFT JOIN users u ON u.id = ta.user_id
      WHERE ta.user_id = ?
      ORDER BY ta.requested_at DESC
      LIMIT 1
    ''', [userId]);
    return r.isEmpty ? null : TrainerApplication.fromMap(r.first);
  }

  Future<void> request(String userId, String name) async {
    final db = await AppDatabase.instance.database;
    await db.insert('trainer_applications', {
      'id': _uuid.v4(),
      'user_id': userId,
      'display_name': name,
      'status': 'PENDING',
      'requested_at': DateTime.now().toIso8601String()
    });
  }

  Future<int> pendingCount() async => (await pending()).length;

  Future<List<TrainerApplication>> pending() async {
    final db = await AppDatabase.instance.database;
    final r = await db.rawQuery('''
      SELECT ta.*, u.name AS candidate_name
      FROM trainer_applications ta
      LEFT JOIN users u ON u.id = ta.user_id
      WHERE ta.status = 'PENDING'
      ORDER BY ta.requested_at ASC
    ''');
    return r.map(TrainerApplication.fromMap).toList();
  }

  Future<void> review(TrainerApplication a, bool approved) async {
    final db = await AppDatabase.instance.database;
    String? code;
    if (approved) code = (await _codes.generate(label: a.name)).code;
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
