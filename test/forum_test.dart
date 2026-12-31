import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/forum_post.dart';
import 'package:police_concours_bf/screens/forum_reports_screen.dart';
import 'package:police_concours_bf/screens/forum_screen.dart';
import 'package:police_concours_bf/screens/group_chat_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur. Les règles d'accès elles-mêmes sont testées dans `backend/`.
class _Server extends Fake implements AccountService {
  Account? account = Account.fromMap(const {
    'id': 'awa',
    'name': 'Awa',
    'cycle': 'OFFICIER',
    'concours_type': 'PRO',
    'role': 'CANDIDAT',
  });
  var online = true;
  final posts = <Map<String, dynamic>>[];
  final reported = <String>{};

  void add(String id,
          {String author = 'issa', String? title, String? session}) =>
      posts.add({
        'id': id,
        'author_id': author,
        'author_name': 'Nom $author',
        'author_role': 'CANDIDAT',
        'title': title,
        'session_id': session,
        'body': 'Texte $id',
        'created_at': '2026-12-31T09:00:00Z',
      });

  List<ForumPost> _where(bool Function(Map<String, dynamic>) test) {
    if (!online) throw const AccountException('Hors ligne', offline: true);
    return posts.where(test).map(ForumPost.fromMap).toList();
  }

  @override
  Future<Account?> cached() async => account;

  @override
  Future<List<ForumPost>> forumTopics({DateTime? before}) async =>
      _where((p) => p['title'] != null);

  @override
  Future<List<ForumPost>> forumReplies(String topicId) async =>
      _where((p) => p['parent_id'] == topicId);

  @override
  Future<List<ForumPost>> sessionMessages(String sessionId) async =>
      _where((p) => p['session_id'] == sessionId);

  @override
  Future<List<ForumPost>> reportedForumPosts() async =>
      _where((p) => reported.contains(p['id']));

  @override
  Future<void> createForumPost(
      {required String body,
      String? title,
      String? sessionId,
      String? parentId}) async {
    if (!online) throw const AccountException('Hors ligne', offline: true);
    add('nouveau', author: 'awa', title: title, session: sessionId);
    posts.last.addAll({'body': body, 'parent_id': parentId});
  }

  @override
  Future<void> deleteForumPost(String id) async =>
      posts.removeWhere((p) => p['id'] == id);

  @override
  Future<void> reportForumPost(String id) async => reported.add(id);

  @override
  Future<void> keepForumPost(String id) async => reported.remove(id);
}

void main() {
  late _Server server;
  late Directory root;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('preco_forum_');
    await databaseFactory.setDatabasesPath(root.path);
    AccountService.instance = server = _Server();
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final state = AppState();
    await tester.runAsync(state.load);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(home: screen),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('sans compte, le forum propose d\'en ouvrir un', (tester) async {
    server.account = null;
    await show(tester, const ForumScreen());
    expect(find.text('Créer un compte ou se connecter'), findsOneWidget);
    expect(find.text('Nouveau sujet'), findsNothing);
  });

  testWidgets('publier un sujet, puis y répondre', (tester) async {
    await show(tester, const ForumScreen());
    await tester.tap(find.text('Nouveau sujet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publier'));
    await tester.pump();
    expect(find.text('Écrivez un titre et un message.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Titre'), 'Question');
    await tester.enterText(find.widgetWithText(TextField, 'Message'), 'Texte');
    // Une coupure ne fait pas perdre le texte.
    server.online = false;
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    expect(find.text('Hors ligne'), findsOneWidget);
    server.online = true;
    await tester.tap(find.text('Publier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Question'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ma réponse');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.text('Réponses (1)'), findsOneWidget);
    expect(find.text('Ma réponse'), findsOneWidget);
  });

  testWidgets('un membre signale, le formateur supprime', (tester) async {
    server.add('m1', session: 's');
    Widget chat({required bool leads}) => GroupChatScreen(
        sessionId: 's', sessionName: 'Session', leads: leads, canWrite: true);
    await show(tester, chat(leads: false));
    await tester.tap(find.byTooltip('Options du message'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer'), findsNothing);
    await tester.tap(find.text('Signaler'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Signaler'));
    await tester.pumpAndSettle();
    expect(server.reported, {'m1'});

    await tester.pumpWidget(const SizedBox());
    await show(tester, chat(leads: true));
    await tester.tap(find.byTooltip('Options du message'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(server.posts, isEmpty);
    await tester.pumpWidget(const SizedBox()); // Arrête la relecture.
  });

  testWidgets('session terminée : on lit sans écrire', (tester) async {
    server.add('m1', session: 's');
    await show(
        tester,
        const GroupChatScreen(
            sessionId: 's',
            sessionName: 'Session',
            leads: false,
            canWrite: false));
    expect(find.text('Texte m1'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('un message signalé peut être gardé', (tester) async {
    server
      ..add('m1', title: 'Sujet')
      ..reported.add('m1');
    await show(tester, const ForumReportsScreen());
    await tester.tap(find.text('Garder le message'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun message signalé'), findsOneWidget);
    expect(server.posts, hasLength(1));
  });
}
