import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/repositories/candidate_training_repository.dart';
import 'package:police_concours_bf/data/repositories/formation_participant_repository.dart';
import 'package:police_concours_bf/data/repositories/formation_repository.dart';
import 'package:police_concours_bf/data/repositories/participant_repository.dart';
import 'package:police_concours_bf/data/repositories/payment_repository.dart';
import 'package:police_concours_bf/data/training_sync.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/payment.dart';
import 'package:police_concours_bf/screens/join_formation_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur. Les règles d'accès elles-mêmes sont testées dans `backend/`.
class _Server extends Fake implements AccountService {
  final sessions = <Map<String, dynamic>>[];
  final enrollments = <Map<String, dynamic>>[];
  final payments = <String, Map<String, dynamic>>{};
  var refusePayments = false;
  var me = 'formateur';
  var online = true;

  void _connect() {
    if (!online) throw const AccountException('Hors ligne', offline: true);
  }

  Map<String, dynamic> _enrollment(String id) =>
      enrollments.firstWhere((row) => row['id'] == id);

  @override
  Future<Account?> cached() async => Account.fromMap({
        'id': me,
        'name': 'Nom $me',
        'cycle': 'OFFICIER',
        'concours_type': 'PRO',
        'role': me == 'formateur' ? 'FORMATEUR' : 'CANDIDAT',
      });

  @override
  Future<TrainingRows> trainings() async {
    _connect();
    bool mine(Map<String, dynamic> row) =>
        me == 'formateur' || row['candidate_id'] == me;
    final visible = enrollments.where(mine).toList();
    return (
      sessions: [
        for (final row in sessions)
          if (me == 'formateur' ||
              visible.any((e) => e['session_id'] == row['id']))
            {...row},
      ],
      enrollments: [
        for (final row in visible) {...row}
      ],
      payments: [
        for (final row in payments.values)
          if (visible.any((e) => e['id'] == row['enrollment_id'])) {...row}
      ],
    );
  }

  @override
  Future<void> saveTrainingPayment(Map<String, Object?> payment) async {
    _connect();
    if (refusePayments) throw const AccountException('Refusé');
    payments[payment['id'] as String] = {...payment};
  }

  @override
  Future<void> deleteTrainingPayment(String id) async {
    _connect();
    payments.remove(id);
  }

  @override
  Future<String> createTrainingSession({
    required String name,
    required String concoursType,
    String? cycle,
    double feeAmount = 0,
  }) async {
    _connect();
    final id = 's${sessions.length}';
    sessions.add({
      'id': id,
      'trainer_id': me,
      'code': 'FORM-$id',
      'name': name,
      'concours_type': concoursType,
      'cycle': cycle,
      'fee_amount': feeAmount,
      'status': 'DRAFT',
      'created_at': '2026-12-31T00:00:00Z',
    });
    return id;
  }

  @override
  Future<void> setTrainingSessionStatus(String sessionId, String status) async {
    _connect();
    sessions.firstWhere((row) => row['id'] == sessionId)['status'] = status;
  }

  @override
  Future<void> requestTraining(String code) async {
    _connect();
    enrollments.add({
      'id': 'e${enrollments.length}',
      'session_id': sessions.firstWhere((row) => row['code'] == code)['id'],
      'candidate_id': me,
      'candidate_name': 'Nom $me',
      'candidate_cycle': 'OFFICIER',
      'candidate_type': 'PRO',
      'status': 'PENDING',
      'access': 'LOCKED',
      'requested_at': '2026-12-31T00:00:00Z',
      'updated_at': '2026-12-31T00:00:00Z',
    });
  }

  @override
  Future<void> reviewTraining(String enrollmentId,
      {required bool approved, required bool opensAccess}) async {
    _connect();
    _enrollment(enrollmentId)
      ..['status'] = approved ? 'APPROVED' : 'REFUSED'
      ..['access'] = opensAccess ? 'ACTIVE' : 'LOCKED';
  }

  @override
  Future<void> cancelTraining(String enrollmentId) async {
    _connect();
    _enrollment(enrollmentId)['status'] = 'CANCELLED';
  }

  @override
  Future<void> setTrainingAccess(String enrollmentId,
      {required bool opensAccess}) async {
    _connect();
    _enrollment(enrollmentId)['access'] = opensAccess ? 'ACTIVE' : 'LOCKED';
  }
}

