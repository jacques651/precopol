import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/library_service.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/library.dart';
import 'package:police_concours_bf/navigation/shell_nav.dart';
import 'package:police_concours_bf/screens/library_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';

class _State extends AppState {
  _State(this.who);

  final UserRole who;

  @override
  bool get isAdmin => who == UserRole.admin;
  @override
  bool get isFormateur => who == UserRole.formateur;
}

/// Une médiathèque commune et celle du formateur « t1 », en mémoire.
class _Memory extends LibraryService {
  _Memory(this.who, {this.startsEmpty = false}) {
    sections = [
      const LibrarySection(id: 'lois', name: 'Lois', position: 1),
      const LibrarySection(id: 'decrets', name: 'Décrets', position: 2),
      if (!startsEmpty)
        const LibrarySection(id: 'fiches', name: 'Fiches', trainerId: 't1'),
    ];
  }

  final UserRole who;
  final bool startsEmpty;
  late List<LibrarySection> sections;
  final folders = [
    const LibraryFolder(id: 'pn', sectionId: 'lois', name: 'Police nationale'),
  ];
  late List<LibraryFile> files = [
    _file('1', 'lois', 'Code pénal', folder: 'pn'),
    _file('2', 'fiches', 'Garde à vue'),
    _file('3', 'decrets', 'Statut',
        status: LibraryStatus.pending, owner: 'c1', by: 'KABORE Awa'),
  ];
  String? refusal;

  static LibraryFile _file(String id, String section, String title,
          {String? folder,
          LibraryStatus status = LibraryStatus.accepted,
          String? owner,
          String? by}) =>
      LibraryFile(
          id: id,
          sectionId: section,
          folderId: folder,
          title: title,
          extension: 'pdf',
          sizeBytes: 2048,
          createdAt: DateTime(2027),
          ownerId: owner,
          proposedBy: by,
          status: status);

  @override
  Future<Libraries> load() async => Libraries.from(
      viewerId: switch (who) {
        UserRole.candidat => 'c1',
        UserRole.formateur => 't1',
        UserRole.admin => 'a1',
      },
      role: who,
      // L'administrateur ne reçoit jamais la médiathèque d'un formateur.
      sections:
          sections.where((s) => who != UserRole.admin || s.trainerId == null),
      folders: folders,
      files: files,
      trainerNames: const {'t1': 'Centre Essai'});

  @override
  Future<void> addSection(LibraryContent library, String name) async {
    final clean = LibraryService.cleanName(name);
    sections = [
      ...sections,
      LibrarySection(id: clean, name: clean, trainerId: library.trainerId),
    ];
  }

  @override
  Future<void> addStartSections(LibraryContent library) async {
    for (final name in LibraryService.missingSections(library)) {
      await addSection(library, name);
    }
  }

  @override
  Future<void> deleteSection(LibrarySection section) async =>
      throw LibraryService.sectionNotEmpty;

  @override
  Future<void> acceptFile(LibraryFile file,
      {String? sectionId, String? folderId, bool premium = false}) async {
    files = [
      for (final f in files)
        f.id == file.id
            ? LibraryFile.fromMap({
                ...f.toMap(),
                'status': LibraryStatus.accepted.code,
                'section_id': sectionId,
                'folder_id': folderId,
              })
            : f,
    ];
  }

  @override
  Future<void> refuseFile(LibraryFile file, {String reason = ''}) async {
    refusal = reason;
    files = files.where((f) => f.id != file.id).toList();
  }

  @override
  int maxBytes(String extension, {required bool proposal}) => 1048576;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const AccountException('Non prévu dans cet essai.');
}

