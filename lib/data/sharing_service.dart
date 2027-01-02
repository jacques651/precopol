import 'dart:typed_data';

import '../config/public_test.dart';
import '../models/admin_question.dart';
import '../models/forum_post.dart';
import '../models/trainer_card.dart';
import '../models/tariff.dart';
import '../models/trainer_terms.dart';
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

  /// Conditions et moyens de paiement d'un formateur de la liste, ou de celui
  /// d'une formation. Lisible sans compte, mais les numéros n'arrivent qu'au
  /// candidat accepté. Null si la fiche ou la formation n'est plus proposée.
  Future<TrainerTerms?> trainerTerms(String trainerId);
  Future<TrainerTerms?> trainingTerms(String sessionId);

  /// Ceux du formateur connecté, avec les numéros.
  Future<TrainerTerms> myTrainerTerms();
  Future<void> saveTrainerTerms(TrainerTerms terms);

  /// Tarifs que le formateur demande à ses candidats, affichés sur sa fiche.
  Future<void> saveTrainerPrices(List<Tariff> prices);

  /// Questions du candidat à l'administrateur, de la plus récente à la plus
  /// ancienne. Les réponses se lisent encore après la fin de l'abonnement.
  Future<List<AdminQuestion>> myAdminQuestions();

  /// Réservé aux abonnés Premium, avec 5 questions sans réponse au plus.
  Future<void> askAdmin({required String title, required String question});

  /// Le candidat a lu les réponses.
  Future<void> seeAdminAnswers();

  /// Questions de tous, sans réponse d'abord. Réservé à l'administrateur.
  Future<List<AdminQuestion>> adminQuestions();

  /// Répond, ou corrige une réponse déjà envoyée.
  Future<void> answerAdminQuestion(String id, String answer);

  /// Le candidat retire une question sans réponse ; l'administrateur, toutes.
  Future<void> deleteAdminQuestion(String id);
}
