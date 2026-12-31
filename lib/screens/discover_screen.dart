import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../theme/app_theme.dart';
import '../widgets/horizon.dart';
import '../widgets/page_body.dart';
import '../widgets/sample_question.dart';
import '../widgets/space_bar.dart';
import '../widgets/theme_mode_button.dart';
import '../widgets/tile_grid.dart';
import 'account_screen.dart';
import 'identification_screen.dart';
import 'welcome_screen.dart';

/// Page de démarrage : présente l'application avant de créer son parcours.
class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key});

  void _start(BuildContext context) => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const IdentificationScreen()),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            _hero(context),
            PageBody(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _title('Tout pour réviser au même endroit'),
                    const SizedBox(height: 16),
                    const TileGrid(
                      children: [
                        _Feature(
                          icon: Icons.library_books_outlined,
                          title: 'Cours et fiches',
                          text: 'L\'essentiel du programme, classé par matière',
                        ),
                        _Feature(
                          icon: Icons.quiz_outlined,
                          title: 'Quiz corrigés',
                          text: 'La bonne réponse expliquée à chaque question',
                        ),
                        _Feature(
                          icon: Icons.timer_outlined,
                          title: 'Examens blancs',
                          text: 'Des sujets chronométrés, comme le jour J',
                        ),
                        _Feature(
                          icon: Icons.insights_outlined,
                          title: 'Votre progression',
                          text: 'Vos points forts et ce qu\'il faut revoir',
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    _title('Prêt en moins d\'une minute'),
                    const SizedBox(height: 16),
                    const _Step(1, 'Indiquez votre nom et votre concours'),
                    const _Step(2, 'Révisez les cours et les annales'),
                    const _Step(3, 'Entraînez-vous et suivez vos progrès'),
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
                          icon: const Icon(Icons.admin_panel_settings_outlined),
                          label: const Text('Accès Formateur / Administrateur'),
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

  Widget _title(String text) => Semantics(
        header: true,
        child: Text(
          text,
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

  Widget _hero(BuildContext context) {
    final question = SampleQuestion(onStart: () => _start(context));
    return Container(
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
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _brand(),
                    SizedBox(height: wide ? 48 : 28),
                    if (kPublicTest) ...[
                      const SpaceChoices(),
                      const SizedBox(height: 32),
                    ],
                    if (wide)
                      Row(
                        children: [
                          Expanded(flex: 6, child: _pitch(context, 42)),
                          const SizedBox(width: 48),
                          Expanded(flex: 5, child: question),
                        ],
                      )
                    else ...[
                      _pitch(context, 30),
                      const SizedBox(height: 28),
                      question,
                    ],
                    const SizedBox(height: 44),
                    Center(child: Sunrise(radius: wide ? 130 : 90)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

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
              'Préparez votre concours de la Police nationale',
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
            'Révisez les cours, entraînez-vous avec des quiz corrigés et '
            'mesurez vos progrès, sur téléphone comme sur ordinateur.',
            style: TextStyle(
                color: AppTheme.frameText, fontSize: 16, height: 1.55),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundBuilder: AppTheme.plainBackground,
              backgroundColor: AppTheme.frameAccent,
              foregroundColor: AppTheme.frame,
              minimumSize: const Size(0, 54),
              padding: const EdgeInsets.symmetric(horizontal: 26),
            ),
            onPressed: () => _start(context),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Commencer gratuitement'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Sans mot de passe ni adresse e-mail',
            style: TextStyle(color: AppTheme.frameIcon, fontSize: 13),
          ),
          if (AccountService.instance != null) ...[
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
  const _Feature({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppTheme.accent, size: 26),
              const SizedBox(height: 10),
              Text(title,
                  style: TextStyle(
                      color: AppTheme.ink,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Flexible(
                child: Text(text,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                        color: AppTheme.muted, fontSize: 12.5, height: 1.35)),
              ),
            ],
          ),
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: AppTheme.fill,
              child: Text('$number',
                  style: const TextStyle(
                      color: AppTheme.onFill, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  style: TextStyle(color: AppTheme.ink, fontSize: 15)),
            ),
          ],
        ),
      );
}
