import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:supabase/supabase.dart';
import 'package:uuid/uuid.dart';

import '../models/account.dart';
import '../models/enums.dart';
import '../models/library.dart';
import '../utils/app_logger.dart';
import 'account_service.dart';
import 'library_service.dart';
import 'premium_access.dart';
import 'repositories/settings_repository.dart';

/// Exécute une requête et traduit ses erreurs. [messages] remplace le message
/// de certains codes d'erreur du serveur.
typedef ServerRunner = Future<T> Function<T>(Future<T> Function() action,
    {Duration timeout, Map<String, String> messages});

/// Médiathèques du serveur commun.
class ServerLibrary extends LibraryService {
  ServerLibrary(this._client, this._run, this._account,
      {Future<Directory> Function()? folder})
      : _folder = folder ?? getApplicationSupportDirectory;

  static const _bucket = 'mediatheque';
  static const _listKey = 'mediatheque_liste';
  static const _pageSize = 500;

  /// Android refuse de relire une valeur de plus de 2 Mo.
  static const _chunk = 500000;

  /// 25 Mo sur une connexion mobile lente.
  static const _fileTimeout = Duration(minutes: 10);

  final SupabaseClient _client;
  final ServerRunner _run;
  final Future<Account?> Function() _account;
  final Future<Directory> Function() _folder;
  final _settings = SettingsRepository();

  Future<Account> _me() async =>
      await _account() ??
      (throw const AccountException(
          'Connectez-vous pour ouvrir la médiathèque.'));

  // ------------------------------------------------------------- Lecture

  @override
  Future<Libraries> load([LibrarySpace space = LibrarySpace.files]) async {
    final me = await _me();
    try {
      final rows = {
        'sections': await _all('library_sections'),
        'folders': await _all('library_folders'),
        'files': await _all('library_files'),
        // Les textes des contenus ne sont lus que sur leur page.
        if (space != LibrarySpace.files)
          'items': await _all('library_items', space),
      };
      rows['trainers'] = rows['sections']!.any((s) => s['trainer_id'] != null)
          ? (await _run(() => _client.rpc<List<dynamic>>('library_trainers')))
              .cast<Map<String, dynamic>>()
          : [];
      await _clearUnfinished(me, rows['files']!);
      if (me.role == UserRole.admin) {
        await _nameProposers(rows['files']!);
        await _clearOrphans();
      }
      await _keep(me, rows, space);
      return _libraries(me, rows, space,
          premiumOpen: await PremiumAccess.isOpen());
    } on AccountException catch (error) {
      if (!error.offline) rethrow;
      final saved = await _saved(me, space);
      if (saved == null) rethrow;
      return _libraries(me, saved, space,
          offline: true, premiumOpen: await PremiumAccess.isOpen());
    }
  }

