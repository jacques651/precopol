import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/admin_account.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/repositories/settings_repository.dart';
import 'package:police_concours_bf/screens/admin_login_screen.dart';
import 'package:police_concours_bf/screens/admin_password_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late AdminAccount admin;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    AccountService.instance = null;
    final db = await AppDatabase.instance.database;
    await db.delete('app_settings');
    admin = AdminAccount(defaultHash: AdminAccount.hash('essai-2027', 'sel'));
  });

  Future<AppState> start() async {
    final state = AppState(admin: admin);
    await state.load();
    return state;
  }

  test('l\'empreinte suit PBKDF2-HMAC-SHA256', () {
    // Valeur calculée avec le module crypto de Node.
    expect(AdminAccount.hash('essai', 'sel'),
        'sel:94f45f974081ea2d0e8e47de84651eda5fbe115e61683305e316489cd20fedef');
  });

  test('sans les bons identifiants, l\'espace reste fermé', () async {
    final state = await start();
    expect(await state.enterAdmin(), isFalse);
    expect(await state.enterAdmin(identifier: 'admin', password: 'ADMIN-BF'),
        isFalse);
    expect(await state.enterAdmin(identifier: 'autre', password: 'essai-2027'),
        isFalse);
    expect(state.isAdmin, isFalse);
    expect(
        await state.enterAdmin(identifier: ' Admin ', password: 'essai-2027'),
        isTrue);
    expect(state.isAdmin, isTrue);
  });

  test('l\'espace se referme en sortant et au redémarrage', () async {
    var state = await start();
    await state.enterAdmin(identifier: 'admin', password: 'essai-2027');
    state.openEntrance();
    expect(state.isAdmin, isFalse);
    await state.enterAdmin(identifier: 'admin', password: 'essai-2027');
    state = await start();
    expect(state.isAdmin, isFalse);
  });

  test('le nouveau mot de passe remplace l\'ancien, sans être enregistré',
      () async {
    expect(await admin.changePassword('faux', 'nouveau-secret'), isFalse);
    expect(await admin.check('admin', 'essai-2027'), isTrue);
    expect(await admin.changePassword('essai-2027', 'nouveau-secret'), isTrue);
    expect(await admin.check('admin', 'essai-2027'), isFalse);
    expect(await admin.check('admin', 'nouveau-secret'), isTrue);
    expect(await SettingsRepository().get('admin_password_hash'),
        isNot(contains('nouveau-secret')));
  });

  Future<void> type(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextField, label), text);

  testWidgets('la page de connexion refuse, puis ouvre', (tester) async {
    await tester.runAsync(() async {
      final state = await start();
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
          value: state, child: const MaterialApp(home: AdminLoginScreen())));
      final button = find.widgetWithText(FilledButton, 'Se connecter');
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Saisissez votre identifiant et votre mot de passe.'),
          findsOneWidget);
      Future<void> send(String password) async {
        await type(tester, 'Identifiant', 'admin');
        await type(tester, 'Mot de passe', password);
        await tester.tap(button);
        await Future<void>.delayed(const Duration(seconds: 1));
        await tester.pump();
      }

      await send('faux');
      expect(
          find.text('Identifiant ou mot de passe incorrect.'), findsOneWidget);
      expect(state.isAdmin, isFalse);
      await send('essai-2027');
      expect(state.isAdmin, isTrue);
    });
  });

  testWidgets('la page de changement vérifie la saisie', (tester) async {
    await tester
        .pumpWidget(MaterialApp(home: AdminPasswordScreen(local: admin)));
    Future<void> save(String next, String again) async {
      await type(tester, 'Mot de passe actuel', 'essai-2027');
      await type(tester, 'Nouveau mot de passe', next);
      await type(tester, 'Répétez le nouveau mot de passe', again);
      await tester.tap(find.text('Enregistrer'));
      await tester.pump();
    }

    await save('court', 'court');
    expect(find.textContaining('au moins 8'), findsOneWidget);
    await save('nouveau-secret', 'nouveau-secre');
    expect(find.text('Les deux nouveaux mots de passe sont différents.'),
        findsOneWidget);
  });
}
