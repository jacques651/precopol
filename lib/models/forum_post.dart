import 'enums.dart';

/// Message du forum : sujet, réponse ou message d'une session.
class ForumPost {
  const ForumPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.body,
    required this.createdAt,
    this.title,
    this.sessionId,
    this.sessionName,
    this.reports = 0,
  });

  final String id;
  final String authorId;
  final String authorName;
  final UserRole authorRole;
  final String body;
  final DateTime createdAt;

  /// Seulement pour un sujet du forum général.
  final String? title;
  final String? sessionId;

  /// Remplis seulement dans la liste des signalements.
  final String? sessionName;
  final int reports;

  factory ForumPost.fromMap(Map<String, dynamic> map) => ForumPost(
        id: map['id'] as String,
        authorId: map['author_id'] as String,
        authorName: map['author_name'] as String,
        authorRole: UserRoleX.fromCode(map['author_role'] as String?),
        body: map['body'] as String,
        createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
        title: map['title'] as String?,
        sessionId: map['session_id'] as String?,
        sessionName: map['session_name'] as String?,
        reports: (map['reports'] as num?)?.toInt() ?? 0,
      );

  /// « 31/12 à 09:05 »
  String get when {
    String two(int value) => value.toString().padLeft(2, '0');
    final d = createdAt;
    final year = d.year == DateTime.now().year ? '' : '/${d.year}';
    return '${two(d.day)}/${two(d.month)}$year à ${two(d.hour)}:${two(d.minute)}';
  }
}
