import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/library_service.dart';
import '../data/premium_access.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/mock_exam_repository.dart';
import '../data/repositories/past_paper_repository.dart';
import '../data/repositories/premium_repository.dart';
import '../data/repositories/quiz_repository.dart';
import '../data/sharing_service.dart';
import '../models/enums.dart';
import '../models/library.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../screens/concours_blanc_screen.dart';
import '../screens/flashcards_screen.dart';
import '../screens/knowledge_entry_detail_screen.dart';
import '../screens/library_screen.dart';
import '../screens/my_questions_screen.dart';
import '../screens/past_paper_detail_screen.dart';
import '../screens/past_papers_screen.dart';
import '../screens/premium_contents_screen.dart';
import '../screens/premium_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import 'exam_date.dart';
import 'menu_cards.dart';
import 'study_widgets.dart';
import 'training_card.dart';

/// Un contenu Premium, avec la page qui l'ouvre.
typedef PremiumItem = ({
  String kind,
  String title,
  IconData icon,
  WidgetBuilder builder
});

/// Ce que contient l'espace Premium d'un candidat, et s'il peut l'ouvrir.
class PremiumContent {
  const PremiumContent({
    required this.open,
    required this.status,
    required this.plans,
    required this.counts,
    required this.files,
    required this.items,
    required this.answers,
  });

  final bool open;
  final PremiumStatus status;
  final List<PremiumPlan> plans;
  final Map<PremiumKind, PremiumCount> counts;

  /// Fichiers Premium de la médiathèque commune.
  final int files;

  /// Quelques titres, pris dans chaque type de contenu.
  final List<PremiumItem> items;

  /// Réponses de l'administrateur pas encore lues.
  final int answers;

  int of(PremiumKind kind) => counts[kind]?.premium ?? 0;
  int get total =>
      files + counts.values.fold(0, (sum, count) => sum + count.premium);

  static Future<PremiumContent> load(AppState state) async {
    final repo = PremiumRepository();
    final cycle = state.cycle ?? Cycle.officier;
    final type = state.concoursType;
    final user = state.user;
    final status =
        user == null ? const PremiumStatus() : await repo.statusFor(user.id);
    final counts =
        await PremiumContents().counts(cycle: cycle, concoursType: type);

    final courses = [
      for (final entry in await KnowledgeRepository().search())
        if (entry.isPremium)
          (
            kind: 'Cours',
            title: entry.title,
            icon: Icons.menu_book_outlined,
            builder: (_) => KnowledgeEntryDetailScreen(entry: entry),
          ) as PremiumItem,
    ];
    final cards = [
      for (final card in await QuizRepository().flashcardsForCycle(cycle))
        if (card.isPremium)
          (
            kind: 'Fiche',
            title: card.title,
            icon: Icons.style_outlined,
            builder: (_) => FlashcardsScreen(only: card.id),
          ) as PremiumItem,
    ];
    final papers = [
      for (final paper in await PastPaperRepository()
          .forCycle(cycle, concoursType: type?.code ?? 'TOUS'))
        if (paper.isPremium)
          (
            kind: 'Corrigé',
            title: paper.title,
            icon: Icons.description_outlined,
            builder: (_) => PastPaperDetailScreen(paper: paper),
          ) as PremiumItem,
    ];
    final exams = [
      for (final exam in await MockExamRepository()
          .forCycle(cycle, concoursType: type?.code ?? 'TOUS'))
        if (exam.isPremium)
          (
            kind: 'Examen blanc',
            title: exam.title,
            icon: Icons.timer_outlined,
            builder: (_) => const ConcoursBlancScreen(),
          ) as PremiumItem,
    ];

    var files = <LibraryFile>[];
    var answers = 0;
    try {
      files = [
        for (final file
            in (await LibraryService.instance?.load())?.common.files ??
                const <LibraryFile>[])
          if (file.isPremium && file.status == LibraryStatus.accepted) file,
      ];
      if (user != null) {
        answers = [
          for (final question
              in await SharingService.instance?.myAdminQuestions() ?? const [])
            if (question.isAnswered && !question.seen) question,
        ].length;
      }
    } on AccountException {
      // Hors ligne : le reste de l'espace s'affiche quand même.
    } catch (error, stackTrace) {
      logRecoverableError('premium_space', error, stackTrace);
    }
    final documents = [
      for (final file in files)
        (
          kind: 'Document',
          title: file.title,
          icon: Icons.local_library_outlined,
          builder: (_) => const LibraryScreen(),
        ) as PremiumItem,
    ];
    return PremiumContent(
      open: await PremiumAccess.isOpen(),
      status: status,
      plans: await repo.plans(),
      counts: counts,
      files: files.length,
      items: _mixed([courses, papers, documents, cards, exams]),
      answers: answers,
    );
  }

