import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../models/admin_question.dart';
import '../models/enums.dart';
import '../models/forum_post.dart';
import '../models/trainer_card.dart';
import '../models/tariff.dart';
import '../models/trainer_terms.dart';
import '../models/training_document.dart';
import 'account_service.dart';
import 'repositories/formation_participant_repository.dart';
import 'repositories/formation_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/user_repository.dart';
import 'sharing_service.dart';

/// Forum, groupes, documents et associations gardés sur l'appareil, pour la version de test :
/// une même personne écrit tour à tour comme candidat, formateur et
/// administrateur.
class LocalSharing implements SharingService {
  static const _postsKey = 'test_forum_posts';
  static const _documentsKey = 'test_training_documents';
  static const _cardKey = 'test_trainer_card';
  static const _linksKey = 'test_trainer_links';
  static const _termsKey = 'test_trainer_terms';
  static const _questionsKey = 'test_admin_questions';

  /// Le testeur n'a qu'un espace formateur : sa demande validée ouvre celui-ci.
  static const trainerCode = 'FORM-DEMO-01';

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

  /// La demande du testeur est validée : elle devient sa fiche.
  Future<void> approveTrainer(TrainerCard card) async {
    await _settings.set(SettingsRepository.kFormateurName, card.name.trim());
    await saveTrainerCard(card);
  }

  /// Version de test : entrer dans l'espace formateur l'ajoute à la liste, pour
  /// qu'un candidat puisse le suivre. Une fiche déjà enregistrée est gardée.
  Future<void> openTrainerSpace() async {
    if ((await _settings.get(_cardKey) ?? '').isNotEmpty) return;
    final card = await myTrainerCard();
    if (card != null) {
      await saveTrainerCard(TrainerCard(id: card.id, name: card.name));
    }
  }

  @override
  Future<TrainerCard?> myTrainerCard() async {
    final saved = await _settings.get(_cardKey);
    final card = saved == null || saved.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(saved) as Map<String, dynamic>;
    // Quitter l'espace formateur efface le nom courant, pas celui de la fiche.
    final names = [
      await _settings.get(SettingsRepository.kFormateurName),
      card['name'] as String?,
    ].map((name) => (name ?? '').trim()).where((name) => name.isNotEmpty);
    return TrainerCard.fromMap({
      ...card,
      'id': trainerCode,
      'name': names.firstOrNull ?? 'Centre de test',
    });
  }

  @override
  Future<void> saveTrainerCard(TrainerCard card) => _settings.set(
      _cardKey, jsonEncode({...card.details(), 'name': card.name.trim()}));

  @override
  Future<List<TrainerCard>> publicTrainers() async {
    final card = await myTrainerCard();
    if (card == null || !card.listed) return [];
    return [
      if (card.showPhone)
        card
      else
        TrainerCard.fromMap(
            {...card.details(), 'id': card.id, 'name': card.name, 'phone': ''}),
    ];
  }

  @override
  Future<void> requestTrainerLink(String trainerId,
      {String message = ''}) async {
    final links = await _read(_linksKey);
    for (final link in links) {
      if (link['status'] == TrainerLinkStatus.pending.code) {
        throw const AccountException('Votre demande est déjà en attente.');
      }
      if (link['status'] == TrainerLinkStatus.accepted.code) {
        throw const AccountException(
            'Vous êtes déjà membre chez ce formateur.');
      }
    }
    final user = await UserRepository().currentUser();
    // Un seul candidat et un seul formateur sur l'appareil. Après un refus, le
    // testeur peut redemander tout de suite, sans attendre une semaine.
    await _write(_linksKey, [
      {
        'id': const Uuid().v4(),
        'trainer_id': trainerId,
        'candidate_name': user?.name ?? 'Candidat Test',
        'cycle': user?.cycle.code,
        'concours_type': user?.concoursType.code,
        'message': message.trim(),
        'status': TrainerLinkStatus.pending.code,
      },
    ]);
  }

  @override
  Future<List<TrainerLink>> myTrainers() async {
    final trainer = await myTrainerCard();
    return [
      for (final link in await _read(_linksKey))
        TrainerLink.fromMap({
          ...link,
          'name': trainer?.name,
          'city': trainer?.city,
          'phone': trainer?.showPhone == true ? trainer?.phone : '',
        }),
    ];
  }

  @override
  Future<List<TrainerLink>> myMembers() async => [
        for (final link in await _read(_linksKey))
          if (link['status'] != TrainerLinkStatus.refused.code)
            TrainerLink.fromMap({...link, 'name': link['candidate_name']}),
      ];

  @override
  Future<void> reviewTrainerLink(String id, {required bool approved}) async =>
      _write(_linksKey, [
        for (final link in await _read(_linksKey))
          link['id'] != id
              ? link
              : {
                  ...link,
                  'status': (approved
                          ? TrainerLinkStatus.accepted
                          : TrainerLinkStatus.refused)
                      .code
                },
      ]);

