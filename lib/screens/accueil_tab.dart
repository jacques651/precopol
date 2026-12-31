import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/progress_sync.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../models/enums.dart';
import '../models/progress.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/app_shell.dart';
import '../widgets/header_banner.dart';
import '../widgets/page_body.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/tile_grid.dart';

/// Accueil du candidat : son concours, sa progression et ses raccourcis.
class AccueilTab extends StatelessWidget {
  const AccueilTab({super.key});

  /// Fonctions les plus utiles pour réviser : (rubrique, position).
  static const _shortcuts = [(2, 0), (2, 1), (1, 0), (1, 2)];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final name = state.userName?.trim() ?? '';
    final contest = [
      if (state.concoursType != null) state.concoursType!.label,
      if (state.cycle != null) state.cycle!.label,
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accueil'),
        actions: <Widget>[
          _trainerNotification(state),
          if (!ShellScope.hasSidebarOf(context))
            IconButton(
              tooltip: accountItem.label,
              icon: Icon(accountItem.icon),
              onPressed: () => ShellNav.instance.open(accountItem, section: 0),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: <Widget>[
            HeaderBanner(
              title: 'Bonjour ${name.isEmpty ? 'Candidat' : name}',
              tagline: contest.isEmpty ? 'Concours à définir' : contest,
            ),
            const SizedBox(height: 16),
            if (state.user != null) _ProgressCard(userId: state.user!.id),
            const SizedBox(height: 22),
            Text(
              'Continuer à réviser',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink),
            ),
            const SizedBox(height: 12),
            TileGrid(
              children: [
                for (final (section, index) in _shortcuts)
                  _shortcut(section, candidateSections[section].items[index]),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _shortcut(int section, NavItem item) => PastelTile(
        icon: item.icon,
        title: item.label,
        subtitle: item.caption,
        onTap: () => ShellNav.instance.open(item, section: section),
      );

  Widget _trainerNotification(AppState state) {
    final user = state.user;
    // Avec un serveur, l'espace s'ouvre depuis « Mon compte ».
    if (user == null || state.hasServer) return const SizedBox.shrink();
    return FutureBuilder<TrainerApplication?>(
      future: TrainerApplicationRepository().latest(user.id),
      builder: (context, snapshot) {
        final application = snapshot.data;
        final approved =
            application?.status == 'APPROVED' && application?.code != null;
        if (!approved) return const SizedBox.shrink();
        return IconButton(
          tooltip: 'Votre accès formateur est activé',
          icon: const Badge(
            backgroundColor: AppTheme.focus,
            smallSize: 8,
            child: Icon(Icons.notifications_active_outlined),
          ),
          onPressed: () => state.enterFormateur(
            name: application!.name,
            code: application.code!,
          ),
        );
      },
    );
  }
}

/// Résumé des résultats aux quiz, relu à chaque retour sur l'accueil.
class _ProgressCard extends StatefulWidget {
  const _ProgressCard({required this.userId});

  final String userId;

  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard> {
  List<CategoryProgress> _items = const [];

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(_ProgressCard old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) _load();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_load);
    super.dispose();
  }

  /// Affiche d'abord les progrès de l'appareil, puis ceux des autres.
  Future<void> _load() async {
    await _read();
    if (await ProgressSync.instance.sync() && mounted) await _read();
  }

  Future<void> _read() async {
    try {
      final items = await ProgressRepository().progressForUser(widget.userId);
      if (mounted) setState(() => _items = items);
    } catch (error, stackTrace) {
      logRecoverableError('accueil_tab', error, stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    final practiced = _items
        .where((item) => item.questionsAnswered > 0)
        .toList()
      ..sort((a, b) => a.successRate.compareTo(b.successRate));
    final answered =
        practiced.fold<int>(0, (sum, item) => sum + item.questionsAnswered);
    final correct =
        practiced.fold<int>(0, (sum, item) => sum + item.correctAnswers);
    final rate = answered == 0 ? 0.0 : correct / answered;
    final sections = candidateSections;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Ma progression',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink)),
                ),
                TextButton(
                  onPressed: () => answered == 0
                      ? ShellNav.instance
                          .open(sections[2].items.first, section: 2)
                      : ShellNav.instance
                          .open(sections[0].items.first, section: 0),
                  child: Text(answered == 0 ? 'Commencer' : 'Voir le détail'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (answered == 0)
              Text(
                'Faites un premier quiz pour connaître votre niveau.',
                style: TextStyle(color: AppTheme.muted, height: 1.4),
              )
            else ...[
              Text(
                '${(rate * 100).round()} % de bonnes réponses sur '
                '$answered question${answered > 1 ? 's' : ''}',
                style:
                    TextStyle(color: AppTheme.ink, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: rate,
                  minHeight: 8,
                  backgroundColor: AppTheme.surfaceAlt,
                ),
              ),
              if (practiced.first.successRate < 70) ...[
                const SizedBox(height: 10),
                Text(
                  'À renforcer : ${practiced.first.categoryName}',
                  style: TextStyle(color: AppTheme.muted),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
