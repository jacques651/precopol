import 'enums.dart';

enum LibraryStatus {
  pending('PENDING', 'En attente'),
  accepted('ACCEPTED', 'Publié'),
  refused('REFUSED', 'Refusé');

  const LibraryStatus(this.code, this.label);

  final String code;
  final String label;
}

enum LibraryKind {
  pdf('PDF'),
  word('Word'),
  excel('Excel'),
  image('Image'),
  audio('Audio'),
  video('Vidéo');

  const LibraryKind(this.label);

  final String label;
}

/// Types acceptés, les mêmes que sur le serveur.
const libraryTypes = <String, ({LibraryKind kind, String mime})>{
  'pdf': (kind: LibraryKind.pdf, mime: 'application/pdf'),
  'doc': (kind: LibraryKind.word, mime: 'application/msword'),
  'docx': (
    kind: LibraryKind.word,
    mime:
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  ),
  'xls': (kind: LibraryKind.excel, mime: 'application/vnd.ms-excel'),
  'xlsx': (
    kind: LibraryKind.excel,
    mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  ),
  'jpg': (kind: LibraryKind.image, mime: 'image/jpeg'),
  'jpeg': (kind: LibraryKind.image, mime: 'image/jpeg'),
  'png': (kind: LibraryKind.image, mime: 'image/png'),
  'mp3': (kind: LibraryKind.audio, mime: 'audio/mpeg'),
  'm4a': (kind: LibraryKind.audio, mime: 'audio/mp4'),
  'ogg': (kind: LibraryKind.audio, mime: 'audio/ogg'),
  'opus': (kind: LibraryKind.audio, mime: 'audio/ogg'),
  'wav': (kind: LibraryKind.audio, mime: 'audio/wav'),
  'mp4': (kind: LibraryKind.video, mime: 'video/mp4'),
  'webm': (kind: LibraryKind.video, mime: 'video/webm'),
  'mov': (kind: LibraryKind.video, mime: 'video/quicktime'),
};

class LibrarySection {
  const LibrarySection(
      {required this.id,
      required this.name,
      this.position = 0,
      this.trainerId});

  final String id;
  final String name;
  final int position;

  /// Formateur à qui est la médiathèque, ou null pour la commune.
  final String? trainerId;

  factory LibrarySection.fromMap(Map<String, dynamic> map) => LibrarySection(
      id: map['id'] as String,
      name: map['name'] as String,
      position: (map['position'] as num?)?.toInt() ?? 0,
      trainerId: map['trainer_id'] as String?);

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'position': position,
        'trainer_id': trainerId,
      };
}

class LibraryFolder {
  const LibraryFolder(
      {required this.id, required this.sectionId, required this.name});

  final String id;
  final String sectionId;
  final String name;

  factory LibraryFolder.fromMap(Map<String, dynamic> map) => LibraryFolder(
      id: map['id'] as String,
      sectionId: map['section_id'] as String,
      name: map['name'] as String);

  Map<String, dynamic> toMap() =>
      {'id': id, 'section_id': sectionId, 'name': name};
}

class LibraryFile {
  const LibraryFile({
    required this.id,
    required this.sectionId,
    required this.title,
    required this.extension,
    required this.sizeBytes,
    required this.createdAt,
    this.folderId,
    this.ownerId,
    this.proposedBy,
    this.status = LibraryStatus.accepted,
    this.message = '',
    this.answer = '',
    this.isPremium = false,
  });

  final String id;
  final String sectionId;
  final String? folderId;
  final String title;
  final String extension;
  final int sizeBytes;
  final DateTime createdAt;
  final String? ownerId;

  /// Nom du candidat, pour l'administrateur qui examine la proposition.
  final String? proposedBy;
  final LibraryStatus status;

  /// Mot joint à la proposition.
  final String message;

  /// Réponse de l'administrateur.
  final String answer;

  /// Réservé aux abonnés Premium, dans la médiathèque commune seulement.
  final bool isPremium;

