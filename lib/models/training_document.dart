enum DocumentKind {
  sujet('SUJET', 'Sujet'),
  corrige('CORRIGE', 'Corrigé'),
  support('SUPPORT', 'Support de cours');

  const DocumentKind(this.code, this.label);

  final String code;
  final String label;
}

/// Document remis par le formateur aux inscrits d'une session.
class TrainingDocument {
  const TrainingDocument({
    required this.id,
    required this.sessionId,
    required this.title,
    required this.kind,
    required this.extension,
  });

  final String id;
  final String sessionId;
  final String title;
  final DocumentKind kind;
  final String extension;

  /// Mêmes limites que sur le serveur.
  static const maxBytes = 10 * 1024 * 1024;
  static const mimeTypes = {
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
  };

  String get path => '$sessionId/$id.$extension';
  String get mimeType => mimeTypes[extension] ?? 'application/octet-stream';

  /// Nom de fichier lisible, sans caractère interdit.
  String get fileName =>
      '${title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').trim()}.$extension';

  factory TrainingDocument.fromMap(Map<String, dynamic> map) =>
      TrainingDocument(
        id: map['id'] as String,
        sessionId: map['session_id'] as String,
        title: map['title'] as String,
        kind: DocumentKind.values.firstWhere((k) => k.code == map['kind'],
            orElse: () => DocumentKind.support),
        extension: map['extension'] as String,
      );
}
