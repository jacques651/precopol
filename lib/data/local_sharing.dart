import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../models/enums.dart';
import '../models/forum_post.dart';
import '../models/training_document.dart';
import 'account_service.dart';
import 'repositories/formation_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/user_repository.dart';
import 'sharing_service.dart';

/// Forum, groupes et documents gardés sur l'appareil, pour la version de test :
/// une même personne écrit tour à tour comme candidat, formateur et
/// administrateur.
class LocalSharing implements SharingService {
  static const _postsKey = 'test_forum_posts';
  static const _documentsKey = 'test_training_documents';

  /// Android refuse de relire une valeur de plus de 2 Mo.
  static const maxDocumentBytes = 1024 * 1024;

  static String authorIdFor(UserRole role) => 'test-${role.code}';
  static String _fileKey(String id) => 'test_training_document_$id';

  final _settings = SettingsRepository();

  Future<List<Map<String, dynamic>>> _read(String key) async {
    final saved = await _settings.get(key);
    if (saved == null || saved.isEmpty) return [];
    return (jsonDecode(saved) as List).cast<Map<String, dynamic>>();
  }

  Future<void> _write(String key, List<Map<String, dynamic>> rows) =>
      _settings.set(key, jsonEncode(rows));

  /// Messages retenus, du plus récent au plus ancien.
  Future<List<ForumPost>> _posts(
          bool Function(Map<String, dynamic> row) keep) async =>
      [
        for (final row in (await _read(_postsKey)).reversed)
          if (keep(row)) ForumPost.fromMap(row),
      ];

  @override
  Future<List<ForumPost>> forumTopics({DateTime? before}) async => [
        for (final post in await _posts((row) => row['title'] != null))
          if (before == null || post.createdAt.isBefore(before)) post,
      ].take(AccountService.forumPageSize).toList();

  @override
  Future<List<ForumPost>> forumReplies(String topicId) async =>
      (await _posts((row) => row['parent_id'] == topicId)).reversed.toList();

  @override
  Future<List<ForumPost>> sessionMessages(String sessionId) =>
      _posts((row) => row['session_id'] == sessionId);

  @override
  Future<List<ForumPost>> reportedForumPosts() async {
    final role = await _role();
    final trainer = await _settings.currentFormateurCode();
    final mine = <String>{
      if (role == UserRole.formateur && trainer != null)
        for (final session
            in await FormationRepository().allForFormateur(trainer))
          session.id,
    };
    return _posts((row) =>
        (row['reports'] as int? ?? 0) > 0 &&
        (role == UserRole.admin || mine.contains(row['session_id'])));
  }

  Future<UserRole> _role() async =>
      UserRoleX.fromCode(await _settings.get(SettingsRepository.kUserRole));

  @override
  Future<void> createForumPost(
      {required String body,
      String? title,
      String? sessionId,
      String? parentId}) async {
    final role = await _role();
    final name = switch (role) {
      UserRole.candidat => (await UserRepository().currentUser())?.name,
      UserRole.formateur =>
        await _settings.get(SettingsRepository.kFormateurName),
      UserRole.admin => null,
    };
    final session = sessionId == null
        ? null
        : await FormationRepository().findById(sessionId);
    await _write(_postsKey, [
      ...await _read(_postsKey),
      {
        'id': const Uuid().v4(),
        'author_id': authorIdFor(role),
        'author_name': (name ?? '').trim().isEmpty ? 'Testeur' : name!.trim(),
        'author_role': role.code,
        'body': body.trim(),
        'title': title?.trim(),
        'session_id': sessionId,
        'session_name': session?.name,
        'parent_id': parentId,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'reports': 0,
      },
    ]);
  }

  @override
  Future<void> deleteForumPost(String id) async => _write(_postsKey, [
        for (final row in await _read(_postsKey))
          if (row['id'] != id && row['parent_id'] != id) row,
      ]);

  Future<void> _setReports(String id, int reports) async => _write(_postsKey, [
        for (final row in await _read(_postsKey))
          row['id'] == id ? {...row, 'reports': reports} : row,
      ]);

  @override
  Future<void> reportForumPost(String id) => _setReports(id, 1);

  @override
  Future<void> keepForumPost(String id) => _setReports(id, 0);

  @override
  Future<List<TrainingDocument>> trainingDocuments(String sessionId) async => [
        for (final row in (await _read(_documentsKey)).reversed)
          if (row['session_id'] == sessionId) TrainingDocument.fromMap(row),
      ];

  @override
  Future<void> addTrainingDocument(
      TrainingDocument document, Uint8List bytes) async {
    if (bytes.length > maxDocumentBytes) {
      throw const AccountException(
          'Dans la version de test, un document ne dépasse pas 1 Mo.');
    }
    await _settings.set(_fileKey(document.id), base64Encode(bytes));
    await _write(_documentsKey, [
      ...await _read(_documentsKey),
      {
        'id': document.id,
        'session_id': document.sessionId,
        'title': document.title,
        'kind': document.kind.code,
        'extension': document.extension,
      },
    ]);
  }

  @override
  Future<Uint8List> readTrainingDocument(TrainingDocument document) async {
    final saved = await _settings.get(_fileKey(document.id));
    if (saved == null) {
      throw const AccountException('Ce document n\'est plus sur l\'appareil.');
    }
    return base64Decode(saved);
  }

  @override
  Future<void> deleteTrainingDocument(TrainingDocument document) async {
    await _write(_documentsKey, [
      for (final row in await _read(_documentsKey))
        if (row['id'] != document.id) row,
    ]);
    await _settings.remove(_fileKey(document.id));
  }
}
