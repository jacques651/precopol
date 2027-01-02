import 'package:flutter/material.dart';

import '../data/repositories/quiz_repository.dart';
import '../data/repositories/study_repository.dart';
import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../models/library.dart';
import '../theme/app_theme.dart';
import '../widgets/trainer_contents_card.dart';
import '../widgets/page_body.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import '../widgets/tile_grid.dart';
import 'quiz_screen.dart';

/// Quiz : un quiz rapide, les erreurs à revoir et les questions à composer.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key});

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

/// Nombre d'erreurs à revoir.
class _PracticeScreenState extends State<PracticeScreen>
    with ReloadOnNav<PracticeScreen, int> {
  @override
  Future<int> fetch(AppState state) async {
    final log = await StudyRepository().load(state.user!.id);
    // Seules comptent les questions encore publiées pour ce concours.
    final questions = await QuizRepository().questionsForCycle(
      state.cycle ?? Cycle.officier,
      ids: log.mistakes,
      concoursType: state.concoursType?.code ?? 'TOUS',
    );
    return questions.length;
  }

  void _open(String id, String label, Widget screen) => ShellNav.instance.open(
        NavItem(
          id: id,
          icon: Icons.quiz_outlined,
          label: label,
          subtitle: '',
          builder: (_) => screen,
        ),
        section: 2,
      );

  @override
  Widget build(BuildContext context) {
    final mistakes = data ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Quiz')),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          children: [
            Text('Choisissez selon le temps dont vous disposez.',
                style: TextStyle(color: AppTheme.muted)),
            const SizedBox(height: 20),
            if (failed) ...[
              LoadError(onRetry: reload),
              const SizedBox(height: 16),
            ],
            const TrainerContentsCard(LibrarySpace.questions,
                margin: EdgeInsets.only(bottom: 16)),
            TileGrid(
              children: [
                PastelTile(
                  icon: Icons.bolt_outlined,
                  title: 'Quiz rapide',
                  subtitle: 'Jusqu\'à 10 questions, tous thèmes mélangés',
                  onTap: () => _open(
                      'quiz-rapide', 'Quiz rapide', const QuizScreen.mixed()),
                ),
                PastelTile(
                  icon: Icons.replay_outlined,
                  title: 'Revoir mes erreurs',
                  subtitle: mistakes == 0
                      ? 'Aucune erreur à revoir'
                      : '$mistakes question${mistakes > 1 ? 's' : ''} '
                          'à reprendre',
                  onTap: mistakes == 0
                      ? null
                      : () => _open('erreurs', 'Revoir mes erreurs',
                          const QuizScreen.mistakes()),
                ),
                for (final item in candidateSections[2].items)
                  PastelTile(
                    icon: item.icon,
                    title: item.label,
                    subtitle: item.subtitle,
                    onTap: () => ShellNav.instance.open(item, section: 2),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