  LibraryKind get kind => libraryTypes[extension]?.kind ?? LibraryKind.pdf;
  String get mimeType =>
      libraryTypes[extension]?.mime ?? 'application/octet-stream';

  /// Nom du fichier sur le serveur.
  String get path => '$id.$extension';

  /// Nom de fichier lisible, sans caractère interdit.
  String get fileName =>
      '${title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').trim()}.$extension';

  factory LibraryFile.fromMap(Map<String, dynamic> map) => LibraryFile(
        id: map['id'] as String,
        sectionId: map['section_id'] as String,
        folderId: map['folder_id'] as String?,
        title: map['title'] as String,
        extension: map['extension'] as String,
        sizeBytes: (map['size_bytes'] as num).toInt(),
        createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
        ownerId: map['owner_id'] as String?,
        proposedBy: map['proposed_by'] as String?,
        status: LibraryStatus.values.firstWhere(
            (value) => value.code == map['status'],
            orElse: () => LibraryStatus.pending),
        message: map['message'] as String? ?? '',
        answer: map['answer'] as String? ?? '',
        isPremium: map['is_premium'] == true,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'section_id': sectionId,
        'folder_id': folderId,
        'title': title,
        'extension': extension,
        'size_bytes': sizeBytes,
        'created_at': createdAt.toUtc().toIso8601String(),
        'owner_id': ownerId,
        'proposed_by': proposedBy,
        'status': status.code,
        'message': message,
        'answer': answer,
        'is_premium': isPremium,
      };
}

/// Une médiathèque : la commune, ou celle d'un formateur. Les droits indiqués
/// ici servent à montrer les bons boutons ; le serveur les vérifie.
class LibraryContent {
  const LibraryContent({
    this.trainerId,
    this.trainerName,
    required this.viewerId,
    this.canManage = false,
    this.canPropose = false,
    this.sections = const [],
    this.folders = const [],
    this.files = const [],
  });

  /// Formateur à qui elle est, ou null pour la commune.
  final String? trainerId;
  final String? trainerName;
  final String? viewerId;

  /// Ajouter, renommer, déplacer et supprimer. L'administrateur pour la
  /// commune, le formateur pour la sienne.
  final bool canManage;

  /// Proposer un fichier : un candidat, dans la commune.
  final bool canPropose;
  final List<LibrarySection> sections;
  final List<LibraryFolder> folders;

  /// Fichiers lisibles, avec les propositions de la personne et, pour
  /// l'administrateur, celles de tous.
  final List<LibraryFile> files;

  Iterable<LibraryFile> get _published =>
      files.where((file) => file.status == LibraryStatus.accepted);

  List<LibraryFolder> foldersOf(String sectionId) =>
      folders.where((folder) => folder.sectionId == sectionId).toList();

  /// Fichiers publiés posés directement dans la rubrique, ou dans ce dossier.
  List<LibraryFile> filesIn(String sectionId, {String? folderId}) => _published
      .where((file) => file.sectionId == sectionId && file.folderId == folderId)
      .toList();

  /// Nombre de dossiers, puis de fichiers publiés, dossiers compris.
  ({int folders, int files}) countsOf(String sectionId) => (
        folders: foldersOf(sectionId).length,
        files: _published.where((file) => file.sectionId == sectionId).length,
      );

  /// Fichiers publiés gratuits et Premium.
  ({int free, int premium}) get premiumCount {
    final premium = _published.where((file) => file.isPremium).length;
    return (free: _published.length - premium, premium: premium);
  }

  int filesInFolder(String folderId) =>
      _published.where((file) => file.folderId == folderId).length;

