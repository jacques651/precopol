import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/ads_card.dart';
import '../widgets/horizon.dart';
import '../widgets/page_body.dart';
import '../widgets/public_guide.dart';
import '../widgets/sample_question.dart';
import '../widgets/study_widgets.dart';
import '../widgets/theme_mode_button.dart';
import '../widgets/trainers_list.dart';
import 'account_screen.dart';
import 'identification_screen.dart';
import 'trainer_application_screen.dart';
import 'welcome_screen.dart';

/// Accueil ouvert à tous : la plateforme, les annonces, et le choix entre
/// candidat et formateur.
class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key});

  /// Une personne déjà inscrite retrouve son parcours.
  void _candidate(BuildContext context) {
    final state = context.read<AppState>();
    if (state.hasProfile) {
      state.switchToCandidat();
    } else {
      _push(context, const IdentificationScreen());
    }
  }

  /// Un formateur connecté ouvre son espace ; les autres déposent une demande.
  void _trainer(BuildContext context) {
    final state = context.read<AppState>();
    final role = state.account?.role;
    if (role == UserRole.formateur || role == UserRole.admin) {
      state.enterFormateur();
    } else {
      _push(context, const TrainerApplicationScreen());
    }
  }

  void _push(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            _hero(context),
            PageBody.narrow(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const WelcomePicture(),
                    const SizedBox(height: 32),
                    AdsCard(empty: _adsInvitation(context)),
                    const SizedBox(height: 28),
                    _title('Les concours préparés'),
                    const SizedBox(height: 14),
                    const ExamsCovered(),
                    const SizedBox(height: 44),
                    _title('Ce que vous trouverez ici'),
                    const SizedBox(height: 8),
                    const _Feature('Cours et fiches',
                        'L\'essentiel du programme, classé par matière.'),
                    const _Feature('Quiz corrigés',
                        'La bonne réponse, expliquée à chaque question.'),
                    const _Feature('Examens blancs',
                        'Des sujets chronométrés, comme le jour du concours.'),
                    const _Feature('Des formateurs',
                        'Suivez celui de votre choix et rejoignez ses membres.'),
                    const SizedBox(height: 44),
                    _title('Comment ça se passe'),
                    const SizedBox(height: 14),
                    ProfileSteps(
                      onCandidate: () => _candidate(context),
                      onTrainer: () => _trainer(context),
                    ),
                    const SizedBox(height: 44),
                    TrainersList(title: _title('Nos formateurs')),
                    SampleQuestion(onStart: () => _candidate(context)),
                    const SizedBox(height: 44),
                    _title('Vos questions'),
                    const SizedBox(height: 14),
                    const CommonQuestions(),
                    // Avec un serveur, chacun entre par son compte.
                    if (!kPublicTest && AccountService.instance == null) ...[
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) => const WelcomeScreen()),
                          ),
                          icon: const Icon(Icons.school_outlined),
                          label: const Text('Accès formateur avec un code'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  /// Sans annonce publiée, la place réservée le dit.
  Widget _adsInvitation(BuildContext context) => StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardTitle('Annonces'),
            const SizedBox(height: 8),
            Text(
                'Les annonces des formateurs et des partenaires s\'affichent ici. '
                'Aucune n\'est publiée pour le moment.',
                style: TextStyle(color: AppTheme.muted, height: 1.4)),
          ],
        ),
      );

  Widget _title(String text) => Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 24,
            fontWeight: FontWeight.w600,
            letterSpacing: -.4,
          ),
        ),
      );

  Widget _hero(BuildContext context) => Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.frameAccent)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppTheme.sky,
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: PageBody(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 820;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _brand(),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 72),
                                child: _pitch(context, 52),
                              ),
                            ),
                            const SizedBox(width: 48),
                            const Sunrise(radius: 190),
                          ],
                        )
                      else ...[
                        const SizedBox(height: 28),
                        _pitch(context, 34),
                        const SizedBox(height: 28),
                        const Center(child: Sunrise(radius: 64)),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

  Widget _brand() => Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/images/preco_pn_logo.jpeg',
                width: 48, height: 48),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'PRECO-POL',
              style: TextStyle(
                color: AppTheme.onFill,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconTheme.merge(
            data: const IconThemeData(color: AppTheme.frameIcon),
            child: const ThemeModeButton(),
          ),
        ],
      );

  Widget _pitch(BuildContext context, double size) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Bienvenue.\nVotre concours de la Police se prépare ici.',
              style: TextStyle(
                color: AppTheme.onFill,
                fontSize: size,
                height: 1.15,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Révisez à votre rythme, seul ou avec un formateur, sur téléphone '
            'comme sur ordinateur.',
            style: TextStyle(
                color: AppTheme.frameText, fontSize: 16, height: 1.55),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundBuilder: AppTheme.plainBackground,
                  backgroundColor: AppTheme.frameAccent,
                  foregroundColor: AppTheme.frame,
                  minimumSize: const Size(0, 54),
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                ),
                onPressed: () => _candidate(context),
                child: const Text('Je suis candidat'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: AppTheme.frameAccent,
                  side: const BorderSide(color: AppTheme.frameAccent),
                  minimumSize: const Size(0, 54),
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                ),
                onPressed: () => _trainer(context),
                child: const Text('Je suis formateur'),
              ),
            ],
          ),
          if (AccountService.instance != null &&
              context.watch<AppState>().account == null) ...[
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.frameAccent,
                padding: EdgeInsets.zero,
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const AccountScreen()),
              ),
              child: const Text('J\'ai déjà un compte · Se connecter'),
            ),
          ],
        ],
      );
}

class _Feature extends StatelessWidget {
  const _Feature(this.title, this.text);

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppTheme.border))),
        child: Row(
          children: [
            const SunDisc(value: 1, size: 12),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          color: AppTheme.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(text,
                      style: TextStyle(
                          color: AppTheme.muted, fontSize: 15, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );
}
