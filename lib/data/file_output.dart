import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/library.dart';
import 'account_service.dart';
import 'library_service.dart';

/// Ouvre et télécharge les fichiers de la médiathèque. Chaque fonction renvoie
/// la phrase à montrer ensuite, ou null s'il n'y a rien à dire.
class FileOutput {
  /// Un navigateur sait montrer ces types lui-même.
  static const _shownByBrowser = {
    LibraryKind.pdf,
    LibraryKind.image,
    LibraryKind.audio,
    LibraryKind.video,
  };

  static Future<String?> open(LibraryFile file) async {
    final bytes = await _read(file);
    if (kIsWeb) {
      if (!_shownByBrowser.contains(file.kind)) return _download(file, bytes);
      await launchUrl(Uri.parse(_data(file, bytes).path),
          webOnlyWindowName: '_blank');
      return null;
    }
    final folder = await getTemporaryDirectory();
    final copy = File('${folder.path}/${file.path}');
    await copy.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(copy.path, type: file.mimeType);
    return result.type == ResultType.done
        ? null
        : 'Aucune application ne peut ouvrir ce fichier.';
  }

  static Future<String?> download(LibraryFile file) async =>
      _download(file, await _read(file));

  static Future<Uint8List> _read(LibraryFile file) {
    final library = LibraryService.instance;
    if (library == null) {
      throw const AccountException('La médiathèque n\'est pas disponible.');
    }
    return library.readFile(file);
  }

  static XFile _data(LibraryFile file, Uint8List bytes) =>
      XFile.fromData(bytes, name: file.fileName, mimeType: file.mimeType);

  static Future<String?> _download(LibraryFile file, Uint8List bytes) async {
    if (kIsWeb) {
      await _data(file, bytes).saveTo(file.fileName);
      return '« ${file.title} » est dans vos téléchargements.';
    }
    final mobile = Platform.isAndroid || Platform.isIOS;
    // Sur téléphone, le fichier est écrit par le sélecteur lui-même.
    final path = await FilePicker.platform
        .saveFile(fileName: file.fileName, bytes: mobile ? bytes : null);
    if (path == null) return null;
    if (!mobile) await File(path).writeAsBytes(bytes, flush: true);
    return '« ${file.title} » est enregistré.';
  }
}
