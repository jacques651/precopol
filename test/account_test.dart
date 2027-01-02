import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/admin_account.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/repositories/progress_repository.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/screens/account_screen.dart';
import 'package:police_concours_bf/navigation/shell_nav.dart';
import 'package:police_concours_bf/screens/discover_screen.dart';
import 'package:police_concours_bf/screens/trainer_access_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur Supabase : comptes en mémoire, réseau coupable.
class _Server {
  String? lastSearch;
  String? newPassword;
  http.Request? assistantRequest;
  int assistantStatus = 200;
  bool online = true;
  bool sessionRevoked = false;
  int tokenLifetime = 3600;
  final profiles = <String, Map<String, dynamic>>{};

  String _token(String id) {
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + tokenLifetime;
    return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${part({'sub': id, 'exp': exp})}.${part('x')}';
  }

  Map<String, dynamic> _session(String id) => {
        'access_token': _token(id),
        'token_type': 'bearer',
        'expires_in': tokenLifetime,
        'refresh_token': 'refresh-$id',
        'user': {
          'id': id,
          'aud': 'authenticated',
          'email': '$id@test.bf',
          'app_metadata': <String, dynamic>{},
          'user_metadata': <String, dynamic>{},
          'created_at': '2026-12-30T00:00:00Z',
        },
      };

