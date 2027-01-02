import 'dart:typed_data';

import '../config/public_test.dart';
import '../models/library.dart';
import 'account_service.dart';
import 'document_importer.dart';
import 'local_library.dart';

/// Médiathèques, sur le serveur commun ou sur l'appareil lui-même dans la
/// version de test publique. La commune est gérée par l'administrateur, celle
/// d'un formateur par lui seul, pour ses candidats. Toute erreur à montrer est une [AccountException].
abstract class LibraryService {
  /// Null sans serveur, hors version de test.
  static LibraryService? get instance =>
      AccountService.instance?.library ?? (kPublicTest ? LocalLibrary() : null);

  /// Un formateur gère aussi ses cours, fiches, questions, épreuves et annales.
  /// Faux sans serveur : ils ne seraient lus par aucun candidat.
  static bool get hasSpaces => AccountService.instance != null;

  /// Ce que la personne peut voir dans cet espace. Sans connexion, la dernière liste
  /// connue, avec `offline` à vrai.
  Future<Libraries> load([LibrarySpace space = LibrarySpace.files]);

  Future<void> addSection(LibraryContent library, String name);

  /// Crée les rubriques habituelles qui manquent encore.
  Future<void> addStartSections(LibraryContent library);
  Future<void> renameSection(LibrarySection section, String name);

  /// Refusé tant que la rubrique contient un dossier ou un fichier.
  Future<void> deleteSection(LibrarySection section);

  Future<void> addFolder(String sectionId, String name);

  /// Renomme le dossier, et le déplace avec ce qu'il contient si [sectionId]
  /// est donné.
  Future<void> renameFolder(LibraryFolder folder, String name,
      {String? sectionId});

  /// Refusé tant que le dossier contient un fichier.
  Future<void> deleteFolder(LibraryFolder folder);

  /// Ajoute un contenu écrit dans l'application, ou modifie celui de cet [id].
  Future<void> saveItem(LibrarySpace space,
          {String? id,
          required String sectionId,
          String? folderId,
          required String title,
          required Map<String, dynamic> body}) =>
      throw notAllowed;
  Future<void> deleteItem(LibraryItem item) => throw notAllowed;

  /// Publie le fichier, ou le propose si la personne est candidate.
  /// Un [title] vide reprend le nom du fichier. [premium] ne vaut que pour
  /// l'administrateur, dans la médiathèque commune.
  Future<void> addFile({
    required String sectionId,
    String? folderId,
    required String fileName,
    required Uint8List bytes,
    String title = '',
    String message = '',
    bool premium = false,
  });

  /// Renomme ou déplace. Ce qui est omis reste. Changer de rubrique sans donner
  /// de dossier pose le fichier à sa racine.
  Future<void> updateFile(LibraryFile file,
      {String? title, String? sectionId, String? folderId});
  Future<void> deleteFile(LibraryFile file);

  /// Réserve aux abonnés un fichier de la médiathèque commune, ou le rend à
  /// tous. Réservé à l'administrateur.
  Future<void> setPremium(LibraryFile file, {required bool premium});

  /// Contenu du fichier. Refusé pour un fichier Premium sans abonnement. Sur téléphone et ordinateur, il reste ensuite
  /// disponible hors ligne et n'est plus téléchargé.
  Future<Uint8List> readFile(LibraryFile file);

  /// Accepte une proposition, au besoin dans une autre rubrique.
  Future<void> acceptFile(LibraryFile file,
      {String? sectionId, String? folderId, bool premium = false});
  Future<void> refuseFile(LibraryFile file, {String reason = ''});

  /// Taille maximale d'un fichier, en octets. Un candidat propose 10 Mo au plus.
  int maxBytes(String extension, {required bool proposal});

  // ------------------------------------------------- Contrôles communs

  /// Les rubriques communes de départ, les mêmes que sur le serveur.
  static const startSections = [
    'Lois', 'Ordonnances', 'Décrets', 'Arrêtés', 'Circulaires', 'Photos', //
    'Modules', 'Notes de service', 'PV validés', 'Vidéos', 'Audio',
    'Formations',
  ];

  /// Matières des deux concours, pour les contenus d'un formateur.
  static const startSubjects = [
    'Droit pénal', 'Procédure pénale', 'Police judiciaire', //
    'Police administrative', 'Droit public', 'Culture générale',
  ];

  static List<String> missingSections(LibraryContent library) {
    final names = {for (final s in library.sections) foldAccents(s.name)};
    return [
      for (final name in library.space == LibrarySpace.files
          ? startSections
          : startSubjects)
        if (!names.contains(foldAccents(name))) name,
    ];
  }

  static int nextPosition(Iterable<LibrarySection> sections) =>
      sections.fold(0, (top, s) => s.position > top ? s.position : top) + 1;

  static const maxTitle = 160;
  static const maxName = 80;

  /// Titre d'un contenu écrit, ou énoncé d'une question.
  static const maxItemTitle = 500;

  static String cleanName(String name) {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) throw const AccountException('Donnez un nom.');
    if (clean.length > maxName) {
      throw const AccountException('Ce nom dépasse 80 caractères.');
    }
    return clean;
  }

  static String cleanTitle(String title, [String fileName = '']) {
    var clean = title.trim();
    if (clean.isEmpty) {
      clean = DocumentImporter.titleFromFileName(fileName).trim();
    }
    if (clean.isEmpty) throw const AccountException('Donnez un titre.');
    return clean.length > maxTitle ? clean.substring(0, maxTitle) : clean;
  }

  /// Extension acceptée, après contrôle du type et de la taille.
  String checkFile(String fileName, Uint8List bytes, {required bool proposal}) {
    final extension = DocumentImporter.extensionOf(fileName);
    if (!libraryTypes.containsKey(extension)) {
      throw const AccountException(
          'Choisissez un fichier PDF, Word, Excel, image, audio ou vidéo.');
    }
    if (bytes.isEmpty) throw const AccountException('Ce fichier est vide.');
    final limit = maxBytes(extension, proposal: proposal);
    if (bytes.length > limit) {
      throw AccountException('Ce fichier dépasse ${limit ~/ 1048576} Mo.');
    }
    return extension;
  }

  static const premiumOnly =
      AccountException('Ce fichier est réservé aux abonnés Premium.');
  static const notAllowed = AccountException(
      'Vous n\'avez pas l\'autorisation de faire cette action.');
  static const sectionExists =
      AccountException('Une rubrique porte déjà ce nom.');
  static const folderExists =
      AccountException('Un dossier de cette rubrique porte déjà ce nom.');
  static const sectionNotEmpty = AccountException(
      'Videz d\'abord cette rubrique de ses dossiers et de son contenu.');
  static const folderNotEmpty =
      AccountException('Videz d\'abord ce dossier de son contenu.');
}
