import 'package:flutter/material.dart';

import '../models/content.dart';
import '../models/library.dart';
import '../models/mock_exam.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'compose_exam_screen.dart';

extension LibrarySpaceIcon on LibrarySpace {
  IconData get icon => switch (this) {
        LibrarySpace.files => Icons.local_library_outlined,
        LibrarySpace.courses => Icons.menu_book_outlined,
        LibrarySpace.cards => Icons.collections_bookmark_outlined,
        LibrarySpace.questions => Icons.quiz_outlined,
        LibrarySpace.exams => Icons.timer_outlined,
        LibrarySpace.papers => Icons.description_outlined,
      };
}

/// Durée d'une épreuve, deux heures si elle n'est pas donnée.
int examMinutes(LibraryItem item) =>
    switch (int.tryParse(item.text('minutes'))) {
      final int minutes when minutes > 0 => minutes,
      _ => 120,
    };

/// Questions complètes, dans le désordre, 20 au plus.
List<Question> quizOf(List<LibraryItem> items) {
  final ready = items.where((item) => item.correct != null).toList()..shuffle();
  return [
    for (final (index, item) in ready.take(20).indexed)
      Question(
        id: index,
        categoryId: 0,
        text: item.title,
        explanation: item.text('explanation'),
        difficulty: 1,
        options: [
          for (final (i, option) in item.options.indexed)
            AnswerOption(
                id: i,
                questionId: index,
                text: option,
                isCorrect: i == item.correct),
        ],
      ),
  ];
}

/// Lecture d'un contenu écrit par un formateur.
class LibraryItemScreen extends StatelessWidget {
  const LibraryItemScreen({
    super.key,
    required this.space,
    required this.item,
    this.place = '',
    this.timed = false,
  });

  final LibrarySpace space;
  final LibraryItem item;

  /// Formateur, rubrique et dossier.
  final String place;

  /// Une épreuve se compose d'abord : le corrigé vient à la fin du temps.
  final bool timed;

  @override
  Widget build(BuildContext context) {
    final subject = item.text('subject');
    if (timed && space == LibrarySpace.exams) {
      return ComposeExamScreen(
          exam: MockExam(
        cycle: 'TOUS',
        subject: subject.isEmpty ? null : subject,
        title: item.title,
        durationMins: examMinutes(item),
        statement: item.text('statement'),
        correction: item.text('correction'),
      ));
    }
    final options = item.options;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
          title:
              Text(space.word.replaceRange(0, 1, space.word[0].toUpperCase()))),
      body: PageBody.narrow(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(
              header: true,
              child: Text(item.title,
                  style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary)),
            ),
            const SizedBox(height: 6),
            Text(
                [
                  if (place.isNotEmpty) place,
                  if (item.text('year').isNotEmpty) item.text('year'),
                  if (subject.isNotEmpty) subject,
                  if (space == LibrarySpace.exams) '${examMinutes(item)} min',
                ].join(' · '),
                style: TextStyle(fontSize: 13, color: AppTheme.muted)),
            for (final (index, option) in options.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                        index == item.correct
                            ? Icons.check_circle
                            : Icons.circle_outlined,
                        semanticLabel:
                            index == item.correct ? 'Bonne réponse' : null,
                        size: 20,
                        color: index == item.correct
                            ? AppTheme.success
                            : AppTheme.muted),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(option,
                            style: TextStyle(color: AppTheme.ink))),
                  ],
                ),
              ),
            ..._part('', 'text'),
            ..._part('Énoncé', 'statement'),
            ..._part('Corrigé', 'correction'),
            ..._part('Explication', 'explanation'),
            ..._part('Référence', 'source'),
          ],
        ),
      ),
    );
  }

  List<Widget> _part(String title, String key) {
    final text = item.text(key);
    return [
      if (text.isNotEmpty) ...[
        const SizedBox(height: 18),
        if (title.isNotEmpty) ...[
          Text(title,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent)),
          const SizedBox(height: 6),
        ],
        SelectableText(text,
            style: TextStyle(fontSize: 15, height: 1.5, color: AppTheme.ink)),
      ],
    ];
  }
}
