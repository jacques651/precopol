import '../utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/settings_repository.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../models/enums.dart';
import '../models/formation.dart';
import '../models/participant.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/scoped_title.dart';

/// Liste des admis : participants marqués comme reçus au concours.
class AdmisScreen extends StatefulWidget {
  const AdmisScreen({super.key, this.formation});

  /// Limite la liste aux inscrits de cette formation.
  final Formation? formation;

  @override
  State<AdmisScreen> createState() => _AdmisScreenState();
}

class _AdmisScreenState extends State<AdmisScreen> {
  final ParticipantRepository _repo = ParticipantRepository();
  final SettingsRepository _settings = SettingsRepository();

  List<Participant> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ============================================================
  // CHARGEMENT DES ADMIS
  // ============================================================

  Future<void> _load() async {
    if (mounted) {
      setState(() => _loading = true);
    }

    try {
      final state = context.read<AppState>();
      late final List<Participant> list;

      final formation = widget.formation;
      if (formation != null) {
        final enrolled =
            await FormationParticipantRepository().participantsOf(formation.id);
        list = enrolled.where((person) => person.admitted).toList();
      } else if (state.isAdmin) {
        list = await _repo.all(admittedOnly: true);
      } else {
        final formateurCode = await _settings.currentFormateurCode();

        if (formateurCode == null || formateurCode.trim().isEmpty) {
          list = const [];
        } else {
          list = await _repo.allForFormateurCode(
            formateurCode,
            admittedOnly: true,
          );
        }
      }

      if (!mounted) return;

      setState(() {
        _list = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
      });

      _showMessage(
        'Erreur lors du chargement des admis : $e',
        isError: true,
      );
    }
  }

  // ============================================================
  // MODIFICATION DU RANG / DE LA MENTION
  // ============================================================