Future<void> _open(WidgetTester tester, _Memory service,
    [Size size = const Size(1366, 650)]) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<AppState>(
    create: (_) => _State(service.who),
    child: MaterialApp(home: LibraryScreen(key: UniqueKey(), service: service)),
  ));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => ShellNav.instance.facts.value = const {});

  testWidgets('le candidat lit les deux médiathèques sans rien modifier',
      (tester) async {
    for (final size in const [Size(1366, 650), Size(360, 640)]) {
      await _open(tester, _Memory(UserRole.candidat), size);
      expect(find.text('Lois'), findsOneWidget);
      expect(find.text('Fiches'), findsNothing);
      expect(ShellNav.instance.facts.value['mediatheque']!.text,
          '1 texte pour tous et 1 de votre formateur.');
      await _tap(tester, find.text('Lois'));
      await _tap(tester, find.text('Police nationale · 1'));
      expect(find.text('Code pénal'), findsOneWidget);
      expect(find.byTooltip('Télécharger « Code pénal »'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.text('Importer'), findsNothing);

      await _tap(tester, find.byTooltip('Revenir'));
      await _tap(tester, find.byTooltip('Revenir'));
      expect(find.text('Décrets'), findsOneWidget);

      await _tap(tester,
          find.text(size.width < 600 ? 'Formateur' : 'De mon formateur'));
      expect(find.text('Centre Essai'), findsOneWidget);
      expect(find.text('Lois'), findsNothing);
      expect(find.text('Proposer un fichier'), findsNothing);
      await _tap(tester, find.text('Fiches'));
      expect(find.text('Garde à vue'), findsOneWidget);

      await _tap(tester,
          find.text(size.width < 600 ? 'Propositions' : 'Mes propositions'));
      expect(find.text('Statut'), findsOneWidget);
      expect(find.text('En attente'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'penal');
      await tester.pumpAndSettle();
      expect(find.text('Code pénal'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('proposer demande d\'abord un fichier', (tester) async {
    await _open(tester, _Memory(UserRole.candidat), const Size(360, 640));
    await _tap(tester, find.text('Proposer un fichier'));
    expect(find.textContaining('de vrais noms'), findsOneWidget);
    await _tap(tester, find.text('Envoyer'));
    expect(find.text('Choisissez d\'abord un fichier.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le formateur part d\'une médiathèque vide, à lui seul',
      (tester) async {
    await _open(tester, _Memory(UserRole.formateur, startsEmpty: true));
    expect(find.text('Lois'), findsNothing);
    await _tap(tester, find.text('Créer les rubriques habituelles'));
    expect(find.text('Lois'), findsOneWidget);
    expect(find.text('Propositions'), findsNothing);
    expect(find.text('Importer'), findsOneWidget);

    await _tap(tester, find.text('Nouvelle rubrique'));
    await _tap(tester, find.text('Créer'));
    expect(find.text('Donnez un nom.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Oral');
    await _tap(tester, find.text('Créer'));
    expect(find.text('Oral'), findsOneWidget);
  });

  testWidgets('l\'administrateur gère la commune et ses propositions',
      (tester) async {
    for (final size in const [Size(1366, 650), Size(360, 640)]) {
      final service = _Memory(UserRole.admin);
      await _open(tester, service, size);
      expect(find.text('Fiches'), findsNothing);
      expect(ShellNav.instance.facts.value['mediatheque']!.pending, 1);

      await _tap(tester, find.byTooltip('Supprimer « Lois »'));
      await _tap(tester, find.text('Supprimer'));
      expect(find.textContaining('Videz d\'abord'), findsOneWidget);
      await _tap(tester, find.text('Annuler'));

      await _tap(tester, find.text('Propositions · 1'));
      expect(find.textContaining('Proposé par KABORE Awa'), findsOneWidget);
      await _tap(tester, find.text('Accepter'));
      await _tap(tester, find.text('Publier'));
      expect(find.text('Aucune proposition à examiner.'), findsOneWidget);
      expect(ShellNav.instance.facts.value['mediatheque']!.pending, 0);
      await _tap(tester, find.text('Rubriques'));
      await _tap(tester, find.text('Décrets'));
      expect(find.text('Statut'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('un refus garde la raison', (tester) async {
    final service = _Memory(UserRole.admin);
    await _open(tester, service);
    await _tap(tester, find.text('Propositions · 1'));
    await _tap(tester, find.text('Refuser'));
    await tester.enterText(find.byType(TextField).last, 'Noms réels');
    await _tap(tester, find.text('Refuser').last);
    expect(service.refusal, 'Noms réels');
  });
}