  Future<http.Response> handle(http.Request request) async {
    if (!online) throw http.ClientException('hors ligne');
    http.Response json(Object? body, [int status = 200]) =>
        http.Response(jsonEncode(body), status,
            headers: {
              'content-type': 'application/json',
              'x-supabase-api-version': '2024-01-01',
            },
            request: request);
    final path = request.url.path;
    if (path.endsWith('/signup')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final id = (body['email'] as String).split('@').first;
      final data = body['data'] as Map<String, dynamic>;
      profiles[id] = {'id': id, 'role': 'CANDIDAT', ...data};
      return json(_session(id));
    }
    if (path.endsWith('/token')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (request.url.queryParameters['grant_type'] == 'refresh_token') {
        return sessionRevoked
            ? json({'code': 'refresh_token_not_found', 'msg': 'x'}, 400)
            : json(_session((body['refresh_token'] as String)
                .substring('refresh-'.length)));
      }
      final id = (body['email'] as String).split('@').first;
      return body['password'] == 'motdepasse' && profiles.containsKey(id)
          ? json(_session(id))
          : json({'code': 'invalid_credentials', 'msg': 'x'}, 400);
    }
    if (path.endsWith('/user') && request.method == 'PUT') {
      newPassword = (jsonDecode(request.body) as Map)['password'] as String?;
      return json(_session('admin')['user']);
    }
    if (path.endsWith('/logout')) return http.Response('', 204);
    if (path.endsWith('/profiles')) {
      final role = request.url.queryParameters['role']?.substring(3);
      if (role != null) {
        lastSearch = request.url.queryParameters['name'];
        return json([
          for (final profile in profiles.values)
            if (profile['role'] == role) profile
        ]);
      }
      final id = request.url.queryParameters['id']!.substring(3);
      if (request.method == 'PATCH') {
        profiles[id]!.addAll(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('', 204, request: request);
      }
      return json([if (profiles[id] != null) profiles[id]]);
    }
    if (path.endsWith('/functions/v1/assistant')) {
      assistantRequest = request;
      return switch (assistantStatus) {
        200 => json({'answer': 'Bonjour'}),
        429 => json({'erreur': 'Revenez demain.'}, 429),
        final status => json({'message': 'Function not found'}, status),
      };
    }
    if (path.endsWith('/rpc/delete_my_account')) {
      profiles.clear();
      return http.Response('', 204, request: request);
    }
    return json({'message': 'inattendu : $path'}, 500);
  }

  AccountService service() =>
      SupabaseAccountService('https://serveur.test', 'publique',
          client: MockClient(handle));
}

void main() {
  late _Server server;
  late Directory directory;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('preco_compte_');
    await databaseFactory.setDatabasesPath(directory.path);
    server = _Server();
    AccountService.instance = server.service();
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await directory.delete(recursive: true);
  });

  void addProfile(String id, {String role = 'CANDIDAT'}) =>
      server.profiles[id] = {
        'id': id,
        'name': 'Nom $id',
        'cycle': 'COMMISSAIRE',
        'concours_type': 'PRO',
        'role': role,
        'trainer_name': role == 'FORMATEUR' ? 'Centre $id' : null,
      };

  Future<Account> signIn(String id) => AccountService.instance!
      .signIn(email: '$id@test.bf', password: 'motdepasse');

  /// Comme un redémarrage : nouvelle session en mémoire, mêmes données.
  Future<AppState> restart() async {
    AccountService.instance = server.service();
    final state = AppState();
    await state.load();
    return state;
  }

  test('les résultats obtenus sans compte rejoignent le compte', () async {
    final state = AppState();
    await state.load();
    await state.setProfile(Cycle.officier, ConcoursType.professionnel,
        name: 'Invité');
    final db = await AppDatabase.instance.database;
    final category = (await db.query('categories', limit: 1)).first['id']!;
    final progress = ProgressRepository();
    Future<void> practise(int answered, int correct) => progress.recordBatch(
        userId: state.user!.id,
        categoryId: category as int,
        answered: answered,
        correct: correct);
    await practise(10, 5);

    addProfile('awa');
    await state.useAccount(await signIn('awa'));
    expect(state.user!.id, 'awa');
    expect(state.cycle, Cycle.commissaire);
    await practise(10, 10);
    await state.logout();

    // Reprise sans compte, puis reconnexion : les résultats s'additionnent.
    await state.setProfile(Cycle.officier, ConcoursType.professionnel,
        name: 'Invité');
    await practise(20, 0);
    await state.useAccount(await signIn('awa'));
    final rows = await db.query('user_progress');
    expect(rows, hasLength(1));
    expect(rows.single['user_id'], 'awa');
    expect(rows.single['questions_answered'], 40);
    expect(rows.single['success_rate'], 37.5);
  });

  test('deux comptes sur le même appareil ne se mélangent pas', () async {
    addProfile('awa');
    addProfile('issa');
    final state = AppState();
    await state.load();
    await state.useAccount(await signIn('awa'));
    final db = await AppDatabase.instance.database;
    await db.insert('user_progress', {
      'id': 'p1',
      'user_id': 'awa',
      'category_id': (await db.query('categories', limit: 1)).first['id'],
    });
    await state.useAccount(await signIn('issa'));
    expect(state.user!.id, 'issa');
    expect((await db.query('user_progress')).single['user_id'], 'awa');
  });

  test('hors ligne : le compte et l\'espace restent ouverts', () async {
    addProfile('form', role: 'FORMATEUR');
    server.tokenLifetime = 1; // Session déjà à renouveler au redémarrage.
    var state = AppState();
    await state.load();
    await state.useAccount(await signIn('form'));
    expect(await state.enterFormateur(), isTrue);
    expect(state.formateurName, 'Centre form');

    server.online = false;
    state = await restart();
    await state.refreshAccount();
    expect(state.account?.id, 'form');
    expect(state.isFormateur, isTrue);

    // Un changement fait hors ligne part au retour du réseau.
    await state.setProfile(Cycle.officier, ConcoursType.professionnel);
    await pumpEventQueue(times: 200);
    server.online = true;
    server.tokenLifetime = 3600;
    state = await restart();
    await state.refreshAccount();
    expect(server.profiles['form']!['cycle'], 'OFFICIER');
    expect(state.cycle, Cycle.officier);
  });

  test('l\'espace se ferme quand le serveur retire le droit', () async {
    addProfile('form', role: 'FORMATEUR');
    var state = AppState();
    await state.load();
    await state.useAccount(await signIn('form'));
    await state.enterFormateur();
    addProfile('form');
    state = await restart();
    expect(state.isFormateur, isTrue);
    await state.refreshAccount();
    expect(state.isCandidat, isTrue);
    expect(await state.enterFormateur(), isFalse);
    expect(await state.enterAdmin(), isFalse);
  });

  test('le mot de passe change après vérification de l\'actuel', () async {
    addProfile('admin', role: 'ADMIN');
    await signIn('admin');
    final service = AccountService.instance!;
    await expectLater(
        service.changePassword(current: 'faux', next: 'nouveau-secret'),
        throwsA(isA<AccountException>().having((error) => error.message,
            'message', 'Le mot de passe actuel est incorrect.')));
    expect(server.newPassword, isNull);
    await service.changePassword(current: 'motdepasse', next: 'nouveau-secret');
    expect(server.newPassword, 'nouveau-secret');
  });

  test('une ancienne session par code n\'ouvre plus rien', () async {
    final service = AccountService.instance;
    AccountService.instance = null;
    var state = AppState(
        admin: AdminAccount(defaultHash: AdminAccount.hash('essai', 'sel')));
    await state.load();
    expect(
        await state.enterAdmin(identifier: 'admin', password: 'essai'), isTrue);
    AccountService.instance = service;
    state = AppState();
    await state.load();
    expect(state.isCandidat, isTrue);
  });

  test('session révoquée : le compte est fermé, le profil reste', () async {
    addProfile('awa');
    server.tokenLifetime = 1;
    var state = AppState();
    await state.load();
    await state.useAccount(await signIn('awa'));
    server.sessionRevoked = true;
    state = await restart();
    await state.refreshAccount();
    expect(state.account, isNull);
    expect(state.hasProfile, isTrue);
    expect(await AccountService.instance!.cached(), isNull);
  });

  test('supprimer le compte efface aussi l\'appareil', () async {
    addProfile('awa');
    final state = AppState();
    await state.load();
    await state.useAccount(await signIn('awa'));
    await state.deleteAccount();
    expect(server.profiles, isEmpty);
    expect(state.account, isNull);
    expect(state.hasProfile, isFalse);
  });

  test('les erreurs sont claires', () async {
    await expectLater(
        signIn('inconnu'),
        throwsA(isA<AccountException>()
            .having((e) => e.message, 'message', contains('incorrect'))
            .having((e) => e.offline, 'offline', isFalse)));
    server.online = false;
    await expectLater(
        signIn('awa'),
        throwsA(isA<AccountException>()
            .having((e) => e.offline, 'offline', isTrue)));
  });

  test('l\'assistant passe par le serveur, sous le compte', () async {
    addProfile('awa');
    await signIn('awa');
    Future<String> ask() => AccountService.instance!
        .askAssistant(system: 'Règles', user: 'Question', maxTokens: 100);
    Matcher refused(String message, {bool offline = false}) =>
        throwsA(isA<AccountException>()
            .having((e) => e.message, 'message', contains(message))
            .having((e) => e.offline, 'offline', offline));

    expect(await ask(), 'Bonjour');
    final headers = server.assistantRequest!.headers;
    expect(headers['apikey'], 'publique');
    // Le jeton change à chaque seconde : seul le compte compte.
    final token = headers['Authorization']!.split('.')[1];
    expect(utf8.decode(base64Url.decode(base64Url.normalize(token))),
        contains('"sub":"awa"'));
    server.assistantStatus = 429;
    await expectLater(ask(), refused('Revenez demain.'));
    server.assistantStatus = 404;
    await expectLater(ask(), refused('n\'a pas pu répondre'));
    server.online = false;
    await expectLater(ask(), refused('injoignable', offline: true));
  });

  group('écrans', () {
    Future<void> show(WidgetTester tester, Widget screen) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1400);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: MaterialApp(home: screen),
      ));
      await tester.pump();
    }

    testWidgets('la page de démarrage propose la connexion, sans code',
        (tester) async {
      await show(tester, const DiscoverScreen());
      expect(find.text('Accès Formateur / Administrateur'), findsNothing);
      await tester.tap(find.textContaining('Se connecter'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountScreen), findsOneWidget);
    });

    testWidgets('la liste des formateurs suit les validations', (tester) async {
      addProfile('awa', role: 'FORMATEUR');
      addProfile('issa');
      await show(tester, const Scaffold(body: TrainerAccessList()));
      await tester.pumpAndSettle();
      expect(find.text('Centre awa'), findsOneWidget);
      expect(find.text('Centre issa'), findsNothing);

      addProfile('issa', role: 'FORMATEUR');
      await ShellNav.instance.selectSection(2);
      await tester.pumpAndSettle();
      expect(find.text('Centre issa'), findsOneWidget);

      // Hors ligne, la liste déjà lue reste affichée après le délai d'attente.
      server.online = false;
      await ShellNav.instance.selectSection(2);
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(find.text('Centre issa'), findsOneWidget);
    });

    testWidgets('les conditions se lisent avant de créer un compte',
        (tester) async {
      await show(tester, const AccountScreen(create: true));
      await tester.tap(find.textContaining('vous acceptez les conditions'));
      await tester.pumpAndSettle();
      expect(find.text('Qui peut lire vos données'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('administrateur : connexion seule, sans création de compte',
        (tester) async {
      await show(tester, const AccountScreen(space: UserRole.admin));
      expect(find.text('Espace administrateur'), findsOneWidget);
      expect(find.textContaining('Créer un compte'), findsNothing);
      expect(find.text('Type de concours'), findsNothing);
    });

    testWidgets('le concours n\'est demandé qu\'au candidat', (tester) async {
      await show(tester, const AccountScreen(create: true));
      expect(find.text('Type de concours'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await show(
          tester, const AccountScreen(create: true, space: UserRole.formateur));
      expect(find.text('Type de concours'), findsNothing);
      expect(find.text('Cycle préparé'), findsNothing);
      expect(find.text('Nom et prénom'), findsOneWidget);
    });

    testWidgets('la création vérifie les champs avant l\'envoi',
        (tester) async {
      await show(tester, const AccountScreen(create: true));
      final button = find.widgetWithText(FilledButton, 'Créer mon compte');
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Indiquez votre nom.'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'Nom et prénom'), 'Awa');
      await tester.enterText(
          find.widgetWithText(TextField, 'Adresse e-mail'), 'awa@test.bf');
      await tester.enterText(
          find.widgetWithText(TextField, 'Mot de passe'), 'court');
      await tester.tap(button);
      await tester.pump();
      expect(find.textContaining('au moins 8 caractères.'), findsOneWidget);
      expect(server.profiles, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  test('l\'administrateur retrouve les candidats par leur nom', () async {
    addProfile('awa');
    addProfile('centre', role: 'FORMATEUR');
    final all = await AccountService.instance!.candidates();
    expect([for (final account in all) account.id], ['awa']);
    expect(server.lastSearch, isNull);
    await AccountService.instance!.candidates(search: '50%_a');
    expect(server.lastSearch, r'ilike.%50\%\_a%');
  });
}
