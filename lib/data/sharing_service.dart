import 'dart:typed_data';

import '../config/public_test.dart';
import '../models/forum_post.dart';
import '../models/trainer_card.dart';
import '../models/training_document.dart';
import '../state/app_state.dart';
import 'account_service.dart';
import 'local_sharing.dart';

/// Forum, groupes, documents de formation et association aux formateurs : le serveur commun, ou l'appareil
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

  /// Formateurs validés qui acceptent d'être montrés. Lisible sans compte.
  Future<List<TrainerCard>> publicTrainers();

  /// Fiche du formateur connecté, avec ce qu'il ne montre pas.
  Future<TrainerCard?> myTrainerCard();

  /// Le nom se change dans « Mon profil », pas ici.
  Future<void> saveTrainerCard(TrainerCard card);

  /// Le candidat demande à devenir membre chez un formateur.
  Future<void> requestTrainerLink(String trainerId, {String message = ''});

  /// Formateurs du candidat, avec l'état de chaque demande.
  Future<List<TrainerLink>> myTrainers();

  /// Demandes en attente puis membres du formateur.
  Future<List<TrainerLink>> myMembers();
  Future<void> reviewTrainerLink(String id, {required bool approved});

  /// Le candidat annule sa demande ou quitte ; le formateur retire un membre.
  Future<void> endTrainerLink(String id);
}
