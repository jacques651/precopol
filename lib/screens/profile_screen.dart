import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/progress_sync.dart';
import '../data/repositories/premium_repository.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/study_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../models/enums.dart';
import '../models/progress.dart';
import '../models/study.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/appearance_tile.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/space_bar.dart';
import '../widgets/study_widgets.dart';
import '../widgets/tile_grid.dart';
import 'account_screen.dart';
import 'aide_screen.dart';
import 'premium_screen.dart';
import 'trainer_application_screen.dart';

/// Mon profil : la progression, puis le concours, le compte et l'aide.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _showAccount = false;
  StudyLog _log = const StudyLog();
  List<CategoryProgress> _themes = const [];
  bool _loading = true;

  /// Premium n'apparaît que si l'administrateur propose une offre.
  bool _premium = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Affiche d'abord les progrès de l'appareil, puis ceux des autres.
  Future<void> _load() async {
    await _read();
    if (await ProgressSync.instance.sync() && mounted) await _read();
  }

  Future<void> _read() async {
    final state = context.read<AppState>();
    final user = state.user;
    if (user == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final log = await StudyRepository().load(user.id);
      final themes = await ProgressRepository()
          .progressForUser(user.id, cycle: state.cycle);
      final premium = PremiumRepository();
      final offered = kPublicTest ||
          (await premium.plans()).isNotEmpty ||
          (await premium.statusFor(user.id)).isActive;
      if (!mounted) return;
      setState(() {
        _premium = offered;
        _log = log;
        _themes = themes;
      });
    } catch (error, stackTrace) {
      logRecoverableError('profile_screen', error, stackTrace);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Mon profil')),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _identity(context, state),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Ma progression')),
              ButtonSegment(value: true, label: Text('Mon compte')),
            ],
            selected: {_showAccount},
            onSelectionChanged: (value) =>
                setState(() => _showAccount = value.first),
          ),
          const SizedBox(height: 16),
          if (_showAccount) ..._settings(context, state) else ..._progress(),
        ],
      )),
    );
  }

  Widget _identity(BuildContext context, AppState state) {
    final name = state.user?.name.trim() ?? '';
    return StudyCard(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name.isEmpty ? 'Candidat' : name,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink)),
              const SizedBox(height: 4),
              Text(
                  [
                    if (state.cycle != null) state.cycle!.label,
                    if (state.concoursType != null) state.concoursType!.label,
                  ].join(' · '),
                  style: TextStyle(color: AppTheme.muted)),
            ],
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              await _changeProfile(context, state);
              await _load();
            },
            child: const Text('Modifier mon concours'),
          ),
        ],
      ),
    );
  }

  List<Widget> _progress() {
    if (_loading) return const [Center(child: CircularProgressIndicator())];
    final answered =
        _themes.fold<int>(0, (sum, theme) => sum + theme.questionsAnswered);
    final correct =
        _themes.fold<int>(0, (sum, theme) => sum + theme.correctAnswers);
    final streak = _log.streak(DateTime.now());
    final started = _themes.where((t) => t.questionsAnswered > 0).toList()
      ..sort((a, b) => b.successRate.compareTo(a.successRate));
    final waiting = _themes.where((t) => t.questionsAnswered == 0);
    return [
      TileGrid(
        tileHeight: 118,
        children: [
          PastelTile(
              icon: Icons.quiz_outlined,
              title: '$answered',
              titleFontSize: 20,
              subtitle: 'question${answered > 1 ? 's' : ''} '
                  'traitée${answered > 1 ? 's' : ''}'),
          PastelTile(
              icon: Icons.check,
              title: answered == 0
                  ? '·'
                  : '${(correct / answered * 100).round()} %',
              titleFontSize: 20,
              subtitle: 'de bonnes réponses'),
          PastelTile(
              icon: Icons.local_fire_department_outlined,
              title: '$streak jour${streak > 1 ? 's' : ''}',
              titleFontSize: 20,
              subtitle: 'de révision de suite'),
        ],
      ),
      const SizedBox(height: 16),
      StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CardTitle('Réussite par thème'),
            const SizedBox(height: 14),
            for (final theme in [...started, ...waiting])
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: RateBar(
                  label: theme.categoryName,
                  rate: theme.questionsAnswered == 0 ? null : theme.successRate,
                ),
              ),
            Text('Mise à jour après chaque quiz.',
                style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          ],
        ),
      ),
      if (_log.results.isNotEmpty) ...[
        const SizedBox(height: 16),
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardTitle('Derniers résultats'),
              for (final result in _log.results.take(5))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Expanded(
                          child: Text(result.title,
                              style: TextStyle(color: AppTheme.ink))),
                      const SizedBox(width: 12),
                      Text('${result.correct}/${result.total}',
                          style: TextStyle(
                              color: AppTheme.ink,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _settings(BuildContext context, AppState state) => [
        _tile(
          context,
          icon: Icons.public,
          title: 'Espace public',
          subtitle: 'Accueil, annonces et liste des formateurs',
          onTap: () => openPublicSpace(state),
        ),
        const AppearanceTile(),
        _tile(
          context,
          icon: Icons.event_outlined,
          title: 'Date de mon concours',
          subtitle: _log.examDate == null
              ? 'Facultative, elle règle le compte à rebours'
              : longDate(_log.examDate!),
          onTap: () async {
            final user = state.user;
            if (user == null) return;
            if (await editExamDate(context, user.id, _log.examDate)) {
              await _load();
            }
          },
        ),
        if (state.hasServer) ..._account(context, state),
        if (_premium)
          _tile(
            context,
            icon: Icons.workspace_premium_outlined,
            title: 'Premium',
            subtitle: 'Offres et abonnement en cours',
            onTap: () => _push(context, const PremiumScreen()),
          ),
        _trainerEntry(context, state),
        _tile(
          context,
          icon: Icons.help_outline,
          title: 'Aide et guide',
          subtitle: 'Comprendre les parcours, les accès et les règles',
          onTap: () => _push(context, const AideScreen()),
        ),
        _tile(
          context,
          icon: Icons.logout,
          color: AppTheme.danger,
          title: 'Se déconnecter',
          subtitle: 'Changer d\'identité ou de profil',
          onTap: () => _logout(context, state),
        ),
        if (state.account != null && state.account!.role != UserRole.admin)
          _tile(
            context,
            icon: Icons.delete_outline,
            color: AppTheme.danger,
            title: 'Supprimer mon compte',
            subtitle: 'Effacer définitivement le compte et ses résultats',
            onTap: () => _deleteAccount(context, state),
          ),
      ];

  List<Widget> _account(BuildContext context, AppState state) {
    final account = state.account;
    if (account == null) {
      return [
        _tile(
          context,
          icon: Icons.person_add_alt_outlined,
          title: 'Créer un compte',
          subtitle: 'Garder votre profil et demander un accès formateur',
          onTap: () => _push(context, const AccountScreen(create: true)),
        ),
        _tile(
          context,
          icon: Icons.login,
          title: 'Se connecter',
          subtitle: 'J\'ai déjà un compte',
          onTap: () => _push(context, const AccountScreen()),
        ),
      ];
    }
    return [
      Card(
        margin: const EdgeInsets.symmetric(vertical: 5),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: AppTheme.tint,
            child: Icon(Icons.verified_user_outlined, color: AppTheme.accent),
          ),
          title: Text(account.name,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${account.email} · ${account.role.label}'),
        ),
      ),
      if (account.role == UserRole.admin)
        _tile(
          context,
          icon: Icons.admin_panel_settings_outlined,
          title: 'Ouvrir l\'espace administrateur',
          subtitle: 'Demandes, contenus et accès',
          onTap: () => _openSpace(context, state.enterAdmin),
        ),
    ];
  }

  Future<void> _openSpace(
      BuildContext context, Future<bool> Function() enter) async {
    final opened = await enter();
    if (!context.mounted) return;
    if (opened) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      _notify(context, 'Votre compte n\'a pas accès à cet espace.');
    }
  }

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Widget _trainerEntry(BuildContext context, AppState state) {
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    if (state.hasServer) {
      return state.account?.role == UserRole.formateur
          ? _tile(
              context,
              icon: Icons.login,
              title: 'Ouvrir mon espace formateur',
              subtitle: 'Accès activé par l’administration',
              onTap: () => _openSpace(context, state.enterFormateur),
            )
          : _tile(
              context,
              icon: Icons.school_outlined,
              title: 'Devenir formateur',
              subtitle: 'Déposer ou suivre ma demande',
              onTap: () => _push(context, const TrainerApplicationScreen()),
            );
    }
    return FutureBuilder<TrainerApplication?>(
      future: TrainerApplicationRepository().latest(user.id),
      builder: (context, snapshot) {
        final application = snapshot.data;
        final approved =
            application?.status == 'APPROVED' && application?.code != null;
        if (approved) {
          return _tile(
            context,
            icon: Icons.login,
            title: 'Ouvrir mon espace formateur',
            subtitle: 'Accès activé par l’administration',
            onTap: () async {
              await state.enterFormateur(
                name: application!.name,
                code: application.code!,
              );
              if (context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
          );
        }
        return _tile(
          context,
          icon: application?.status == 'PENDING'
              ? Icons.hourglass_top_outlined
              : Icons.school_outlined,
          title: application?.status == 'PENDING'
              ? 'Ma demande formateur'
              : 'Devenir formateur',
          subtitle: application?.status == 'PENDING'
              ? 'En attente de validation administrative'
              : 'Déposer ou suivre ma demande',
          onTap: () => _push(context, const TrainerApplicationScreen()),
        );
      },
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    Color? color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      color: AppTheme.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppTheme.border),
      ),
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.tint,
          child: Icon(icon, color: color ?? AppTheme.accent),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
        onTap: onTap,
      ),
    );
  }

  Future<void> _push(BuildContext context, Widget screen) {
    return Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // ---------------------------------------------------------------------------
  // Changer de concours
  // ---------------------------------------------------------------------------
  Future<void> _changeProfile(BuildContext context, AppState st) async {
    var type = st.concoursType ?? ConcoursType.professionnel;
    var cycle = st.cycle ?? Cycle.officier;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Mon concours'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ConcoursType>(
                initialValue: type,
                decoration: const InputDecoration(
                    labelText: 'Type', border: OutlineInputBorder()),
                items: ConcoursType.values
                    .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)))
                    .toList(),
                onChanged: (v) => setLocal(() {
                  type = v ?? type;
                  if (!type.corps.contains(cycle)) cycle = type.corps.first;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Cycle>(
                initialValue: cycle,
                decoration: const InputDecoration(
                    labelText: 'Corps', border: OutlineInputBorder()),
                items: type.corps
                    .map(
                        (c) => DropdownMenuItem(value: c, child: Text(c.label)))
                    .toList(),
                onChanged: (v) => setLocal(() => cycle = v ?? cycle),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Valider')),
          ],
        ),
      ),
    );
    if (ok == true) await st.setProfile(cycle, type);
  }

  Future<void> _logout(BuildContext context, AppState state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Se déconnecter'),
        content: const Text(
            'Ton profil sera effacé et tu reviendras à l\'identification. '
            'Tes données d\'entraînement restent sur l\'appareil.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundBuilder: AppTheme.plainBackground,
                  backgroundColor: AppTheme.dangerFill),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (ok != true) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!context.mounted) return;
    // Sinon « Mon profil » resterait affiché par-dessus la page de démarrage.
    Navigator.of(context).popUntil((route) => route.isFirst);
    await state.logout();
  }
}

/// Demande confirmation, car la suppression est définitive.
Future<void> _deleteAccount(BuildContext context, AppState state) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Supprimer mon compte'),
      content: const Text(
          'Votre compte, votre profil et vos résultats sur cet appareil '
          'seront effacés définitivement. Cette action est irréversible.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler')),
        FilledButton(
            style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await state.deleteAccount();
    navigator.popUntil((route) => route.isFirst);
  } on AccountException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message)));
  }
}
