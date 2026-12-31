import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/ai/resilient_ai_service.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/ai_quiz_service.dart';
import 'package:police_concours_bf/data/repositories/settings_repository.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/screens/ai_limits_screen.dart';
import 'package:police_concours_bf/screens/chat_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Server extends Fake implements AccountService {
  AccountException? failure;
  bool signedIn = true;
  Object? asked;
  AiLimits limits = (enabled: false, candidate: 10, staff: 50, total: 300);

  @override
  Future<Account?> cached() async => signedIn
      ? Account.fromMap(const {
          'id': 'awa',
          'name': 'Awa',
          'cycle': 'OFFICIER',
          'concours_type': 'PRO',
          'role': 'CANDIDAT',
        })
      : null;

  @override
  Future<AiAllowance> aiAllowance() async =>
      (enabled: true, used: 1, limit: 10);

  @override
  Future<String> askAssistant(
      {required String system,
      required Object user,
      required int maxTokens}) async {
    asked = user;
    if (failure != null) throw failure!;
    return 'Réponse du serveur';
  }

  @override
  Future<AiLimits> aiLimits() async => limits;

  @override
  Future<void> saveAiLimits(AiLimits value) async => limits = value;
}

void main() {
  late _Server server;
  setUp(() => AccountService.instance = server = _Server());
  tearDown(() => AccountService.instance = null);

  Future<dynamic> ask() => ResilientAiService(settings: SettingsRepository())
      .ask(question: 'Quel délai ?', context: '### Loi\nVingt-quatre heures');

  test('avec un compte, la question passe par le serveur', () async {
    final answer = await ask();
    expect(answer.text, 'Réponse du serveur');
    expect(answer.usedRemote, isTrue);
    expect(server.asked, contains('Quel délai ?'));
  });

  test('limite atteinte : la banque répond et la raison est donnée', () async {
    server.failure = const AccountException('Revenez demain.');
    final answer = await ask();
    expect(answer.text, contains('Vingt-quatre heures'));
    expect(answer.notice, 'Revenez demain.');
  });

  test('sans Internet ou sans compte : la banque répond', () async {
    server.failure = const AccountException('x', offline: true);
    expect((await ask()).notice, isNull);
    server
      ..signedIn = false
      ..asked = null;
    expect((await ask()).text, contains('Vingt-quatre heures'));
    expect(server.asked, isNull);
    expect(AiQuizService.notReady, contains('Connectez-vous'));
  });

  testWidgets('une question sans texte trouvé ne bloque pas la suivante',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    final directory = Directory.systemTemp.createTempSync('preco_ia_');
    await tester.runAsync(() async {
      await databaseFactory.setDatabasesPath(directory.path);
      await AppDatabase.instance.database;
    });
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: const MaterialApp(home: ChatScreen())));
    await tester.pumpAndSettle();
    expect(find.textContaining('aujourd\'hui : 1 sur 10'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'xyzxyz');
    await tester.tap(find.byTooltip('Envoyer'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Aucun texte de la banque'), findsOneWidget);
    expect(find.textContaining('réfléchit'), findsNothing);
    await tester.runAsync(AppDatabase.instance.close);
    directory.deleteSync(recursive: true);
  });

  testWidgets('l\'administrateur règle les limites', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AiLimitsScreen()));
    await tester.pumpAndSettle();
    final field =
        find.widgetWithText(TextField, 'Demandes par jour et par candidat');
    await tester.enterText(field, '');
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    expect(find.textContaining('Indiquez trois nombres'), findsOneWidget);
    await tester.enterText(field, '5');
    await tester.tap(find.byType(Switch));
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    expect(server.limits, (enabled: true, candidate: 5, staff: 50, total: 300));
  });
}