  Future<void> _editRank(Participant p) async {
    final TextEditingController controller = TextEditingController(
      text: p.rankLabel ?? '',
    );

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                Icons.emoji_events_outlined,
                color: AppTheme.success,
              ),
              const SizedBox(width: 8),
              const Text('Mention / rang'),
            ],
          ),
          content: TextField(
            controller: controller,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Ex. Major, 3e, Admis…',
              labelText: 'Mention ou rang',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              prefixIcon: const Icon(Icons.military_tech_outlined),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.save_outlined),
              label: const Text('Enregistrer'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.fill,
              ),
            ),
          ],
        );
      },
    );

    if (ok != true) {
      controller.dispose();
      return;
    }

    try {
      await _repo.setAdmitted(
        p.id,
        true,
        rankLabel: controller.text.trim(),
      );

      controller.dispose();

      if (!mounted) return;

      await _load();

      if (!mounted) return;

      _showMessage('Mention / rang mis à jour.');
    } catch (e) {
      controller.dispose();

      if (!mounted) return;

      _showMessage(
        'Erreur lors de la mise à jour : $e',
        isError: true,
      );
    }
  }

  // ============================================================
  // RETIRER UN PARTICIPANT DES ADMIS
  // ============================================================

  Future<void> _remove(Participant p) async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                Icons.remove_circle_outline,
                color: AppTheme.danger,
              ),
              const SizedBox(width: 8),
              const Text('Retirer des admis'),
            ],
          ),
          content: Text(
            'Voulez-vous retirer "${p.name}" de la liste des admis ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill,
              ),
              child: const Text('Retirer'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      await _repo.setAdmitted(
        p.id,
        false,
      );

      if (!mounted) return;

      await _load();

      if (!mounted) return;

      _showMessage(
        '${p.name} a été retiré de la liste des admis.',
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Erreur lors du retrait : $e',
        isError: true,
      );
    }
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppTheme.dangerFill : AppTheme.fill,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: ScopedTitle('Admis', formation: widget.formation),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_outlined),
            tooltip: 'Actualiser',
          ),
        ],
      ),
      body: PageBody(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : _list.isEmpty
                  ? _buildEmptyState()
                  : _buildAdmisList()),
    );
  }

  // ============================================================
  // ÉTAT VIDE
  // ============================================================

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppTheme.success.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.emoji_events_outlined,
                size: 60,
                color: AppTheme.success.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Aucun admis pour le moment',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Marquez un participant comme « admis » '
              'depuis l’écran Participants.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Actualiser'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // LISTE DES ADMIS
  // ============================================================

  Widget _buildAdmisList() {
    return Column(
      children: [
        _buildSummaryHeader(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              itemCount: _list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final Participant participant = _list[index];

                return _buildParticipantCard(
                  participant,
                  index,
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // EN-TÊTE / STATISTIQUES
  // ============================================================

  Widget _buildSummaryHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: AppTheme.success.withValues(alpha: 0.08),
        border: Border(
          bottom: BorderSide(
            color: AppTheme.success.withValues(alpha: 0.12),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.success.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.emoji_events,
              color: AppTheme.success,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_list.length} admis',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.success,
                    fontSize: 15,
                  ),
                ),
                Text(
                  _list.length > 1
                      ? 'Participants reçus au concours'
                      : 'Participant reçu au concours',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // CARTE PARTICIPANT
  // ============================================================

  Widget _buildParticipantCard(
    Participant p,
    int index,
  ) {
    final String sub = _buildParticipantSubtitle(p);
    final bool hasRank = p.rankLabel != null && p.rankLabel!.trim().isNotEmpty;

    return Card(
      elevation: 1,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: AppTheme.success.withValues(alpha: 0.15),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 6,
        ),
        leading: _buildRankAvatar(
          index,
        ),
        title: Text(
          p.name,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppTheme.primary,
          ),
        ),
        subtitle: sub.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  sub,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.muted,
                  ),
                ),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasRank) _buildRankChip(p.rankLabel!),
            PopupMenuButton<String>(
              tooltip: 'Actions',
              onSelected: (value) {
                switch (value) {
                  case 'rank':
                    _editRank(p);
                    break;

                  case 'remove':
                    _remove(p);
                    break;
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem<String>(
                  value: 'rank',
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_events_outlined,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text('Mention / rang'),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'remove',
                  child: Row(
                    children: [
                      Icon(
                        Icons.remove_circle_outline,
                        size: 18,
                        color: AppTheme.danger,
                      ),
                      const SizedBox(width: 8),
                      const Text('Retirer des admis'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        onTap: () => _editRank(p),
      ),
    );
  }

  // ============================================================
  // AVATAR / RANG
  // ============================================================

  Widget _buildRankAvatar(int index) {
    final int position = index + 1;

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: AppTheme.success.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.emoji_events,
            color: AppTheme.success,
            size: 24,
          ),
          Positioned(
            bottom: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 1,
              ),
              decoration: BoxDecoration(
                color: AppTheme.fill,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$position',
                style: const TextStyle(
                  color: AppTheme.onFill,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankChip(String rank) {
    return Container(
      constraints: const BoxConstraints(
        maxWidth: 100,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.border,
        ),
      ),
      child: Text(
        rank,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppTheme.primary,
        ),
      ),
    );
  }

  // ============================================================
  // SOUS-TITRE DU PARTICIPANT
  // ============================================================

  String _buildParticipantSubtitle(Participant p) {
    final List<String> parts = [];

    final String? cycleCode = p.cycle;

    if (cycleCode != null && cycleCode.isNotEmpty) {
      try {
        parts.add(
          CycleX.fromCode(cycleCode).label,
        );
      } catch (error, stackTrace) {
        logRecoverableError('admis_screen', error, stackTrace);
        parts.add(cycleCode);
      }
    }

    final String? groupe = p.groupe;

    if (groupe != null && groupe.isNotEmpty) {
      parts.add(groupe);
    }

    return parts.join(' · ');
  }
}
