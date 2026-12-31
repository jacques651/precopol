/// Contenu publié par l'administrateur, tel qu'il circule avec le serveur.
class SharedContent {
  const SharedContent({
    required this.key,
    required this.kind,
    this.payload = const {},
    this.deleted = false,
    this.version = 0,
  });

  factory SharedContent.fromMap(Map<String, dynamic> map) => SharedContent(
        key: map['key'] as String,
        kind: map['kind'] as String,
        payload: (map['payload'] as Map?)?.cast<String, Object?>() ?? const {},
        deleted: map['deleted'] == true,
        version: (map['version'] as num).toInt(),
      );

  final String key;
  final String kind;
  final Map<String, Object?> payload;
  final bool deleted;

  /// Ordre de publication, attribué par le serveur.
  final int version;

  /// Mêmes champs sur chaque ligne : un envoi groupé l'exige.
  Map<String, Object?> toMap() =>
      {'key': key, 'kind': kind, 'payload': payload, 'deleted': deleted};
}