  /// Propositions à examiner, de la plus ancienne à la plus récente.
  List<LibraryFile> get proposals => canManage
      ? (files.where((file) => file.status == LibraryStatus.pending).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt)))
      : const [];

  /// Propositions du candidat, avec leur état.
  List<LibraryFile> get myProposals => canPropose
      ? files
          .where((file) => file.ownerId != null && file.ownerId == viewerId)
          .toList()
      : const [];

  /// Fichiers publiés contenant tous les mots, sans tenir compte des accents.
  /// Cherche dans le titre, le dossier, la rubrique et le nom du formateur.
  List<LibraryFile> search(String query,
      {String? sectionId, String? folderId}) {
    final words =
        foldAccents(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return const [];
    final names = {
      for (final section in sections) section.id: section.name,
      for (final folder in folders) folder.id: folder.name,
    };
    return _published.where((file) {
      if (sectionId != null && file.sectionId != sectionId) return false;
      if (folderId != null && file.folderId != folderId) return false;
      final text = foldAccents([
        file.title,
        names[file.sectionId],
        names[file.folderId],
        trainerName,
      ].whereType<String>().join(' '));
      return words.every(text.contains);
    }).toList();
  }
}

/// Toutes les médiathèques que la personne peut lire.
class Libraries {
  const Libraries({
    required this.common,
    this.mine,
    this.trainers = const [],
    this.offline = false,
    this.premiumOpen = true,
  });

  final LibraryContent common;

  /// Celle du formateur connecté, même vide. Null pour un candidat.
  final LibraryContent? mine;

  /// Celles des formateurs qui ont accepté le candidat, si elles existent.
  final List<LibraryContent> trainers;

  /// Vrai si c'est la dernière liste connue, faute de connexion.
  final bool offline;

  /// Faux si la personne ne peut pas ouvrir les fichiers Premium.
  final bool premiumOpen;

  List<LibraryContent> get all =>
      [common, if (mine != null) mine!, ...trainers];

  /// Cherche partout, avec la médiathèque de chaque fichier trouvé.
  List<({LibraryContent library, LibraryFile file})> search(String query) => [
        for (final library in all)
          for (final file in library.search(query))
            (library: library, file: file),
      ];

  /// Range par médiathèque les lignes lisibles par la personne.
  factory Libraries.from({
    required String viewerId,
    required UserRole role,
    required Iterable<LibrarySection> sections,
    required Iterable<LibraryFolder> folders,
    required Iterable<LibraryFile> files,
    required Map<String, String> trainerNames,
    bool offline = false,
    bool premiumOpen = true,
  }) {
    int byName(String a, String b) => foldAccents(a).compareTo(foldAccents(b));
    LibraryContent of(String? trainerId) {
      final own = sections.where((s) => s.trainerId == trainerId).toList()
        ..sort((a, b) => a.position != b.position
            ? a.position.compareTo(b.position)
            : byName(a.name, b.name));
      final ids = {for (final section in own) section.id};
      return LibraryContent(
        trainerId: trainerId,
        trainerName: trainerId == null ? null : trainerNames[trainerId],
        viewerId: viewerId,
        canManage: trainerId == null
            ? role == UserRole.admin
            : trainerId == viewerId && role != UserRole.candidat,
        canPropose: trainerId == null && role == UserRole.candidat,
        sections: own,
        folders: folders.where((f) => ids.contains(f.sectionId)).toList()
          ..sort((a, b) => byName(a.name, b.name)),
        files: files.where((f) => ids.contains(f.sectionId)).toList()
          ..sort((a, b) => byName(a.title, b.title)),
      );
    }

    final others = {
      for (final section in sections)
        if (section.trainerId != null && section.trainerId != viewerId)
          section.trainerId!,
    }.toList()
      ..sort((a, b) => byName(trainerNames[a] ?? '', trainerNames[b] ?? ''));
    return Libraries(
      common: of(null),
      mine: role == UserRole.candidat ? null : of(viewerId),
      trainers: [for (final trainer in others) of(trainer)],
      offline: offline,
      premiumOpen: premiumOpen,
    );
  }
}

/// Minuscules sans accents, pour comparer des textes saisis au clavier.
String foldAccents(String text) {
  const plain = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', //
    'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae', '’': "'",
  };
  return text
      .toLowerCase()
      .split('')
      .map((letter) => plain[letter] ?? letter)
      .join();
}
