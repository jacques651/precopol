/// Question d'un abonné Premium à l'administrateur, et sa réponse.
class AdminQuestion {
  const AdminQuestion({
    required this.id,
    required this.userName,
    required this.title,
    required this.question,
    required this.askedAt,
    this.answer = '',
    this.answeredAt,
    this.seen = true,
  });

  static const maxTitle = 120;
  static const maxQuestion = 1000;
  static const maxAnswer = 3000;

  /// Questions sans réponse qu'un abonné peut avoir en même temps.
  static const maxWaiting = 5;

  final String id;
  final String userName;
  final String title;
  final String question;
  final DateTime askedAt;
  final String answer;
  final DateTime? answeredAt;

  /// Faux si la réponse n'a pas encore été lue par le candidat.
  final bool seen;

  bool get isAnswered => answeredAt != null;

  factory AdminQuestion.fromMap(Map<String, dynamic> map) => AdminQuestion(
        id: map['id'] as String,
        userName: (map['user_name'] as String?) ?? '',
        title: map['title'] as String,
        question: map['question'] as String,
        askedAt: DateTime.parse(map['asked_at'] as String).toLocal(),
        answer: (map['answer'] as String?) ?? '',
        answeredAt:
            DateTime.tryParse((map['answered_at'] as String?) ?? '')?.toLocal(),
        seen: map['seen'] != false,
      );
}
