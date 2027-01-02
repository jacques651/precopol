import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_screen.dart';
import 'legal_screen.dart';
import '../config/public_test.dart';
import '../data/account_service.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/ads_card.dart';
import '../widgets/page_body.dart';
import '../widgets/public_guide.dart';
import '../widgets/sample_question.dart';
import '../widgets/theme_mode_button.dart';
import '../widgets/trainers_list.dart';
import 'account_screen.dart';
import 'identification_screen.dart';
import 'trainer_application_screen.dart';
import 'welcome_screen.dart';

/// Accueil ouvert à tous : la plateforme, les annonces, et le choix entre
/// candidat et formateur.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _trainersKey = GlobalKey();
  bool _hasTrainers = false;

  void _showTrainers() {
    final target = _trainersKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(target,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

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
        // Tout est construit d'un coup : le lien du haut mène à la liste du bas.
        body: SingleChildScrollView(
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hero(context),
            PageBody(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 48, 24, 48),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Promises(),
                    const SizedBox(height: 56),
                    LayoutBuilder(builder: (context, constraints) {
                      final trial = [
                        _title('Essayez une question'),
                        const SizedBox(height: 16),
                        SampleQuestion(onStart: () => _candidate(context)),
                      ];
                      final answers = [
                        _title('Avant de commencer'),
                        const SizedBox(height: 6),
                        const CommonQuestions(),
                      ];
                      return constraints.maxWidth < 820
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ...trial,
                                const SizedBox(height: 48),
                                ...answers
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 64,
                              children: [
                                for (final part in [trial, answers])
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: part,
                                    ),
                                  ),
                              ],
                            );
                    }),
                    const SizedBox(height: 48),
                    TrainersList(
                      key: _trainersKey,
                      title: _title('Nos formateurs'),
                      hideEmpty: true,
                      onCount: (count) =>
                          setState(() => _hasTrainers = count > 0),
                    ),
                    const AdsCard(),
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
        )),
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
                      SizedBox(height: wide ? 40 : 28),
                      _welcome(context, constraints.maxWidth),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.only(top: 28, bottom: 40),
                                child: _pitch(context, 20),
                              ),
                            ),
                            const SizedBox(width: 48),
                            const SunrisePicture(radius: 212),
                          ],
                        )
                      else ...[
                        const SizedBox(height: 14),
                        _pitch(context, 16),
                        const SizedBox(height: 28),
                        const Center(child: SunrisePicture(radius: 132)),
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

  /// Le titre est coupé selon le sens, et sa taille suit la largeur : les
  /// lignes restent équilibrées sur tous les écrans.
  Widget _welcome(BuildContext context, double width) {
    final lines = width < 560
        ? const [
            'Bienvenue sur PRECO‑POL,',
            'une plateforme de préparation',
            'aux concours de la Police',
          ]
        : const [
            'Bienvenue sur PRECO‑POL, une plateforme',
            'de préparation aux concours de la Police',
          ];
    const style = TextStyle(
      fontFamily: 'Inter',
      color: AppTheme.onFill,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -.3,
    );
    const sample = 100.0;
    final painter = TextPainter(
      text: TextSpan(
          text: lines.join('\n'), style: style.copyWith(fontSize: sample)),
      textDirection: TextDirection.ltr,
    )..layout();
    final fitted = sample * width / painter.width * .98;
    painter.dispose();
    // Avec de très grands caractères, le texte se coupe où il peut.
    final enlarged = MediaQuery.textScalerOf(context).scale(10) > 10;
    return Semantics(
      header: true,
      child: Text(
        lines.join(enlarged ? ' ' : '\n'),
        style: style.copyWith(
            fontSize: math.min(
                fitted,
                width >= 820
                    ? 38
                    : width >= 560
                        ? 32
                        : 26)),
      ),
    );
  }

  Widget _pitch(BuildContext context, double size) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sous-officier, officier ou commissaire :\n'
            'révisez à votre rythme, seul ou avec un formateur.',
            style: TextStyle(
                color: AppTheme.frameText, fontSize: size, height: 1.5),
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
          const SizedBox(height: 12),
          Wrap(spacing: 20, children: [
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.frameAccent,
                padding: EdgeInsets.zero,
              ),
              onPressed: () => _push(
                  context,
                  AboutScreen(
                      onCandidate: () => _candidate(context),
                      onTrainer: () => _trainer(context))),
              icon: const Icon(Icons.info_outline, size: 20),
              label: const Text('PRECO‑POL, c\'est quoi ?'),
            ),
            if (_hasTrainers)
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.frameAccent,
                  padding: EdgeInsets.zero,
                ),
                onPressed: _showTrainers,
                icon: const Icon(Icons.groups_outlined, size: 20),
                label: const Text('Voir les formateurs'),
              ),
          ]),
          const SizedBox(height: 8),
          // Le titre pourrait laisser croire à un site de l'État.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            children: [
              const Text('Ce n\'est pas le site officiel des concours.',
                  style: TextStyle(color: AppTheme.frameText, fontSize: 13)),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.frameText,
                  padding: EdgeInsets.zero,
                  textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      decoration: TextDecoration.underline),
                ),
                onPressed: () => _push(context, const LegalScreen()),
                child: const Text('Conditions et confidentialité'),
              ),
              if (kIsWeb)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.frameText,
                    padding: EdgeInsets.zero,
                    textStyle: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        decoration: TextDecoration.underline),
                  ),
                  onPressed: () =>
                      launchUrl(Uri.base.resolve('telecharger.html')),
                  child: const Text('Application Android'),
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