void main() {
  late _Server server;
  late Directory root;
  final sync = TrainingSync.instance;
  final formations = FormationRepository();
  final enrollments = FormationParticipantRepository();
  final participants = ParticipantRepository();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  /// Passe à l'appareil d'une autre personne.
  Future<void> device(String account) async {
    await AppDatabase.instance.close();
    final folder = Directory('${root.path}/$account');
    await folder.create();
    await databaseFactory.setDatabasesPath(folder.path);
    server.me = account;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('preco_formations_');
    AccountService.instance = server = _Server();
    await device('formateur');
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  Future<String> openSession({double fee = 0}) async {
    final session = await formations.create(
        formateurCode: 'formateur',
        name: 'Session',
        cycle: 'OFFICIER',
        feeAmount: fee);
    await formations.setSessionStatus(session.id, TrainingSessionStatus.open);
    return session.code;
  }

  Future<CandidateTraining> training() async =>
      (await CandidateTrainingRepository().allForParticipant('awa')).single;

  test('demande, validation et réponse passent d\'un appareil à l\'autre',
      () async {
    final code = await openSession();
    await device('awa');
    await enrollments.requestOnline(code);
    expect((await training()).enrollment.enrollmentStatus,
        TrainingEnrollmentStatus.pending);

    await device('formateur');
    await sync.refresh();
    expect(await enrollments.pendingCountForFormateur('formateur'), 1);
    // Pas encore validée : absente de la liste des participants.
    expect(await participants.allForFormateurCode('formateur'), isEmpty);
    final request = (await enrollments.enrollmentDetails('s0')).single;
    expect(request.participant.name, 'Nom awa');
    await enrollments.reviewEnrollment(
        enrollmentId: request.enrollment.id, approved: true);
    expect(
        (await participants.allForFormateurCode('formateur')).single.id, 'awa');
    expect(await participants.isEnrolledOnline('awa'), isTrue);

    await device('awa');
    await sync.refresh();
    expect((await training()).enrollment.canUsePrivateSpace, isTrue);
  });

  test('l\'accès payant suit le paiement, même enregistré hors ligne',
      () async {
    final code = await openSession(fee: 5000);
    await device('awa');
    await enrollments.requestOnline(code);
    await device('formateur');
    await sync.refresh();
    await enrollments.reviewEnrollment(enrollmentId: 'e0', approved: true);
    expect(server.enrollments.single['access'], 'LOCKED');

    server.online = false;
    await PaymentRepository().add(const Payment(
        id: '',
        participantId: 'awa',
        formationId: 's0',
        participantName: 'Awa',
        amount: 5000,
        expectedAmount: 5000,
        status: 'PAYE'));
    expect(await sync.pull(force: true), isFalse);
    expect(await enrollments.isMember(formationId: 's0', participantId: 'awa'),
        isTrue);
    expect(server.enrollments.single['access'], 'LOCKED');

    server.online = true;
    expect(await sync.pull(force: true), isTrue);
    expect(server.enrollments.single['access'], 'ACTIVE');
    expect(await enrollments.isMember(formationId: 's0', participantId: 'awa'),
        isTrue);
  });

  /// Session payante où Awa est inscrite, vue depuis l'appareil du formateur.
  Future<void> enrolled() async {
    final code = await openSession(fee: 5000);
    await device('awa');
    await enrollments.requestOnline(code);
    await device('formateur');
    await sync.refresh();
    await enrollments.reviewEnrollment(enrollmentId: 'e0', approved: true);
  }

  const payment = Payment(
      id: 'p',
      participantId: 'awa',
      formationId: 's0',
      participantName: 'Awa',
      amount: 2000,
      expectedAmount: 5000,
      status: 'PARTIEL',
      note: 'Note privée');
  final repo = PaymentRepository();
  Future<List<Payment>> read() =>
      repo.forTraining(participantId: 'awa', formationId: 's0');

  test('le candidat lit ses versements, sans la note du formateur', () async {
    await enrolled();
    server.online = false;
    await repo.add(payment);
    await sync.pull(force: true);
    expect(server.payments, isEmpty);
    server.online = true;
    await sync.refresh();
    expect(server.payments['p'], isNot(contains('note')));
    expect((await read()).single.note, 'Note privée');

    await device('awa');
    await sync.refresh();
    expect((await read()).single.amount, 2000);
    expect((await read()).single.note, isNull);

    await device('formateur');
    await repo.delete('p');
    await sync.refresh();
    expect(server.payments, isEmpty);
    await device('awa');
    await sync.refresh();
    expect(await read(), isEmpty);
  });

  test('un versement refusé reste sur l\'appareil du formateur', () async {
    await enrolled();
    server.refusePayments = true;
    await repo.add(payment);
    await sync.refresh();
    await sync.refresh();
    expect((await read()).single.amount, 2000);
    server.refusePayments = false;
    await repo.update((await read()).single);
    await sync.refresh();
    expect(server.payments.keys, ['p']);
  });

  test('sur un appareil partagé, un versement attend son formateur', () async {
    await enrolled();
    server.online = false;
    await repo.add(payment);
    await sync.pull(force: true);
    server
      ..online = true
      ..me = 'awa';
    await sync.refresh();
    expect(server.payments, isEmpty);
    expect((await read()).single.note, 'Note privée');
    server.me = 'formateur';
    await sync.refresh();
    expect(server.payments.keys, ['p']);
  });

  test('hors ligne, la copie reste lisible et rien n\'est promis', () async {
    final code = await openSession();
    await device('awa');
    await enrollments.requestOnline(code);
    server.online = false;
    expect(await sync.pull(force: true), isFalse);
    expect((await training()).formation.name, 'Session');
    await expectLater(
        enrollments.cancelEnrollment('e0'), throwsA(isA<AccountException>()));
    expect((await training()).enrollment.enrollmentStatus,
        TrainingEnrollmentStatus.pending);
  });

  test('un compte supprimé disparaît de la session', () async {
    final code = await openSession();
    await device('awa');
    await enrollments.requestOnline(code);
    await device('formateur');
    await sync.refresh();
    server.enrollments.clear();
    await sync.refresh();
    expect(await enrollments.pendingCountForFormateur('formateur'), 0);
  });

  testWidgets('rejoindre une session demande un compte', (tester) async {
    await tester.runAsync(() => AppDatabase.instance.database);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => AppState(),
      child: const MaterialApp(home: JoinFormationScreen()),
    ));
    final button = find.text('Créer un compte ou se connecter');
    for (var i = 0; i < 300 && button.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 5));
    }
    expect(button, findsOneWidget);
    expect(find.text('Code de session'), findsNothing);
  });
}