  /// Le serveur limite chaque réponse : la table est lue par morceaux.
  Future<List<Map<String, dynamic>>> _all(String table,
      [LibrarySpace? space]) async {
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final page = await _run(() {
        final all = _client.from(table).select();
        return (space == null ? all : all.eq('space', space.code))
            .retry(enabled: false)
            .order('id', ascending: true)
            .range(rows.length, rows.length + _pageSize - 1);
      });
      rows.addAll(page);
      if (page.length < _pageSize) return rows;
    }
  }

  static Libraries _libraries(Account me,
          Map<String, List<Map<String, dynamic>>> rows, LibrarySpace space,
          {bool offline = false, required bool premiumOpen}) =>
      Libraries.from(
        viewerId: me.id,
        role: me.role,
        space: space,
        items: (rows['items'] ?? const []).map(LibraryItem.fromMap),
        offline: offline,
        premiumOpen: premiumOpen,
        sections: rows['sections']!.map(LibrarySection.fromMap),
        folders: rows['folders']!.map(LibraryFolder.fromMap),
        files: [
          for (final row in rows['files']!)
            if (row['ready'] == true) LibraryFile.fromMap(row),
        ],
        trainerNames: {
          for (final row in rows['trainers']!)
            row['id'] as String: row['name'] as String,
        },
      );

  /// Fichiers des comptes de formateurs effacés : ils occupent encore de la
  /// place, et seul l'administrateur peut les retirer.
  Future<void> _clearOrphans() async {
    try {
      final paths =
          (await _run(() => _client.rpc<List<dynamic>>('library_orphans')))
              .cast<String>();
      if (paths.isNotEmpty) {
        await _run(() => _client.storage.from(_bucket).remove(paths));
      }
    } on AccountException catch (error, stackTrace) {
      logRecoverableError('mediatheque', error, stackTrace);
    }
  }

  /// Un envoi coupé laisse une ligne, et parfois un fichier, que personne ne
  /// voit mais qui occupe de la place.
  Future<void> _clearUnfinished(
      Account me, List<Map<String, dynamic>> files) async {
    final limit = DateTime.now().subtract(const Duration(hours: 1));
    for (final row in files) {
      if (row['ready'] == true ||
          (row['owner_id'] != me.id && me.role != UserRole.admin)) {
        continue;
      }
      final file = LibraryFile.fromMap(row);
      if (file.createdAt.isBefore(limit)) await _discard(file);
    }
  }

  /// Le nom d'un candidat n'est lisible que par l'administrateur.
  Future<void> _nameProposers(List<Map<String, dynamic>> files) async {
    final owners = {
      for (final row in files)
        if (row['status'] == LibraryStatus.pending.code &&
            row['owner_id'] != null)
          row['owner_id'] as String,
    }.take(200).toList();
    if (owners.isEmpty) return;
    final profiles = await _run(() =>
        _client.from('profiles').select('id, name').inFilter('id', owners));
    final names = {for (final row in profiles) row['id']: row['name']};
    for (final row in files) {
      if (row['status'] == LibraryStatus.pending.code) {
        row['proposed_by'] = names[row['owner_id']];
      }
    }
  }

  // ------------------------------------------- Copie gardée sur l'appareil

  Future<void> _keep(Account me, Map<String, List<Map<String, dynamic>>> rows,
      LibrarySpace space) async {
    final items = rows['items'];
    await _settings.set(
        _listKey, jsonEncode({'account': me.id, ...rows}..remove('items')));
    if (items != null) await _keepItems(me, space, items);
    if (kIsWeb) return;
    // Les fichiers retirés de la médiathèque quittent aussi l'appareil.
    final known = {for (final row in rows['files']!) row['id']};
    try {
      final folder = await _cacheFolder();
      await for (final entry in folder.list()) {
        final id = entry.uri.pathSegments.last.split('.').first;
        if (!known.contains(id)) await entry.delete();
      }
    } catch (error, stackTrace) {
      logRecoverableError('mediatheque', error, stackTrace);
    }
  }

  /// Dernière liste de ce compte. Celle d'un autre compte n'est pas montrée.
  Future<Map<String, List<Map<String, dynamic>>>?> _saved(
      Account me, LibrarySpace space) async {
    final raw = await _settings.get(_listKey);
    if (raw == null) return null;
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    if (saved['account'] != me.id) return null;
    return {
      for (final key in ['sections', 'folders', 'files', 'trainers'])
        key: (saved[key] as List).cast<Map<String, dynamic>>(),
      if (space != LibrarySpace.files) 'items': await _savedItems(me, space),
    };
  }

  static String _itemsKey(LibrarySpace space, int part) =>
      'contenus_${space.code}_$part';

  /// Rangés par morceaux. Un morceau vide marque la fin.
  Future<void> _keepItems(
      Account me, LibrarySpace space, List<Map<String, dynamic>> items) async {
    final text = jsonEncode({'account': me.id, 'items': items});
    var part = 0;
    for (var start = 0; start < text.length;) {
      var end = min(start + _chunk, text.length);
      // Un emoji occupe deux places : il n'est pas coupé.
      if (end < text.length && text.codeUnitAt(end - 1) & 0xFC00 == 0xD800) {
        end--;
      }
      await _settings.set(_itemsKey(space, part++), text.substring(start, end));
      start = end;
    }
    await _settings.set(_itemsKey(space, part), '');
  }

  Future<List<Map<String, dynamic>>> _savedItems(
      Account me, LibrarySpace space) async {
    final text = StringBuffer();
    for (var i = 0;; i++) {
      final part = await _settings.get(_itemsKey(space, i));
      if (part == null || part.isEmpty) break;
      text.write(part);
    }
    try {
      final saved = jsonDecode('$text') as Map<String, dynamic>;
      if (saved['account'] != me.id) return const [];
      return (saved['items'] as List).cast<Map<String, dynamic>>();
    } on FormatException {
      // Jamais ouverte en ligne, ou copie coupée en route.
      return const [];
    }
  }

  Future<Directory> _cacheFolder() async =>
      Directory('${(await _folder()).path}/mediatheque')
          .create(recursive: true);

  @override
  Future<Uint8List> readFile(LibraryFile file) async {
    // Vaut aussi pour une copie gardée depuis un abonnement terminé.
    if (file.isPremium && !await PremiumAccess.isOpen()) {
      throw LibraryService.premiumOnly;
    }
    File? copy;
    if (!kIsWeb) {
      try {
        copy = File('${(await _cacheFolder()).path}/${file.path}');
        // Une copie coupée en route n'a pas la bonne taille.
        if (await copy.exists() && await copy.length() == file.sizeBytes) {
          return await copy.readAsBytes();
        }
      } catch (error, stackTrace) {
        logRecoverableError('mediatheque', error, stackTrace);
      }
    }
    final bytes = await _run(
        () => _client.storage.from(_bucket).download(file.path),
        timeout: _fileTimeout);
    try {
      await copy?.writeAsBytes(bytes, flush: true);
    } catch (error, stackTrace) {
      // Téléphone plein : le fichier s'ouvre quand même.
      logRecoverableError('mediatheque', error, stackTrace);
    }
    return bytes;
  }

  // ------------------------------------------------- Rubriques et dossiers

  static final _sectionErrors = {
    '23505': LibraryService.sectionExists.message,
    '23503': LibraryService.sectionNotEmpty.message,
  };
  static final _folderErrors = {
    '23505': LibraryService.folderExists.message,
    '23503': LibraryService.folderNotEmpty.message,
  };

  /// Le serveur ignore sans erreur une ligne que la personne ne peut pas
  /// changer : une réponse vide est donc un refus.
  Future<void> _change(Future<List<Map<String, dynamic>>> Function() action,
      [Map<String, String> messages = const {}]) async {
    if ((await _run(action, messages: messages)).isEmpty) {
      throw LibraryService.notAllowed;
    }
  }

  Future<void> _insertSections(LibraryContent library, List<String> names) {
    final first = LibraryService.nextPosition(library.sections);
    return _run(
        () => _client.from('library_sections').insert([
              for (final (index, name) in names.indexed)
                {
                  'name': name,
                  'position': first + index,
                  'trainer_id': library.trainerId,
                  if (library.space != LibrarySpace.files)
                    'space': library.space.code,
                },
            ]),
        messages: _sectionErrors);
  }

  @override
  Future<void> addSection(LibraryContent library, String name) async =>
      _insertSections(library, [LibraryService.cleanName(name)]);

  @override
  Future<void> addStartSections(LibraryContent library) async {
    final names = LibraryService.missingSections(library);
    if (names.isNotEmpty) await _insertSections(library, names);
  }

  @override
  Future<void> renameSection(LibrarySection section, String name) =>
      _rename('library_sections', section.id, name, _sectionErrors);

  @override
  Future<void> deleteSection(LibrarySection section) =>
      _deleteRow('library_sections', section.id, _sectionErrors);

  @override
  Future<void> addFolder(String sectionId, String name) async {
    final clean = LibraryService.cleanName(name);
    await _run(
        () => _client
            .from('library_folders')
            .insert({'section_id': sectionId, 'name': clean}),
        messages: {
          ..._folderErrors,
          '23503': 'Cette rubrique n\'existe plus.',
        });
  }

  @override
  Future<void> renameFolder(LibraryFolder folder, String name,
          {String? sectionId}) =>
      _rename('library_folders', folder.id, name, {
        ..._folderErrors,
        '23503': 'Cette rubrique n\'existe plus.',
      }, {
        if (sectionId != null && sectionId != folder.sectionId)
          'section_id': sectionId,
      });

  @override
  Future<void> deleteFolder(LibraryFolder folder) =>
      _deleteRow('library_folders', folder.id, _folderErrors);

  Future<void> _rename(
      String table, String id, String name, Map<String, String> messages,
      [Map<String, String> place = const {}]) async {
    final clean = LibraryService.cleanName(name);
    await _change(
        () async => await _client
            .from(table)
            .update({'name': clean, ...place})
            .eq('id', id)
            .select('id'),
        messages);
  }

  Future<void> _deleteRow(String table, String id,
          [Map<String, String> messages = const {}]) =>
      _change(
          () async =>
              await _client.from(table).delete().eq('id', id).select('id'),
          messages);

  // ------------------------------------------------------------ Contenus

  @override
  Future<void> saveItem(LibrarySpace space,
      {String? id,
      required String sectionId,
      String? folderId,
      required String title,
      required Map<String, dynamic> body}) async {
    final row = {
      'section_id': sectionId,
      'folder_id': folderId,
      'title': title.trim(),
      'body': body,
    };
    final table = _client.from('library_items');
    await _change(
        () async => id == null
            ? await table.insert({...row, 'space': space.code}).select('id')
            : await table.update(row).eq('id', id).select('id'),
        _placeErrors);
  }

  @override
  Future<void> deleteItem(LibraryItem item) =>
      _deleteRow('library_items', item.id);

  // ------------------------------------------------------------ Fichiers

  static const _placeErrors = {
    '23503': 'Cette rubrique ou ce dossier n\'existe plus.',
  };

  @override
  int maxBytes(String extension, {required bool proposal}) {
    const mb = 1024 * 1024;
    if (proposal) return 10 * mb;
    return switch (libraryTypes[extension]?.kind) {
      LibraryKind.video => 25 * mb,
      LibraryKind.audio => 15 * mb,
      _ => 10 * mb,
    };
  }

  /// Déclaré, envoyé, puis confirmé : le serveur contrôle chaque étape.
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
    final me = await _me();
    final extension =
        checkFile(fileName, bytes, proposal: me.role == UserRole.candidat);
    final file = LibraryFile(
        id: const Uuid().v4(),
        sectionId: sectionId,
        folderId: folderId,
        title: LibraryService.cleanTitle(title, fileName),
        extension: extension,
        sizeBytes: bytes.length,
        createdAt: DateTime.now());
    await _run<void>(
        () => _client.rpc<void>('add_library_file', params: {
              'file_id': file.id,
              'target_section': sectionId,
              'target_folder': folderId,
              'file_title': file.title,
              'file_extension': extension,
              'bytes': bytes.length,
              'file_message': message.trim(),
            }),
        messages: {..._placeErrors, '23514': 'Ce mot dépasse 300 caractères.'});
    try {
      // Avant l'envoi : il n'est jamais lisible de tous, même un instant.
      if (premium) await setPremium(file, premium: true);
      await _run(
          () => _client.storage.from(_bucket).uploadBinary(file.path, bytes,
              fileOptions: FileOptions(contentType: file.mimeType)),
          timeout: _fileTimeout);
      await _run<void>(() => _client
          .rpc<void>('confirm_library_file', params: {'file_id': file.id}));
    } catch (_) {
      await _discard(file);
      rethrow;
    }
  }

  /// Efface un envoi inachevé. Hors ligne, il le sera à une prochaine visite.
  Future<void> _discard(LibraryFile file) async {
    try {
      await _run(() => _client.storage.from(_bucket).remove([file.path]));
      await _run(() => _client
          .from('library_files')
          .delete()
          .eq('id', file.id)
          .eq('ready', false));
    } on AccountException catch (error, stackTrace) {
      logRecoverableError('mediatheque', error, stackTrace);
    }
  }

  @override
  Future<void> updateFile(LibraryFile file,
          {String? title, String? sectionId, String? folderId}) =>
      _change(
          () async => await _client
              .from('library_files')
              .update({
                'title': LibraryService.cleanTitle(title ?? file.title),
                'section_id': sectionId ?? file.sectionId,
                'folder_id':
                    folderId ?? (sectionId == null ? file.folderId : null),
              })
              .eq('id', file.id)
              .select('id'),
          _placeErrors);

  /// Le fichier d'abord : sans sa ligne, plus personne ne pourrait l'effacer.
  @override
  Future<void> deleteFile(LibraryFile file) async {
    await _run(() => _client.storage.from(_bucket).remove([file.path]));
    await _deleteRow('library_files', file.id);
  }

  @override
  Future<void> setPremium(LibraryFile file, {required bool premium}) =>
      _run<void>(() => _client.rpc<void>('set_library_premium',
          params: {'file_id': file.id, 'reserved': premium}));

  @override
  Future<void> acceptFile(LibraryFile file,
      {String? sectionId, String? folderId, bool premium = false}) async {
    if (premium != file.isPremium) await setPremium(file, premium: premium);
    await _review(file, true,
        sectionId: sectionId ?? (folderId == null ? null : file.sectionId),
        folderId: folderId);
  }

  @override
  Future<void> refuseFile(LibraryFile file, {String reason = ''}) async {
    await _review(file, false, reason: reason);
    // La réponse reste lisible par le candidat ; le fichier libère sa place.
    await _run(() => _client.storage.from(_bucket).remove([file.path]));
  }

  Future<void> _review(LibraryFile file, bool approved,
          {String? sectionId, String? folderId, String reason = ''}) =>
      _run<void>(
          () => _client.rpc<void>('review_library_file', params: {
                'file_id': file.id,
                'approved': approved,
                'new_section': sectionId,
                'new_folder': folderId,
                'decision_note': reason.trim(),
              }),
          messages: {
            ..._placeErrors,
            '23514': 'Cette réponse dépasse 300 caractères.'
          });
}
