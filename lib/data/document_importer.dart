import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Gestion des documents importés dans la banque : on ne fait PAS d'extraction
/// de texte, on stocke simplement une copie du fichier (PDF, etc.) que l'on
/// pourra ensuite « Voir » ou « Télécharger ».
class DocumentImporter {
  static const List<String> allowedExtensions = [
    'pdf',
    'doc',
    'docx',
    'jpg',
    'jpeg',
    'png'
  ];

  /// Copie de fichier en flux (pas de chargement mémoire) : limite haute
  /// seulement pour éviter de saturer le stockage du téléphone.
  static const int maxSizeMb = 150;
  static const int maxBytes = maxSizeMb * 1024 * 1024;

  static String extensionOf(String fileName) =>
      fileName.toLowerCase().split('.').last;

  static String humanSize(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo'
      : '${(bytes / 1024).toStringAsFixed(0)} Ko';

  static String titleFromFileName(String fileName) {
    final base = fileName.split('/').last.split('\\').last;
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }

  /// Limite pour l'EXTRACTION de texte (charge le PDF en mémoire).
  static const int maxExtractMb = 25;
  static const int maxExtractBytes = maxExtractMb * 1024 * 1024;

  /// Extrait le texte d'un PDF, page par page (retourne '' si échec/scanné).
  static Future<String> extractPdfText(String path) async {
    final bytes = await File(path).readAsBytes();
    final doc = PdfDocument(inputBytes: bytes);
    try {
      final extractor = PdfTextExtractor(doc);
      final sb = StringBuffer();
      final count = doc.pages.count;
      for (var i = 0; i < count; i++) {
        sb.writeln(extractor.extractText(startPageIndex: i, endPageIndex: i));
      }
      return sb.toString().trim();
    } finally {
      doc.dispose();
    }
  }

  /// Copie le fichier importé dans le stockage privé de l'app.
  /// Retourne le chemin de la copie conservée.
  static Future<String> saveCopy(String sourcePath, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final docsDir = Directory('${dir.path}/knowledge_docs');
    if (!await docsDir.exists()) await docsDir.create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final dest = '${docsDir.path}/${stamp}_$fileName';
    await File(sourcePath).copy(dest);
    return dest;
  }
}
