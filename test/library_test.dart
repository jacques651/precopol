import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/library_service.dart';
import 'package:police_concours_bf/data/local_library.dart';
import 'package:police_concours_bf/data/local_sharing.dart';
import 'package:police_concours_bf/config/public_test.dart';
import 'package:police_concours_bf/data/premium_access.dart';
import 'package:police_concours_bf/data/repositories/settings_repository.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/library.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher fails(String message) => throwsA(isA<AccountException>()
    .having((error) => error.message, 'message', contains(message)));

void main() {
  final settings = SettingsRepository();
  late Directory root;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    root = await Directory.systemTemp.createTemp('mediatheque_');
    await databaseFactory.setDatabasesPath(root.path);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  group('sur l\'appareil', () {
    final library = LocalLibrary();

    Future<Libraries> be(UserRole role) async {
      await settings.set(SettingsRepository.kUserRole, role.code);
      return library.load();
    }

    Future<void> add(String sectionId, String name,
            {String? folderId, int size = 3}) =>
        library.addFile(
            sectionId: sectionId,
            folderId: folderId,
            fileName: name,
            bytes: Uint8List(size));

    test('une proposition attend l\'administrateur', () async {
      var common = (await be(UserRole.candidat)).common;
      expect(common.sections, hasLength(12));
      expect((common.canManage, common.canPropose), (false, true));
      final [laws, orders, ...] = common.sections;
      await library.addFile(
          sectionId: laws.id,
          fileName: 'Code pénal.PDF',
          bytes: Uint8List.fromList([1, 2, 3]),
          message: ' Utile ');
      common = (await library.load()).common;
      final mine = common.myProposals.single;
      expect(mine.title, 'Code pénal');
      expect(mine.message, 'Utile');
      expect(common.filesIn(laws.id), isEmpty);
      await expectLater(library.deleteFile(mine), fails('autorisation'));
      await expectLater(
          library.updateFile(mine, title: 'x'), fails('autorisation'));
      await expectLater(library.acceptFile(mine), fails('autorisation'));
      await expectLater(library.addFolder(laws.id, 'x'), fails('autorisation'));
      await expectLater(library.addSection(common, 'x'), fails('autorisation'));

      // Le formateur consulte la commune sans la modifier.
      common = (await be(UserRole.formateur)).common;
      expect(common.files, isEmpty);
      expect((common.canManage, common.canPropose), (false, false));
      await expectLater(add(laws.id, 'a.pdf'), fails('autorisation'));

      common = (await be(UserRole.admin)).common;
      await library.acceptFile(common.proposals.single, sectionId: orders.id);
      common = (await be(UserRole.formateur)).common;
      final file = common.filesIn(orders.id).single;
      expect(common.countsOf(orders.id), (folders: 0, contents: 1));
      await expectLater(library.deleteFile(file), fails('autorisation'));
      expect(await library.readFile(file), [1, 2, 3]);
    });

    test('un refus garde la réponse et libère la place', () async {
      await add(
          (await be(UserRole.candidat)).common.sections.first.id, 'a.pdf');
      final proposal = (await be(UserRole.admin)).common.proposals.single;
      await library.refuseFile(proposal, reason: 'Illisible');
      await expectLater(library.refuseFile(proposal), fails('plus en attente'));
      final mine = (await be(UserRole.candidat)).common.myProposals.single;
      expect(mine.status, LibraryStatus.refused);
      expect(mine.answer, 'Illisible');
      await expectLater(library.readFile(mine), fails('plus sur l\'appareil'));
    });

    test('la médiathèque du formateur : lui seul, puis ses candidats',
        () async {
      var mine = (await be(UserRole.formateur)).mine!;
      expect(mine.sections, isEmpty);
      await library.addSection(mine, 'Lois');
      mine = (await library.load()).mine!;
      await library.addStartSections(mine);
      mine = (await library.load()).mine!;
      expect(mine.sections, hasLength(12));
      await add(mine.sections.first.id, 'Cours.pdf');
      mine = (await library.load()).mine!;
      expect(mine.canManage, isTrue);
      final file = mine.files.single;

      final admin = await be(UserRole.admin);
      expect(admin.search('cours'), isEmpty);
      expect(admin.trainers, isEmpty);
      await expectLater(library.deleteFile(file), fails('autorisation'));
      await expectLater(library.addSection(mine, 'x'), fails('autorisation'));

      final sharing = LocalSharing();
      expect((await be(UserRole.candidat)).trainers, isEmpty);
      await sharing.requestTrainerLink(LocalSharing.trainerCode);
      expect((await library.load()).trainers, isEmpty);
      await be(UserRole.formateur);
      await sharing.reviewTrainerLink((await sharing.myMembers()).single.id,
          approved: true);
      final seen = await be(UserRole.candidat);
      expect(seen.mine, isNull);
      expect(seen.trainers.single.trainerName, isNotEmpty);
      expect(seen.search('cours').single.library.trainerId, isNotNull);
      final theirs = seen.trainers.single;
      expect((theirs.canManage, theirs.canPropose), (false, false));
      await expectLater(
          add(theirs.sections.first.id, 'a.pdf'), fails('autorisation'));
    });

    test('dossiers, recherche, doublons et suppression', () async {
      var common = (await be(UserRole.admin)).common;
      final section = common.sections.first;
      await library.addFolder(section.id, 'Police nationale');
      await expectLater(library.addFolder(section.id, 'police NATIONALE'),
          fails('porte déjà ce nom'));
      common = (await library.load()).common;
      final folder = common.foldersOf(section.id).single;
      await add(section.id, 'Décret général.docx', folderId: folder.id);
      await add(section.id, 'Autre.mp3');
      common = (await library.load()).common;
      expect(common.countsOf(section.id), (folders: 1, contents: 2));
      expect(common.filesIn(section.id).single.title, 'Autre');
      expect(common.search('decret GENERAL').single.kind, LibraryKind.word);
      expect(common.search('police').single.title, 'Décret général');
      expect(common.search(' '), isEmpty);
      await expectLater(library.deleteFolder(folder), fails('Videz'));

      // Le dossier déplacé emporte son contenu.
      final other = common.sections.firstWhere((s) => s.id != section.id);
      await library.renameFolder(folder, folder.name, sectionId: other.id);
      common = (await library.load()).common;
      expect(common.filesIn(other.id, folderId: folder.id), hasLength(1));
      await library.renameFolder(common.foldersOf(other.id).single, folder.name,
          sectionId: section.id);
      common = (await library.load()).common;

      final file = common.search('decret').single;
      await library.updateFile(file, title: 'Nouveau');
      common = (await library.load()).common;
      expect(common.filesIn(section.id, folderId: folder.id).single.title,
          'Nouveau');
      await library.deleteFile(file);
      await library.deleteFolder(folder);
      await expectLater(library.deleteSection(section), fails('Videz'));
      await expectLater(
          library.renameSection(section, 'décrets'), fails('porte déjà'));
      await library.deleteSection(common.sections.last);
      await library.addSection(common, 'Sport');
      expect((await library.load()).common.sections.last.name, 'Sport');
    });

    test(
        'un fichier Premium : son titre pour tous, réglé par l\'administrateur',
        () async {
      final admin = await be(UserRole.admin);
      final section = admin.common.sections.first.id;
      await library.addFile(
          sectionId: section,
          fileName: 'reserve.pdf',
          bytes: Uint8List(3),
          premium: true);
      await add(section, 'libre.pdf');
      final common = (await library.load()).common;
      expect(common.premiumCount, (free: 1, premium: 1));
      final reserved = common.files.firstWhere((f) => f.isPremium);

      PremiumAccess.role = UserRole.candidat;
      final seen = await be(UserRole.candidat);
      expect(seen.common.files, hasLength(2));
      expect(seen.premiumOpen, kPublicTest);
      if (!kPublicTest) {
        await expectLater(library.readFile(reserved), fails('Premium'));
      }
      await expectLater(
          library.setPremium(reserved, premium: false), fails('autorisation'));
      await expectLater(
          library.addFile(
              sectionId: section,
              fileName: 'a.pdf',
              bytes: Uint8List(3),
              premium: true),
          fails('autorisation'));

      await be(UserRole.admin);
      await library.setPremium(reserved, premium: false);
      expect(await library.readFile((await library.load()).common.files.first),
          hasLength(3));
      expect((await library.load()).common.premiumCount, (free: 2, premium: 0));
    });

    test('types et tailles', () async {
      final section = (await be(UserRole.admin)).common.sections.first.id;
      await expectLater(add(section, 'a.exe'), fails('Choisissez'));
      await expectLater(
          add(section, 'a.pdf', size: 10 * 1024 * 1024 + 1), fails('10 Mo'));
      // Plus d'un morceau : le fichier revient entier.
      final big = Uint8List.fromList(
          List.generate(2 * 1024 * 1024 + 5, (i) => i % 251));
      await library.addFile(sectionId: section, fileName: 'g.pdf', bytes: big);
      final file = (await library.load()).common.files.single;
      expect(await library.readFile(file), big);
      await library.deleteFile(file);
      final left = await (await AppDatabase.instance.database)
          .query('app_settings', where: "key LIKE 'test_library_%'");
      expect(left, isEmpty);
    });
  });

  group('sur le serveur', () {
    late List<String> calls;
    late Map<String, List<Map<String, Object?>>> tables;
    late bool online;
    late int uploadStatus;
    String? postgresError;

    Future<http.Response> handle(http.Request request) async {
      if (!online) throw http.ClientException('hors ligne');
      http.Response json(Object? body, [int status = 200]) =>
          http.Response(jsonEncode(body), status,
              request: request,
              headers: {'content-type': 'application/json; charset=utf-8'});
      final path = request.url.path;
      if (request.method != 'GET' || path.contains('/object/')) {
        calls.add('${request.method} ${path.split('/v1/').last}');
      }
      if (path.contains('/storage/')) {
        if (request.method == 'GET') {
          return http.Response.bytes([1, 2, 3], 200, request: request);
        }
        return uploadStatus == 200
            ? json(request.method == 'DELETE' ? [] : {'Key': 'k', 'Id': 'i'})
            : json(
                {'statusCode': '$uploadStatus', 'message': 'x', 'error': 'x'},
                uploadStatus);
      }
      if (postgresError != null) {
        return json({'code': postgresError, 'message': 'x'}, 409);
      }
      if (request.method == 'GET') return json(tables[path.split('/').last]);
      if (path.endsWith('/rpc/library_trainers')) {
        return json([
          {'id': 'awa', 'name': 'Centre Awa'},
        ]);
      }
      if (path.endsWith('/rpc/library_orphans')) return json(['vieux.pdf']);
      if (path.contains('/rpc/')) {
        return http.Response('', 204, request: request);
      }
      return json([]);
    }

    LibraryService library() =>
        SupabaseAccountService('https://serveur.test', 'publique',
            client: MockClient(handle),
            libraryFolder: () async => root).library;

    /// Ce compte est celui ouvert sur l'appareil.
    Future<void> use(String id, [UserRole role = UserRole.formateur]) async =>
        (await SharedPreferences.getInstance()).setString(
            'compte_profil',
            jsonEncode(Account(
                    id: id,
                    email: '',
                    name: 'Awa',
                    cycle: Cycle.officier,
                    concoursType: ConcoursType.professionnel,
                    role: role)
                .toMap()));

    Map<String, Object?> row(String id, {bool ready = true, DateTime? at}) => {
          'id': id,
          'section_id': 's1',
          'folder_id': null,
          'title': 'Texte $id',
          'extension': 'pdf',
          'size_bytes': 3,
          'owner_id': 'moi',
          'status': 'ACCEPTED',
          'ready': ready,
          'message': '',
          'answer': '',
          'created_at': (at ?? DateTime.now()).toUtc().toIso8601String(),
        };

    setUp(() async {
      SharedPreferences.setMockInitialValues({'compte_session': '{}'});
      await use('moi');
      calls = [];
      online = true;
      uploadStatus = 200;
      postgresError = null;
      tables = {
        'library_sections': [
          {'id': 's2', 'name': 'Décrets', 'position': 2},
          {'id': 's1', 'name': 'Lois', 'position': 1},
        ],
        'library_folders': [],
        'library_files': [row('f1')],
      };
    });

    test('la liste et les fichiers ouverts restent lisibles hors ligne',
        () async {
      final content = await library().load();
      expect(content.common.sections.map((s) => s.name), ['Lois', 'Décrets']);
      final file = content.common.files.single;
      expect(await library().readFile(file), [1, 2, 3]);
      expect(calls, hasLength(1));

      online = false;
      final again = await library().load();
      expect(again.offline, isTrue);
      expect(await library().readFile(again.common.files.single), [1, 2, 3]);
      expect(calls, hasLength(1));

      // Un autre compte ne voit pas la liste gardée.
      await use('autre');
      await expectLater(library().load(), fails('injoignable'));
      await use('moi');

      // Un fichier retiré du serveur quitte l'appareil.
      online = true;
      tables['library_files'] = [];
      await library().load();
      expect(Directory('${root.path}/mediatheque').listSync(), isEmpty);
    });

    test('le candidat voit à part la médiathèque de son formateur', () async {
      await use('moi', UserRole.candidat);
      tables['library_sections']!.add(
          {'id': 's3', 'name': 'Cours', 'position': 1, 'trainer_id': 'awa'});
      tables['library_files']!.add({...row('f2'), 'section_id': 's3'});
      final seen = await library().load();
      expect(seen.common.files.single.id, 'f1');
      expect(seen.trainers.single.trainerName, 'Centre Awa');
      expect(seen.trainers.single.files.single.id, 'f2');
      online = false;
      expect(
          (await library().load()).trainers.single.trainerName, 'Centre Awa');
    });

    test('les cours du formateur sont à part, et lisibles hors ligne',
        () async {
      tables['library_sections']!.add({
        'id': 's4',
        'name': 'Droit pénal',
        'trainer_id': 'moi',
        'space': 'COURSES'
      });
      tables['library_items'] = [
        for (final n in [1, 2])
          {
            'id': 'i$n',
            'section_id': 's4',
            'folder_id': null,
            'title': 'Cours $n',
            // Plus long qu'un morceau, avec un emoji à chaque coupure possible.
            'body': {'text': '👮' * 300000},
            'created_at': '2027-01-02T10:00:00Z',
          },
      ];
      expect((await library().load()).mine!.sections, isEmpty);
      await library().load(LibrarySpace.courses);
      online = false;
      final saved = await library().load(LibrarySpace.courses);
      expect(saved.offline, isTrue);
      expect(saved.common.sections, isEmpty);
      expect(saved.mine!.itemsIn('s4').map((i) => i.title),
          ['Cours 1', 'Cours 2']);
      expect(saved.mine!.items.last.text('text'), '👮' * 300000);
      expect((await library().load(LibrarySpace.cards)).mine!.items, isEmpty);
      await use('autre');
      await expectLater(
          library().load(LibrarySpace.courses), fails('injoignable'));
    });

    test('une modification refusée par le serveur est annoncée', () async {
      // Le serveur ignore sans erreur ce que la personne ne peut pas changer.
      await expectLater(
          library().saveItem(LibrarySpace.cards,
              id: 'i1', sectionId: 's4', title: 'T', body: const {}),
          fails('autorisation'));
      expect(calls.single, 'PATCH library_items');
      postgresError = '23503';
      await expectLater(
          library().saveItem(LibrarySpace.cards,
              sectionId: 's4', title: 'T', body: const {}),
          fails('n\'existe plus'));
    });

    test('l\'administrateur efface les fichiers sans propriétaire', () async {
      await use('moi', UserRole.admin);
      await library().load();
      expect(calls.last, 'DELETE object/mediatheque');
    });

    test('un envoi : déclaré, envoyé, confirmé', () async {
      await library()
          .addFile(sectionId: 's1', fileName: 'a.pdf', bytes: Uint8List(3));
      expect(calls[0], 'POST rpc/add_library_file');
      expect(calls[1], startsWith('POST object/mediatheque/'));
      expect(calls[2], 'POST rpc/confirm_library_file');
      expect(calls, hasLength(3));
    });

    test('un fichier Premium est réservé avant d\'être envoyé', () async {
      await library().addFile(
          sectionId: 's1',
          fileName: 'a.pdf',
          bytes: Uint8List(3),
          premium: true);
      expect(calls[1], 'POST rpc/set_library_premium');
      expect(calls[2], startsWith('POST object/mediatheque/'));
      calls.clear();
      final pending = LibraryFile.fromMap({...row('f9'), 'status': 'PENDING'});
      await library().acceptFile(pending, premium: true);
      expect(calls,
          ['POST rpc/set_library_premium', 'POST rpc/review_library_file']);
    });

    test('une copie gardée sur l\'appareil se ferme avec l\'abonnement',
        () async {
      tables['library_files'] = [
        {...row('f1'), 'is_premium': true},
      ];
      PremiumAccess.role = UserRole.admin;
      final file = (await library().load()).common.files.single;
      expect(await library().readFile(file), [1, 2, 3]);
      PremiumAccess.role = UserRole.candidat;
      expect((await library().load()).premiumOpen, isFalse);
      await expectLater(library().readFile(file), fails('Premium'));
    }, skip: kPublicTest);

    test('un envoi refusé ou abandonné est effacé', () async {
      uploadStatus = 413;
      await expectLater(
          library()
              .addFile(sectionId: 's1', fileName: 'a.pdf', bytes: Uint8List(3)),
          fails('trop lourd'));
      expect(calls.where((call) => call.startsWith('DELETE')), isNotEmpty);

      uploadStatus = 200;
      calls.clear();
      tables['library_files'] = [
        row('vieux',
            ready: false,
            at: DateTime.now().subtract(const Duration(hours: 2))),
        row('en-cours', ready: false),
      ];
      expect((await library().load()).common.files, isEmpty);
      expect(calls, ['DELETE object/mediatheque', 'DELETE library_files']);
    });

    test('les refus du serveur sont expliqués', () async {
      const section = LibrarySection(id: 's1', name: 'Lois');
      // Aucune ligne touchée : la personne n'en a pas le droit.
      await expectLater(
          library().renameSection(section, 'x'), fails('autorisation'));
      postgresError = '23503';
      await expectLater(library().deleteSection(section), fails('Videz'));
      postgresError = '23505';
      await expectLater(
          library().addFolder('s1', 'x'), fails('porte déjà ce nom'));
    });
  });
}
