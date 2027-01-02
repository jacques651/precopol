import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/account_service.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/payment_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/sharing_service.dart';
import '../data/training_sync.dart';
import '../models/enums.dart';
import '../models/trainer_card.dart';
import '../navigation/app_sections.dart';
import '../navigation/library_fact.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../utils/app_logger.dart';
import '../widgets/horizon.dart';
import '../widgets/menu_cards.dart';
import '../widgets/page_body.dart';
import 'ads_screen.dart';
import 'main_scaffold.dart';
import 'trainer_sessions_screen.dart';

/// Espace Formateur : accueil, formations, contenus et promotion.
class FormateurHomeScreen extends StatelessWidget {
  const FormateurHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => const SectionScaffold(
        pages: [
          _TrainerDashboard(),
          TrainerSessionsScreen(),
          AdsScreen(),
        ],
      );
}

class _TrainerDashboard extends StatefulWidget {
  const _TrainerDashboard();

  @override
  State<_TrainerDashboard> createState() => _TrainerDashboardState();
}

class _TrainerDashboardState extends State<_TrainerDashboard> {
  final ParticipantRepository _participants = ParticipantRepository();
  final FormationParticipantRepository _enrollments =
      FormationParticipantRepository();
  final PaymentRepository _payments = PaymentRepository();
  final SettingsRepository _settings = SettingsRepository();

  int _pendingEnrollments = 0;
  int _pendingMembers = 0;

  @override
  void initState() {
    super.initState();
    // Relit les chiffres à chaque retour d'une page.
    ShellNav.instance.addListener(_loadStats);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadStats();
    });
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_loadStats);
    super.dispose();
  }

  /// Affiche d'abord la copie locale, puis les nouveautés du serveur.
  Future<void> _loadStats() async {
    unawaited(refreshLibraryFact(UserRole.formateur));
    await _readStats();
    if (await TrainingSync.instance.pull() && mounted) await _readStats();
  }

  Future<void> _readStats() async {
    try {
      final appState = context.read<AppState>();
      List participants;
      ({double paid, double total}) totals;
      var pendingEnrollments = 0;

      if (appState.isAdmin) {
        participants = await _participants.all();
        totals = await _payments.totals();
      } else {
        final code = await _settings.currentFormateurCode();
        if (code == null || code.trim().isEmpty) {
          participants = const [];
          totals = (paid: 0.0, total: 0.0);
        } else {
          participants = await _participants.allForFormateurCode(code);
          totals = await _payments.totalsForFormateurCode(code);
          pendingEnrollments =
              await _enrollments.pendingCountForFormateur(code);
        }
      }

      var pendingMembers = _pendingMembers;
      try {
        final links = await SharingService.instance?.myMembers() ?? const [];
        pendingMembers = links
            .where((link) => link.status == TrainerLinkStatus.pending)
            .length;
      } on AccountException {
        // Hors ligne : les autres informations s'affichent quand même.
      }

      if (!mounted) return;
      setState(() {
        _pendingEnrollments = pendingEnrollments;
        _pendingMembers = pendingMembers;
      });
      final n = participants.length;
      final admitted = participants.where((p) => p.admitted).length;
      ShellNav.instance.facts.value = {
        ...ShellNav.instance.facts.value,
        'formations': MenuFact(pending: pendingEnrollments),
        'membres': MenuFact(pending: pendingMembers),
        if (n > 0)
          'participants':
              MenuFact(text: '$n inscrit${n > 1 ? 's' : ''} à vos sessions'),
        if (totals.paid > 0)
          'paiements':
              MenuFact(text: '${totals.paid.toStringAsFixed(0)} F encaissés'),
        if (admitted > 0)
          'admis': MenuFact(text: '$admitted reçu${admitted > 1 ? 's' : ''}'),
      };
    } catch (error, stackTrace) {
      logRecoverableError('formateur_home_screen', error, stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = context.watch<AppState>().formateurName;
    return SkyPage(
      title: name.isEmpty ? 'Bonjour' : 'Bonjour $name',
      trailing: (_) => _note(),
      child: RefreshIndicator(
        onRefresh: _loadStats,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            PageBody(
              maxWidth: 1240,
              child: Padding(
                padding: EdgeInsets.all(20),
                child: MenuCards(role: UserRole.formateur),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Ce qui attend d'abord une réponse.
  Widget _note() {
    final total = _pendingEnrollments + _pendingMembers;
    if (total == 0) return const SkyNote('Aucune demande en attente');
    return SkyNote('$total demande${total > 1 ? 's' : ''} à traiter',
        onTap: _pendingMembers > 0
            ? () => openMenu(UserRole.formateur, 'membres')
            : _openPending);
  }

  Future<void> _openPending() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const TrainerSessionsScreen(openFirstPending: true),
      ),
    );
    if (mounted) await _loadStats();
  }
}
