import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../models/enums.dart';
import '../models/library.dart';
import 'account_service.dart';
import 'library_service.dart';
import 'local_sharing.dart';
import 'premium_access.dart';
import 'repositories/settings_repository.dart';
import 'repositories/user_repository.dart';

/// Médiathèques gardées sur l'appareil, pour la version de test. Une même
/// personne y est tour à tour candidat, formateur et administrateur, avec les
/// mêmes droits que sur le serveur. Rien n'est partagé entre appareils.
class LocalLibrary extends LibraryService {
  static const _key = 'test_library';

  /// Android refuse de relire une valeur de plus de 2 Mo : chaque fichier est
  /// rangé par morceaux.
  static const _chunk = 1024 * 1024;
  static const maxFileBytes = 10 * 1024 * 1024;
  static const maxTotalBytes = 50 * 1024 * 1024;

  final _settings = SettingsRepository();

  Future<UserRole> _role() async =>
      UserRoleX.fromCode(await _settings.get(SettingsRepository.kUserRole));

  Future<_Rows> _all() async {
    final role = await _role();
    final raw = await _settings.get(_key);
    final saved = raw == null
        ? {
            'sections': [
              for (final (index, name) in LibraryService.startSections.indexed)
                {
                  'id': 'rubrique-${index + 1}',
                  'name': name,
                  'position': index + 1
                },
            ],
            'folders': const <Map<String, dynamic>>[],
            'files': const <Map<String, dynamic>>[],
          }
        : jsonDecode(raw) as Map<String, dynamic>;
    List<Map<String, dynamic>> rows(String key) =>
        (saved[key] as List).cast<Map<String, dynamic>>();
    return _Rows(
      role,
      rows('sections').map(LibrarySection.fromMap).toList(),
      rows('folders').map(LibraryFolder.fromMap).toList(),
      rows('files').map(LibraryFile.fromMap).toList(),
    );
  }

  Future<void> _save(_Rows all,
          {List<LibrarySection>? sections,
          List<LibraryFolder>? folders,
          List<LibraryFile>? files}) =>
      _settings.set(
          _key,
          jsonEncode({
            'sections': [for (final s in sections ?? all.sections) s.toMap()],
            'folders': [for (final f in folders ?? all.folders) f.toMap()],
            'files': [for (final f in files ?? all.files) f.toMap()],
          }));

  @override
  Future<Libraries> load([LibrarySpace space = LibrarySpace.files]) async {
    final all = await _all();
    final trainer = LocalSharing.authorIdFor(UserRole.formateur);
    final reads = {
      null,
      all.viewerId,
      if (all.role == UserRole.candidat &&
          await LocalSharing().followsTrainer())
        trainer,
    };
    final proposer = all.role == UserRole.admin
        ? (await UserRepository().currentUser())?.name
        : null;
    return Libraries.from(
      space: space,
      viewerId: all.viewerId,
      role: all.role,
      premiumOpen: await PremiumAccess.isOpen(),
      sections: all.sections.where((s) => reads.contains(s.trainerId)),
      folders: all.folders,
      files: [
        for (final file in all.files)
          if (all.role == UserRole.admin ||
              file.ownerId == all.viewerId ||
              file.status == LibraryStatus.accepted)
            file.status == LibraryStatus.pending
                ? LibraryFile.fromMap(
                    {...file.toMap(), 'proposed_by': proposer})
                : file,
      ],
      trainerNames: {
        trainer: (await LocalSharing().myTrainerCard())?.name ?? '',
      },
    );
  }

  // ------------------------------------------------- Rubriques et dossiers

