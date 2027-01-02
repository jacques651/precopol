import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/config/public_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/local_sharing.dart';
import 'package:police_concours_bf/data/repositories/formation_repository.dart';
import 'package:police_concours_bf/data/repositories/settings_repository.dart';
import 'package:police_concours_bf/data/repositories/trainer_application_repository.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/trainer_card.dart';
import 'package:police_concours_bf/models/trainer_terms.dart';
import 'package:police_concours_bf/models/training_document.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final sharing = LocalSharing();
  final settings = SettingsRepository();
  late Directory root;

  Future<void> be(UserRole role) =>
      settings.set(SettingsRepository.kUserRole, role.code);

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    root = await Directory.systemTemp.createTemp('partage_');
    await databaseFactory.setDatabasesPath(root.path);
    await AppDatabase.instance.database;
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  test('conditions d\'un formateur : le numéro après l\'acceptation', () async {
    await be(UserRole.formateur);
    await sharing.saveTrainerTerms(const TrainerTerms(
        conditions: ' Payer le 5 ',
        methods: [PaymentMethod(name: 'Orange Money', number: '70')]));
    expect((await sharing.myTrainerTerms()).methods.single.number, '70');
    await expectLater(
        sharing.saveTrainerTerms(
            const TrainerTerms(methods: [PaymentMethod(name: ' ')])),
        throwsA(isA<AccountException>()));

    await be(UserRole.candidat);
    final before = (await sharing.trainerTerms(LocalSharing.trainerCode))!;
    expect(before.conditions, 'Payer le 5');
    expect(before.methods.single.name, 'Orange Money');
    expect(before.methods.single.number, isEmpty);
    expect(before.numbersShown, isFalse);

    await settings.set(
        'test_trainer_links',
        '[{"id":"l","name":"A","status":"ACCEPTED",'
            '"trainer_id":"${LocalSharing.trainerCode}"}]');
    final after = (await sharing.trainingTerms('s'))!;
    expect(after.numbersShown, isTrue);
    expect(after.methods.single.number, '70');
  });

  test('une question à l\'administrateur, sa réponse, puis sa lecture',
      () async {
    await be(UserRole.candidat);
    await sharing.askAdmin(title: 'Examen', question: ' Quand ? ');
    for (var i = 0; i < 4; i++) {
      await sharing.askAdmin(title: 'T', question: '$i');
    }
    await expectLater(sharing.askAdmin(title: 'T', question: 'trop'),
        throwsA(isA<AccountException>()));

    await be(UserRole.admin);
    final first = (await sharing.adminQuestions()).first;
    expect(first.question, 'Quand ?');
    await sharing.answerAdminQuestion(first.id, 'En mars');
    expect((await sharing.adminQuestions()).last.id, first.id);

    await be(UserRole.candidat);
    final answered =
        (await sharing.myAdminQuestions()).firstWhere((q) => q.isAnswered);
    expect([answered.title, answered.answer], ['Examen', 'En mars']);
    expect(answered.seen, isFalse);
    await sharing.seeAdminAnswers();
    expect((await sharing.myAdminQuestions()).every((q) => q.seen), isTrue);
    // Une question répondue reste ; une autre peut être retirée.
    await sharing.deleteAdminQuestion(answered.id);
    expect(await sharing.myAdminQuestions(), hasLength(5));
    await sharing
        .deleteAdminQuestion((await sharing.myAdminQuestions()).first.id);
    expect(await sharing.myAdminQuestions(), hasLength(4));
  });

  test('un sujet, sa réponse, un signalement puis la modération', () async {
    await be(UserRole.candidat);
    await sharing.createForumPost(title: 'Question', body: 'Un texte');
    final topic = (await sharing.forumTopics()).single;
    expect(topic.authorId, LocalSharing.authorIdFor(UserRole.candidat));

    await be(UserRole.formateur);
    await sharing.createForumPost(parentId: topic.id, body: 'Une réponse');
    expect((await sharing.forumReplies(topic.id)).single.authorRole,
        UserRole.formateur);
    expect(await sharing.forumTopics(), hasLength(1));

    await sharing.reportForumPost(topic.id);
    // Le forum général se modère dans l'espace administrateur.
    expect(await sharing.reportedForumPosts(), isEmpty);
    await be(UserRole.admin);
    expect((await sharing.reportedForumPosts()).single.id, topic.id);
    await sharing.keepForumPost(topic.id);
    expect(await sharing.reportedForumPosts(), isEmpty);
    await sharing.deleteForumPost(topic.id);
    expect(await sharing.forumTopics(), isEmpty);
    expect(await sharing.forumReplies(topic.id), isEmpty);
  });

  test('les documents d\'une formation restent sur l\'appareil', () async {
    const document = TrainingDocument(
        id: 'd1',
        sessionId: 's1',
        title: 'Sujet 1',
        kind: DocumentKind.sujet,
        extension: 'pdf');
    await sharing.addTrainingDocument(document, Uint8List.fromList([1, 2, 3]));
    final saved = (await sharing.trainingDocuments('s1')).single;
    expect(saved.kind, DocumentKind.sujet);
    expect(await sharing.readTrainingDocument(saved), [1, 2, 3]);
    expect(await sharing.trainingDocuments('s2'), isEmpty);
    await expectLater(
        sharing.addTrainingDocument(
            document, Uint8List(LocalSharing.maxDocumentBytes + 1)),
        throwsA(isA<AccountException>()));
    await sharing.deleteTrainingDocument(saved);
    expect(await sharing.trainingDocuments('s1'), isEmpty);
  });

  test('entrer dans l\'espace formateur le rend visible aux candidats',
      () async {
    await sharing.openTrainerSpace();
    final trainer = (await sharing.publicTrainers()).single;
    expect(trainer.name, 'Centre de test');
    await sharing
        .saveTrainerCard(const TrainerCard(name: 'Centre A', listed: false));
    await sharing.openTrainerSpace();
    expect(await sharing.publicTrainers(), isEmpty);
  });

  test('un formateur validé est suivi par un candidat, puis le retire',
      () async {
    expect(await sharing.publicTrainers(), isEmpty);
    await sharing.approveTrainer(
        const TrainerCard(name: 'Centre A', city: 'Bobo', phone: '70'));
    final trainer = (await sharing.publicTrainers()).single;
    expect(
        (trainer.name, trainer.city, trainer.phone), ('Centre A', 'Bobo', ''));
    expect((await sharing.myTrainerCard())!.phone, '70');

    await be(UserRole.candidat);
    await sharing.requestTrainerLink(trainer.id, message: ' Bonjour ');
    await expectLater(sharing.requestTrainerLink(trainer.id),
        throwsA(isA<AccountException>()));
    expect((await sharing.myTrainers()).single.name, 'Centre A');

    await be(UserRole.formateur);
    final asked = (await sharing.myMembers()).single;
    expect(
        (asked.message, asked.status), ('Bonjour', TrainerLinkStatus.pending));
    await sharing.reviewTrainerLink(asked.id, approved: true);
    expect(
        (await sharing.myMembers()).single.status, TrainerLinkStatus.accepted);
    await sharing.endTrainerLink(asked.id);
    expect(await sharing.myMembers(), isEmpty);

    await be(UserRole.candidat);
    expect(
        (await sharing.myTrainers()).single.status, TrainerLinkStatus.refused);
    await sharing.requestTrainerLink(trainer.id);
    await sharing.endTrainerLink((await sharing.myTrainers()).single.id);
    expect(await sharing.myTrainers(), isEmpty);

    // Quitter l'espace formateur ne change pas le nom de la fiche.
    await settings.clearFormateur();
    expect((await sharing.publicTrainers()).single.name, 'Centre A');
  });

  test('la demande de profil garde ses renseignements sur l\'appareil',
      () async {
    final repo = TrainerApplicationRepository();
    await repo.request(
        'u1',
        const TrainerCard(
            name: ' Centre B ', city: 'Kaya', experience: 'Dix ans'));
    final asked = (await repo.pending()).single;
    expect((asked.name, asked.card.city, asked.card.experience),
        ('Centre B', 'Kaya', 'Dix ans'));
    await repo.review(asked, true);
    expect((await repo.latest('u1'))!.status, 'APPROVED');
    expect((await sharing.publicTrainers()).map((t) => t.name),
        kPublicTest ? ['Centre B'] : isEmpty);
  });

  test('les informations d\'une formation s\'enregistrent sans serveur',
      () async {
    final repo = FormationRepository();
    final session = await repo.create(formateurCode: 'F', name: 'Soir');
    await repo.setDetails(session.id,
        listed: true, center: 'Bobo', startsOn: DateTime.utc(2027, 1, 5));
    final saved = await repo.findById(session.id);
    expect(saved!.center, 'Bobo');
    expect(saved.startsAt, '2027-01-05');
  });
}
