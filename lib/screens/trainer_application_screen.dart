import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../models/trainer_card.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/space_bar.dart';
import '../widgets/study_widgets.dart';
import '../widgets/trainer_card_form.dart';
import 'account_screen.dart';

/// Demande d'accès à l'espace formateur, avec ou sans parcours de candidat.
class TrainerApplicationScreen extends StatefulWidget {
  const TrainerApplicationScreen({super.key});

  @override
  State<TrainerApplicationScreen> createState() =>
      _TrainerApplicationScreenState();
}

class _TrainerApplicationScreenState extends State<TrainerApplicationScreen> {
  static const _visitorKey = 'visitor_id';

  final _repository = TrainerApplicationRepository();
  TrainerApplication? _application;
  bool _loading = true;
  bool _again = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Avec le serveur, la demande est liée à un compte.
  bool get _accountNeeded =>
      AccountService.instance != null &&
      context.read<AppState>().account == null;

  /// Sans serveur, la personne n'a peut-être aucun parcours de candidat.
  Future<String> _visitorId() async {
    final settings = SettingsRepository();
    final saved = await settings.get(_visitorKey);
    if (saved != null && saved.isNotEmpty) return saved;
    final id = const Uuid().v4();
    await settings.set(_visitorKey, id);
    return id;
  }

  /// La page de connexion revient à l'accueil : on rouvre alors la demande.
  Future<void> _signIn({required bool create}) async {
    final state = context.read<AppState>();
    final navigator = Navigator.of(context);
    await navigator.push(
        MaterialPageRoute<void>(builder: (_) => AccountScreen(create: create)));
    if (state.account == null || !navigator.mounted) return;
    await navigator.push(MaterialPageRoute<void>(
        builder: (_) => const TrainerApplicationScreen()));
  }

  Future<void> _load() async {
    if (_accountNeeded) {
      setState(() => _loading = false);
      return;
    }
    final user = context.read<AppState>().user;
    try {
      var application = user == null ? null : await _repository.latest(user.id);
      // Demande déposée depuis l'accueil, avant de créer un parcours.
      final visitor = await SettingsRepository().get(_visitorKey);
      if (application == null && AccountService.instance == null) {
        if ((visitor ?? '').isNotEmpty) {
          application = await _repository.latest(visitor!);
        }
      }
      if (!mounted) return;
      setState(() {
        _application = application;
        _again = false;
        _error = null;
        _loading = false;
      });
    } on AccountException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _submit(TrainerCard card) async {
    final user = context.read<AppState>().user;
    try {
      await _repository.request(user?.id ?? await _visitorId(), card);
      if (mounted) await _load();
    } on AccountException catch (error) {
      _show(error.message);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openTrainerSpace() async {
    final application = _application;
    if (application?.code == null) return;
    final opened = await context.read<AppState>().enterFormateur(
          name: application!.name,
          code: application.code!,
        );
    if (!mounted) return;
    if (!opened) {
      _show('Accès indisponible. Vérifiez votre connexion Internet.');
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final userName = context.watch<AppState>().user?.name ?? '';
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Devenir formateur')),
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Icon(Icons.school_outlined,
                        size: 48, color: AppTheme.primary),
                    const SizedBox(height: 14),
                    const Text('Candidature formateur',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 23, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'Déposez votre demande. L’administrateur la valide avant l’ouverture de votre espace personnel.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.muted, height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    if (kPublicTest) ...[
                      _testAccess(),
                      const SizedBox(height: 16),
                    ],
                    _content(userName),
                  ],
                )),
    );
  }

  /// Un testeur n'attend la validation de personne.
  Widget _testAccess() => StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CardTitle('Version de test'),
            const SizedBox(height: 4),
            Text(
                'Découvrez l\'espace formateur tout de suite, sans attendre de '
                'validation.',
                style: TextStyle(color: AppTheme.muted, height: 1.4)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => openTestTrainer(context.read<AppState>()),
              child: const Text('Essayer l\'espace formateur'),
            ),
          ],
        ),
      );

  Widget _content(String userName) {
    if (_accountNeeded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
              'Créez d\'abord votre compte : il servira à ouvrir votre espace '
              'quand votre demande sera acceptée.',
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: () => _signIn(create: true),
              child: const Text('Créer mon compte')),
          const SizedBox(height: 8),
          TextButton(
              onPressed: () => _signIn(create: false),
              child: const Text('J\'ai déjà un compte')),
        ],
      );
    }
    if (_error != null) {
      return Column(
        children: [
          Text(_error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.danger)),
          TextButton(onPressed: _load, child: const Text('Réessayer')),
        ],
      );
    }
    final application = _application;
    if (application == null || _again) {
      return Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (userName.isNotEmpty) ...[
                Text('Votre identité candidat : $userName',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
              ],
              TrainerCardForm(
                initial: application?.card,
                application: true,
                submitLabel: 'Envoyer ma demande',
                onSubmit: _submit,
              ),
            ],
          ),
        ),
      );
    }

    final approved = application.status == 'APPROVED';
    final refused = application.status == 'REFUSED';
    final color = approved
        ? AppTheme.success
        : refused
            ? AppTheme.danger
            : AppTheme.accent;
    final icon = approved
        ? Icons.verified_outlined
        : refused
            ? Icons.cancel_outlined
            : Icons.hourglass_top_outlined;
    final label = approved
        ? 'Demande acceptée'
        : refused
            ? 'Demande refusée'
            : 'Demande en attente';
    final detail = approved
        ? 'Votre espace formateur est prêt.'
        : refused
            ? 'Vous pouvez contacter l’administration pour plus d’informations.'
            : 'L’administration examinera votre demande prochainement.';
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(icon, color: color, size: 42),
            const SizedBox(height: 12),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 8),
            Text(application.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted)),
            if (refused) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() => _again = true),
                child: const Text('Refaire une demande'),
              ),
            ],
            if (approved) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _openTrainerSpace,
                icon: const Icon(Icons.login),
                label: const Text('Ouvrir mon espace formateur'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
