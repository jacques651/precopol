import 'dart:typed_data';

import '../config/public_test.dart';
import '../models/forum_post.dart';
import '../models/training_document.dart';
import '../state/app_state.dart';
import 'account_service.dart';
import 'local_sharing.dart';

/// Forum, groupes et documents de formation : le serveur commun, ou l'appareil
/// lui-même dans la version de test publique.
abstract interface class SharingService {
  static SharingService? get instance =>
      AccountService.instance ?? (kPublicTest ? LocalSharing() : null);

  /// Auteur des messages écrits par la personne qui utilise l'application.
  static String? authorId(AppState state) =>
      kPublicTest ? LocalSharing.authorIdFor(state.role) : state.account?.id;

  Future<List<TrainingDocument>> trainingDocuments(String sessionId);
  Future<void> addTrainingDocument(TrainingDocument document, Uint8List bytes);
  Future<Uint8List> readTrainingDocument(TrainingDocument document);
  Future<void> deleteTrainingDocument(TrainingDocument document);

  Future<List<ForumPost>> forumTopics({DateTime? before});
  Future<List<ForumPost>> forumReplies(String topicId);
  Future<List<ForumPost>> sessionMessages(String sessionId);
  Future<void> createForumPost(
      {required String body,
      String? title,
      String? sessionId,
      String? parentId});
  Future<void> deleteForumPost(String id);
  Future<void> reportForumPost(String id);
  Future<List<ForumPost>> reportedForumPosts();
  Future<void> keepForumPost(String id);
}