  /// Le premier de chaque type, puis le deuxième.
  static List<PremiumItem> _mixed(List<List<PremiumItem>> lists) => [
        for (var i = 0; i < 4; i++)
          for (final list in lists)
            if (i < list.length) list[i],
      ].take(4).toList();
}

/// Espace Premium du candidat, sous l'interrupteur de l'accueil.
class PremiumSpace extends StatefulWidget {
  const PremiumSpace({super.key, this.load = PremiumContent.load});

  /// Remplacé dans les essais.
  final Future<PremiumContent> Function(AppState state) load;

  @override
  State<PremiumSpace> createState() => _PremiumSpaceState();
}

class _PremiumSpaceState extends State<PremiumSpace> {
  PremiumContent? _content;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(_read);
    _refresh();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_read);
    super.dispose();
  }

  /// La copie de l'appareil d'abord, puis les nouveautés du serveur.
  Future<void> _refresh() async {
    await _read();
    try {
      await PremiumRepository().refresh();
    } on AccountException {
      return;
    } catch (error, stackTrace) {
      logRecoverableError('premium_space', error, stackTrace);
      return;
    }
    await _read();
  }

  Future<void> _read() async {
    if (!mounted) return;
    final request = ++_request;
    try {
      final content = await widget.load(context.read<AppState>());
      if (!mounted || request != _request) return;
      setState(() {
        _content = content;
        _failed = false;
      });
    } catch (error, stackTrace) {
      logRecoverableError('premium_space', error, stackTrace);
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  Future<void> _push(WidgetBuilder builder) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: builder));
    if (mounted) await _read();
  }

  void _offers() => _push((_) => const PremiumScreen());

  @override
  Widget build(BuildContext context) {
    final content = _content;
    if (content == null) {
      return _failed
          ? LoadError(onRetry: _read)
          : const Center(child: CircularProgressIndicator());
    }
    final contents = _items(content);
    final side = content.open ? _questions(content) : _offer(content);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MenuCards(role: UserRole.candidat, groups: [_cards(content)]),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth >= 760
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 8, child: contents),
                      const SizedBox(width: 16),
                      Expanded(flex: 5, child: side),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [side, const SizedBox(height: 14), contents],
                ),
        ),
      ],
    );
  }

  MenuGroup _cards(PremiumContent content) {
    String many(int n, String word) =>
        n == 0 ? 'Bientôt' : '$n $word${n > 1 ? 's' : ''}';
    MenuCard card(String id, IconData icon, String label, String subtitle,
            String note, WidgetBuilder builder) =>
        MenuCard.tool(
          NavItem(
              id: 'premium-$id',
              icon: icon,
              label: label,
              subtitle: subtitle,
              builder: builder),
          note: note,
          locked: !content.open,
        );
    return MenuGroup(null, [
      card(
          'cours',
          Icons.menu_book_outlined,
          'Cours et fiches',
          'Les cours et les fiches réservés aux abonnés',
          many(
              content.of(PremiumKind.courses) +
                  content.of(PremiumKind.flashcards),
              'texte'),
          (_) => const PremiumContentsScreen()),
      card(
          'sujets',
          Icons.description_outlined,
          'Sujets corrigés',
          'Les anciens sujets avec leur corrigé',
          many(content.of(PremiumKind.pastPapers), 'corrigé'),
          (_) => const PastPapersScreen()),
      card(
          'examens',
          Icons.timer_outlined,
          'Examens blancs',
          'Les épreuves chronométrées des abonnés',
          many(content.of(PremiumKind.mockExams), 'épreuve'),
          (_) => const ConcoursBlancScreen()),
      if (LibraryService.instance != null)
        card(
            'documents',
            Icons.local_library_outlined,
            'Documents',
            'Les fichiers Premium de la médiathèque',
            many(content.files, 'fichier'),
            (_) => const LibraryScreen()),
      if (SharingService.instance != null)
        card(
            'questions',
            Icons.question_answer_outlined,
            'Vos questions',
            'Posez vos questions à l\'administrateur',
            content.answers > 0
                ? many(content.answers, 'réponse')
                : 'Réponse privée',
            (_) => const MyQuestionsScreen()),
    ]);
  }

  Widget _panel(List<Widget> children) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      );

  TextStyle get _muted => TextStyle(color: AppTheme.muted, height: 1.4);

  Widget _items(PremiumContent content) => _panel([
        CardTitle(content.open
            ? 'Dans votre espace Premium'
            : 'Un aperçu de l\'espace Premium'),
        const SizedBox(height: 6),
        if (content.items.isEmpty)
          Text(
              'L\'administrateur n\'a pas encore ajouté de contenu Premium '
              'pour votre concours.',
              style: _muted),
        for (final item in content.items) ...[
          const Divider(height: 1),
          Semantics(
            button: true,
            child: InkWell(
              onTap: content.open ? () => _push(item.builder) : _offers,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    IconTile(item.icon),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: AppTheme.ink,
                                  fontWeight: FontWeight.w600)),
                          Text(item.kind, style: _muted),
                        ],
                      ),
                    ),
                    Icon(
                        content.open ? Icons.chevron_right : Icons.lock_outline,
                        size: 20,
                        color: AppTheme.muted),
                  ],
                ),
              ),
            ),
          ),
        ],
      ]);

  Widget _offer(PremiumContent content) => _panel([
        const CardTitle('Passez au Premium'),
        const SizedBox(height: 6),
        if (content.status.pending)
          Text(
              'Votre demande est envoyée. L\'administrateur l\'active dès '
              'qu\'il a reçu votre paiement.',
              style: _muted)
        else if (content.plans.isEmpty)
          Text(
              'Aucune offre n\'est encore ouverte. Elle s\'affichera ici avec '
              'son prix.',
              style: _muted)
        else ...[
          Text(
              'Plus de cours, de sujets et de documents, et vos questions à '
              'l\'administrateur.',
              style: _muted),
          const SizedBox(height: 8),
          for (final plan in content.plans.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(
                    child: Text('${plan.name} · ${plan.durationDays} jours',
                        style: TextStyle(color: AppTheme.ink))),
                const SizedBox(width: 10),
                Text(
                    plan.price > 0 ? TrainingCard.money(plan.price) : 'Gratuit',
                    style: TextStyle(
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
              onPressed: _offers,
              child: Text(content.status.pending
                  ? 'Voir ma demande'
                  : content.plans.isEmpty
                      ? 'Voir le Premium'
                      : 'Demander le Premium')),
        ),
        const Divider(height: 24),
        Text('Vous préférez être encadré ?', style: _muted),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => openMenu(UserRole.candidat, 'formations'),
              child: const Text('Voir les formateurs')),
        ),
      ]);

  Widget _questions(PremiumContent content) => _panel([
        const CardTitle('Vos questions à l\'administrateur'),
        const SizedBox(height: 6),
        Text(
            content.answers > 0
                ? 'Vous avez ${content.answers} '
                    'nouvelle${content.answers > 1 ? 's' : ''} '
                    'réponse${content.answers > 1 ? 's' : ''}.'
                : 'Un point du cours n\'est pas clair ? Lui seul lit votre '
                    'question, et vous seul lisez sa réponse.',
            style: _muted),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
              onPressed: () => _push((_) => const MyQuestionsScreen()),
              child: Text(content.answers > 0
                  ? 'Lire la réponse'
                  : 'Poser une question')),
        ),
        if (content.status.activeUntil case final until? when !kPublicTest) ...[
          const Divider(height: 24),
          Text('Premium actif jusqu\'au ${longDate(until)}', style: _muted),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: _offers,
                child: const Text('Prolonger')),
          ),
        ],
      ]);
}