  /// Le candidat de l'appareil suit-il le formateur de l'appareil : membre
  /// accepté, ou inscription validée à l'une de ses formations ?
  Future<bool> followsTrainer() async {
    for (final link in await myTrainers()) {
      if (link.status == TrainerLinkStatus.accepted) return true;
    }
    final enrollments = FormationParticipantRepository();
    for (final session in await FormationRepository().all()) {
      final found = await enrollments.enrollmentsForFormation(session.id);
      if (found.any((enrollment) => enrollment.isApproved)) return true;
    }
    return false;
  }

  /// Un seul formateur sur l'appareil : ses conditions valent pour sa fiche et
  /// pour toutes ses formations.
  @override
  Future<TrainerTerms> myTrainerTerms() async {
    final card = await myTrainerCard();
    return TrainerTerms.fromMap({
      ...await _savedTerms(),
      'trainer_id': card?.id,
      'name': card?.name,
      'numbers_shown': true,
    });
  }

  @override
  Future<TrainerTerms?> trainerTerms(String trainerId) async {
    final terms = await myTrainerTerms();
    if (await _role() == UserRole.formateur || await followsTrainer()) {
      return terms;
    }
    return terms.withoutNumbers;
  }

  @override
  Future<TrainerTerms?> trainingTerms(String sessionId) =>
      trainerTerms(trainerCode);

  @override
  Future<void> saveTrainerTerms(TrainerTerms terms) async {
    final problem = terms.problem;
    if (problem != null) throw AccountException(problem);
    await _settings.set(
        _termsKey,
        jsonEncode({
          ...await _savedTerms(),
          'conditions': terms.conditions.trim(),
          'payment_methods': [for (final m in terms.methods) m.toMap()],
        }));
  }

  @override
  Future<void> saveTrainerPrices(List<Tariff> prices) async => _settings.set(
      _termsKey,
      jsonEncode({
        ...await _savedTerms(),
        'prices': [for (final price in prices) price.toMap()],
      }));

  Future<Map<String, dynamic>> _savedTerms() async {
    final saved = await _settings.get(_termsKey);
    if (saved == null || saved.isEmpty) return const {};
    return jsonDecode(saved) as Map<String, dynamic>;
  }

  @override
  Future<List<AdminQuestion>> myAdminQuestions() async => [
        for (final row in (await _read(_questionsKey)).reversed)
          AdminQuestion.fromMap(row),
      ];

  static String _checked(String text, int max, String problem) {
    final clean = text.trim();
    if (clean.isEmpty || clean.length > max) throw AccountException(problem);
    return clean;
  }

  /// La version de test ouvre tout : pas d'abonnement demandé.
  @override
  Future<void> askAdmin(
      {required String title, required String question}) async {
    final rows = await _read(_questionsKey);
    final cleanTitle = _checked(title, AdminQuestion.maxTitle,
        'Donnez un titre de 120 caractères au plus.');
    final clean = _checked(question, AdminQuestion.maxQuestion,
        'Écrivez votre question en 1 000 caractères au plus.');
    if (rows.where((row) => row['answered_at'] == null).length >=
        AdminQuestion.maxWaiting) {
      throw const AccountException('Vous avez déjà 5 questions sans réponse. '
          'Attendez une réponse avant d\'en poser une autre.');
    }
    await _write(_questionsKey, [
      ...rows,
      {
        'id': const Uuid().v4(),
        'user_name':
            (await UserRepository().currentUser())?.name ?? 'Candidat Test',
        'title': cleanTitle,
        'question': clean,
        'asked_at': DateTime.now().toUtc().toIso8601String(),
      },
    ]);
  }

  @override
  Future<void> seeAdminAnswers() async => _write(_questionsKey, [
        for (final row in await _read(_questionsKey)) {...row, 'seen': true},
      ]);

  @override
  Future<List<AdminQuestion>> adminQuestions() async {
    final all = [
      for (final row in await _read(_questionsKey)) AdminQuestion.fromMap(row),
    ];
    return [
      ...all.where((question) => !question.isAnswered),
      ...all.where((question) => question.isAnswered).toList()
        ..sort((a, b) => b.answeredAt!.compareTo(a.answeredAt!)),
    ];
  }

  @override
  Future<void> answerAdminQuestion(String id, String answer) async {
    final clean = _checked(answer, AdminQuestion.maxAnswer,
        'Écrivez votre réponse en 3 000 caractères au plus.');
    await _write(_questionsKey, [
      for (final row in await _read(_questionsKey))
        row['id'] != id
            ? row
            : {
                ...row,
                'answer': clean,
                'answered_at': DateTime.now().toUtc().toIso8601String(),
                'seen': false,
              },
    ]);
  }

  @override
  Future<void> deleteAdminQuestion(String id) async {
    final admin = await _role() == UserRole.admin;
    await _write(_questionsKey, [
      for (final row in await _read(_questionsKey))
        if (row['id'] != id || (!admin && row['answered_at'] != null)) row,
    ]);
  }

  @override
  Future<void> endTrainerLink(String id) async {
    // Comme sur le serveur : retiré par le formateur, le candidat le voit.
    if (await _role() == UserRole.formateur) {
      return reviewTrainerLink(id, approved: false);
    }
    await _write(_linksKey, [
      for (final link in await _read(_linksKey))
        if (link['id'] != id) link,
    ]);
  }
}
