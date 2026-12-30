/// Bannière / annonce de l'espace publicitaire (gestion locale).
class Ad {
  final String id;
  final String title;
  final String? body;
  final String? link;
  final String? imagePath;
  final bool active;
  final String? createdAt;

  const Ad({
    required this.id,
    required this.title,
    this.body,
    this.link,
    this.imagePath,
    this.active = true,
    this.createdAt,
  });

  factory Ad.fromMap(Map<String, Object?> m) => Ad(
        id: m['id'] as String,
        title: (m['title'] as String?) ?? '',
        body: m['body'] as String?,
        link: m['link'] as String?,
        imagePath: m['image_path'] as String?,
        active: ((m['active'] as int?) ?? 1) == 1,
        createdAt: m['created_at'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'link': link,
        'image_path': imagePath,
        'active': active ? 1 : 0,
        'created_at': createdAt,
      };
}