  static bool _same(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  static void _checkSectionName(_Rows all, String? trainerId, String name,
      {String? except}) {
    if (all.sections.any((section) =>
        section.trainerId == trainerId &&
        section.id != except &&
        _same(section.name, name))) {
      throw LibraryService.sectionExists;
    }
  }

  Future<void> _insertSections(
      LibraryContent library, List<String> names) async {
    final all = await _all();
    if (!all.manages(library.trainerId)) throw LibraryService.notAllowed;
    for (final name in names) {
      _checkSectionName(all, library.trainerId, name);
    }
    final first = LibraryService.nextPosition(
        all.sections.where((s) => s.trainerId == library.trainerId));
    await _save(all, sections: [
      ...all.sections,
      for (final (index, name) in names.indexed)
        LibrarySection(
            id: const Uuid().v4(),
            name: name,
            position: first + index,
            trainerId: library.trainerId),
    ]);
  }

  @override
  Future<void> addSection(LibraryContent library, String name) async =>
      _insertSections(library, [LibraryService.cleanName(name)]);

  @override
  Future<void> addStartSections(LibraryContent library) =>
      _insertSections(library, LibraryService.missingSections(library));

  @override
  Future<void> renameSection(LibrarySection section, String name) async {
    final all = await _all();
    final current = all.ownSection(section.id);
    final clean = LibraryService.cleanName(name);
    _checkSectionName(all, current.trainerId, clean, except: current.id);
    await _save(all, sections: [
      for (final s in all.sections)
        s.id == current.id
            ? LibrarySection.fromMap({...s.toMap(), 'name': clean})
            : s,
    ]);
  }

  @override
  Future<void> deleteSection(LibrarySection section) async {
    final all = await _all();
    all.ownSection(section.id);
    if (all.folders.any((folder) => folder.sectionId == section.id) ||
        all.files.any((file) => file.sectionId == section.id)) {
      throw LibraryService.sectionNotEmpty;
    }
    await _save(all,
        sections: all.sections.where((s) => s.id != section.id).toList());
  }

  static void _checkFolderName(_Rows all, String sectionId, String name,
      {String? except}) {
    if (all.folders.any((folder) =>
        folder.sectionId == sectionId &&
        folder.id != except &&
        _same(folder.name, name))) {
      throw LibraryService.folderExists;
    }
  }

  @override
  Future<void> addFolder(String sectionId, String name) async {
    final all = await _all();
    all.ownSection(sectionId);
    final clean = LibraryService.cleanName(name);
    _checkFolderName(all, sectionId, clean);
    await _save(all, folders: [
      ...all.folders,
      LibraryFolder(id: const Uuid().v4(), sectionId: sectionId, name: clean),
    ]);
  }

  LibraryFolder _ownFolder(_Rows all, String id) {
    final folder = all.folders.where((folder) => folder.id == id).firstOrNull;
    if (folder == null) throw LibraryService.notAllowed;
    all.ownSection(folder.sectionId);
    return folder;
  }

  @override
  Future<void> renameFolder(LibraryFolder folder, String name,
      {String? sectionId}) async {
    final all = await _all();
    final current = _ownFolder(all, folder.id);
    final clean = LibraryService.cleanName(name);
    final target = all.ownSection(sectionId ?? current.sectionId).id;
    _checkFolderName(all, target, clean, except: current.id);
    final place = {'section_id': target};
    await _save(all, folders: [
      for (final f in all.folders)
        f.id == current.id
            ? LibraryFolder.fromMap({...f.toMap(), 'name': clean, ...place})
            : f,
    ], files: [
      for (final f in all.files)
        f.folderId == current.id
            ? LibraryFile.fromMap({...f.toMap(), ...place})
            : f,
    ]);
  }

  @override
  Future<void> deleteFolder(LibraryFolder folder) async {
    final all = await _all();
    _ownFolder(all, folder.id);
    if (all.files.any((file) => file.folderId == folder.id)) {
      throw LibraryService.folderNotEmpty;
    }
    await _save(all,
        folders: all.folders.where((f) => f.id != folder.id).toList());
  }

  // ------------------------------------------------------------ Fichiers

  static void _checkPlace(_Rows all, String sectionId, String? folderId) {
    final found = all.sections.any((section) => section.id == sectionId) &&
        (folderId == null ||
            all.folders.any((folder) =>
                folder.id == folderId && folder.sectionId == sectionId));
    if (!found) {
      throw const AccountException(
          'Cette rubrique ou ce dossier n\'existe plus.');
    }
  }

  static String _chunkKey(String id, int index) => 'test_library_${id}_$index';
  static int _chunks(int bytes) => (bytes / _chunk).ceil();

  Future<void> _removeBytes(LibraryFile file) async {
    for (var i = 0; i < _chunks(file.sizeBytes); i++) {
      await _settings.remove(_chunkKey(file.id, i));
    }
  }

  @override
  int maxBytes(String extension, {required bool proposal}) => maxFileBytes;

  @override
  Future<void> addFile({
    required String sectionId,
    String? folderId,
    required String fileName,
    required Uint8List bytes,
    String title = '',
    String message = '',
    bool premium = false,
  }) async {
    final all = await _all();
    _checkPlace(all, sectionId, folderId);
    final trainerId =
        all.sections.firstWhere((s) => s.id == sectionId).trainerId;
    final proposal = !all.manages(trainerId);
    if (proposal && (all.role != UserRole.candidat || trainerId != null)) {
      throw LibraryService.notAllowed;
    }
    if (premium && (proposal || trainerId != null)) {
      throw LibraryService.notAllowed;
    }
    final extension = checkFile(fileName, bytes, proposal: proposal);
    if (message.trim().length > 300) {
      throw const AccountException('Ce mot dépasse 300 caractères.');
    }
    if (proposal &&
        all.files
                .where((file) =>
                    file.ownerId == all.viewerId &&
                    file.status == LibraryStatus.pending)
                .length >=
            5) {
      throw const AccountException('Vous avez déjà 5 propositions en attente.');
    }
    final used = all.files
        .where((file) => file.status != LibraryStatus.refused)
        .fold(0, (sum, file) => sum + file.sizeBytes);
    if (used + bytes.length > maxTotalBytes) {
      throw const AccountException('Dans la version de test, les fichiers '
          'gardés sur cet appareil ne dépassent pas 50 Mo.');
    }
    final file = LibraryFile(
      id: const Uuid().v4(),
      sectionId: sectionId,
      folderId: folderId,
      title: LibraryService.cleanTitle(title, fileName),
      extension: extension,
      sizeBytes: bytes.length,
      createdAt: DateTime.now(),
      ownerId: all.viewerId,
      status: proposal ? LibraryStatus.pending : LibraryStatus.accepted,
      message: proposal ? message.trim() : '',
      isPremium: premium,
    );
    try {
      for (var i = 0; i < _chunks(bytes.length); i++) {
        await _settings.set(
            _chunkKey(file.id, i),
            base64Encode(Uint8List.sublistView(
                bytes, i * _chunk, min((i + 1) * _chunk, bytes.length))));
      }
    } catch (_) {
      await _removeBytes(file);
      throw const AccountException(
          'Cet appareil n\'a plus assez de place pour ce fichier.');
    }
    await _save(all, files: [...all.files, file]);
  }

  @override
  Future<Uint8List> readFile(LibraryFile file) async {
    if (file.isPremium && !await PremiumAccess.isOpen()) {
      throw LibraryService.premiumOnly;
    }
    final bytes = BytesBuilder(copy: false);
    for (var i = 0; i < _chunks(file.sizeBytes); i++) {
      final part = await _settings.get(_chunkKey(file.id, i));
      if (part == null) {
        throw const AccountException('Ce fichier n\'est plus sur l\'appareil.');
      }
      bytes.add(base64Decode(part));
    }
    return bytes.takeBytes();
  }

  Future<void> _replace(
          _Rows all, LibraryFile file, Map<String, dynamic> change) =>
      _save(all, files: [
        for (final f in all.files)
          f.id == file.id ? LibraryFile.fromMap({...f.toMap(), ...change}) : f,
      ]);

  LibraryFile _ownFile(_Rows all, String id) {
    final file = all.files.where((file) => file.id == id).firstOrNull;
    if (file == null) throw LibraryService.notAllowed;
    all.ownSection(file.sectionId);
    return file;
  }

  @override
  Future<void> updateFile(LibraryFile file,
      {String? title, String? sectionId, String? folderId}) async {
    final all = await _all();
    final current = _ownFile(all, file.id);
    final section = sectionId ?? current.sectionId;
    final folder = folderId ?? (sectionId == null ? current.folderId : null);
    all.ownSection(section);
    _checkPlace(all, section, folder);
    await _replace(all, current, {
      'title': LibraryService.cleanTitle(title ?? current.title),
      'section_id': section,
      'folder_id': folder,
    });
  }

  @override
  Future<void> deleteFile(LibraryFile file) async {
    final all = await _all();
    final current = _ownFile(all, file.id);
    await _removeBytes(current);
    await _save(all,
        files: all.files.where((f) => f.id != current.id).toList());
  }

  @override
  Future<void> setPremium(LibraryFile file, {required bool premium}) async {
    final all = await _all();
    final current = _ownFile(all, file.id);
    if (all.ownSection(current.sectionId).trainerId != null) {
      throw LibraryService.notAllowed;
    }
    await _replace(all, current, {'is_premium': premium});
  }

  Future<(_Rows, LibraryFile)> _pending(LibraryFile file) async {
    final all = await _all();
    if (!all.manages(null)) throw LibraryService.notAllowed;
    final current = all.files
        .where((f) => f.id == file.id && f.status == LibraryStatus.pending)
        .firstOrNull;
    if (current == null) {
      throw const AccountException('Cette proposition n\'est plus en attente.');
    }
    return (all, current);
  }

  @override
  Future<void> acceptFile(LibraryFile file,
      {String? sectionId, String? folderId, bool premium = false}) async {
    final (all, current) = await _pending(file);
    final moved = sectionId != null || folderId != null;
    final section = sectionId ?? current.sectionId;
    final folder = moved ? folderId : current.folderId;
    all.ownSection(section);
    _checkPlace(all, section, folder);
    await _replace(all, current, {
      'status': LibraryStatus.accepted.code,
      'section_id': section,
      'folder_id': folder,
      'is_premium': premium,
    });
  }

  @override
  Future<void> refuseFile(LibraryFile file, {String reason = ''}) async {
    final (all, current) = await _pending(file);
    if (reason.trim().length > 300) {
      throw const AccountException('Cette réponse dépasse 300 caractères.');
    }
    await _replace(all, current,
        {'status': LibraryStatus.refused.code, 'answer': reason.trim()});
    await _removeBytes(current);
  }
}

/// Tout ce que garde l'appareil, et le rôle du moment.
class _Rows {
  const _Rows(this.role, this.sections, this.folders, this.files);

  final UserRole role;
  final List<LibrarySection> sections;
  final List<LibraryFolder> folders;
  final List<LibraryFile> files;

  String get viewerId => LocalSharing.authorIdFor(role);

  /// La commune (null) est à l'administrateur, les autres à leur formateur.
  bool manages(String? trainerId) => trainerId == null
      ? role == UserRole.admin
      : role != UserRole.candidat && trainerId == viewerId;

  LibrarySection ownSection(String id) {
    final section = sections.where((section) => section.id == id).firstOrNull;
    if (section == null || !manages(section.trainerId)) {
      throw LibraryService.notAllowed;
    }
    return section;
  }
}
