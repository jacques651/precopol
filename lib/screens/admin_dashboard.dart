import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/site.dart';
import '../data/account_service.dart';
import '../data/admin_overview.dart';
import '../models/admin_dashboard.dart';
import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/card_rows.dart';
import '../widgets/content_publish_card.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/exam_date.dart';
import '../widgets/horizon.dart';
import '../widgets/menu_cards.dart';
import '../widgets/page_body.dart';
import '../widgets/pill_tabs.dart';
import '../widgets/theme_mode_button.dart';
import 'premium_hub_screen.dart';

/// Accueil de l'administrateur : les chiffres, ce qui l'attend, l'évolution et
/// l'activité. Au départ, les réglages à faire prennent la place des courbes.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, required this.onLogout, this.load});

  final VoidCallback onLogout;

  /// Remplace la lecture sur le serveur, dans les tests.
  final Future<AdminOverview> Function()? load;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  AdminOverview _overview = const AdminOverview();
  bool _loading = true;
  bool _revenue = false;
  int _request = 0;
  late bool _home = _atHome;

  static bool get _atHome =>
      ShellNav.instance.tab == 0 && ShellNav.instance.openItem == null;

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(_onNavigation);
    _load();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_onNavigation);
    super.dispose();
  }

  /// Relit tout au retour d'une autre page, où une demande a pu être traitée.
  void _onNavigation() {
    final home = _atHome;
    if (home && !_home) _load();
    _home = home;
  }

  Future<void> _load() async {
    final service = AccountService.instance;
    final load = widget.load ??
        (service == null ? null : () => AdminOverview.load(service));
    if (load == null) return;
    final request = ++_request;
    setState(() => _loading = true);
    final overview = await load();
    if (!mounted || request != _request) return;
    setState(() {
      _overview = overview;
      _loading = false;
    });
    MenuFact pending(AdminTask task) =>
        MenuFact(pending: overview.tasks[task] ?? 0);
    ShellNav.instance.facts.value = {
      ...ShellNav.instance.facts.value,
      'demandes': pending(AdminTask.trainerRequests),
      'annonces': pending(AdminTask.ads),
      'signalements': pending(AdminTask.reports),
      'offres': MenuFact(
          pending: (overview.tasks[AdminTask.subscriptions] ?? 0) +
              (overview.tasks[AdminTask.questions] ?? 0)),
    };
  }

  // ------------------------------------------------------------- Ouvertures

  void _open(String id) => openMenu(UserRole.admin, id);

  void _openPremium(int tab) {
    PremiumHubScreen.tab.value = tab;
    _open('offres');
  }

  void _openTask(AdminTask task) => switch (task) {
        AdminTask.trainerRequests => _open('demandes'),
        AdminTask.subscriptions => _openPremium(PremiumHubScreen.subscriptions),
        AdminTask.questions => _openPremium(PremiumHubScreen.questions),
        AdminTask.proposals => _open('mediatheque'),
        AdminTask.ads => _open('annonces'),
        AdminTask.reports => _open('signalements'),
      };

  Future<void> _openStep(SetupStep step) async {
    switch (step) {
      case SetupStep.plans || SetupStep.payment:
        _openPremium(PremiumHubScreen.subscriptions);
      case SetupStep.premium:
        _openPremium(PremiumHubScreen.contents);
      case SetupStep.share:
        final address = siteAddress();
        await Clipboard.setData(ClipboardData(text: address));
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Adresse copiée : $address')));
    }
  }

  // -------------------------------------------------------------- Affichage

  /// Sans candidat, une courbe serait vide : les réglages la remplacent.
  bool get _starting =>
      (_overview.figures?.candidates ?? 1) == 0 && _overview.setup.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppShell.breakpoint;
    final gap = SizedBox(height: wide ? 12 : 14);
    return SkyPage(
      title: 'Tableau de bord',
      compact: true,
      actions: [
        const ThemeModeButton(),
        IconButton(
          tooltip: 'Quitter',
          onPressed: widget.onLogout,
          icon: const Icon(Icons.logout),
        ),
      ],
      trailing: (_) => SkyNote(_summary),
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            PageBody(
              maxWidth: 1240,
              child: Padding(
                padding: wide
                    ? const EdgeInsets.fromLTRB(20, 12, 20, 12)
                    : const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _figures(),
                    gap,
                    _panels(),
                    gap,
                    _quickActions(),
                    if (!wide) ...[
                      const SizedBox(height: 20),
                      const MenuTiles(role: UserRole.admin, title: 'Gérer'),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _summary {
    final n = _overview.waiting;
    if (n > 0) return '$n élément${n > 1 ? 's' : ''} à traiter';
    if (_loading && _overview.tasks.isEmpty) return 'Lecture en cours…';
    // Un nombre inconnu peut cacher une demande.
    return _overview.tasks.length == AdminTask.values.length
        ? 'Rien à traiter'
        : 'Chiffres incomplets';
  }

  Widget _figures() {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final figures = _overview.figures;
    final month = monthName(DateTime.now().toUtc());
    String? value(int Function(AdminDashboard figures) read) =>
        figures == null ? null : grouped(read(figures));
    String detail(String Function(AdminDashboard figures) text) =>
        figures != null
            ? text(figures)
            : _loading
                ? 'Lecture en cours…'
                : 'Pas encore disponible';
    final cards = [
      FigureCard(
        icon: Icons.people_outline,
        label: 'Candidats',
        value: value((f) => f.candidates),
        detail: detail((f) => f.candidatesWeek > 0
            ? '+ ${grouped(f.candidatesWeek)} cette semaine'
            : f.candidates == 0
                ? 'Aucun inscrit'
                : 'Aucun nouveau cette semaine'),
        good: (figures?.candidatesWeek ?? 0) > 0,
        onTap: () => _open('candidats'),
      ),
      FigureCard(
        icon: Icons.school_outlined,
        label: 'Formateurs',
        value: value((f) => f.trainers),
        detail: detail((f) => f.trainersMonth > 0
            ? '+ ${grouped(f.trainersMonth)} ce mois'
            : f.trainers == 0
                ? 'Aucun validé'
                : 'Aucun nouveau ce mois'),
        good: (figures?.trainersMonth ?? 0) > 0,
        onTap: () => _open('formateurs'),
      ),
      FigureCard(
        icon: Icons.workspace_premium_outlined,
        label: 'Abonnés Premium',
        value: value((f) => f.subscribers),
        detail: detail((f) => switch (f.subscribersEnding) {
              0 => f.subscribers == 0
                  ? 'Aucun pour le moment'
                  : 'Aucune fin sous 7 jours',
              1 => '1 se termine sous 7 jours',
              final n =>
                '$n se terminent ${phone ? 'bientôt' : 'sous 7 jours'}',
            }),
        onTap: () => _openPremium(PremiumHubScreen.subscriptions),
      ),
      FigureCard(
        icon: Icons.payments_outlined,
        label:
            'Recettes ${'aeiouyéèêàâîïôûh'.contains(month[0]) ? 'd\'' : 'de '}$month',
        value:
            figures == null ? null : '${grouped(figures.revenueMonth)}\u00a0F',
        detail: detail((f) => f.revenueMonth == 0
            ? 'Aucun abonnement validé'
            : 'Abonnements validés'),
        onTap: () => _openPremium(PremiumHubScreen.subscriptions),
      ),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 760
          ? 4
          : constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                  250
              ? 1
              : 2;
      return CardRows(
          columns: columns, gap: columns == 4 ? 14 : 10, children: cards);
    });
  }

  Widget _panels() => LayoutBuilder(builder: (context, constraints) {
        final tasks = _tasks();
        final others = _starting
            ? [(flex: 23, child: _setup())]
            : _overview.figures == null
                ? [(flex: 23, child: _unavailable())]
                : [
                    (flex: 13, child: _evolution()),
                    (flex: 10, child: _activity()),
                  ];
        if (constraints.maxWidth < 920) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tasks,
              for (final panel in others) ...[
                const SizedBox(height: 14),
                panel.child,
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 10, child: tasks),
              for (final panel in others) ...[
                const SizedBox(width: 14),
                Expanded(flex: panel.flex, child: panel.child),
              ],
            ],
          ),
        );
      });

  Widget _tasks() => DashPanel(
        title: 'À traiter',
        children: [
          for (final task in AdminTask.values)
            TaskRow(
              first: task.index == 0,
              icon: switch (task) {
                AdminTask.trainerRequests => Icons.fact_check_outlined,
                AdminTask.subscriptions => Icons.workspace_premium_outlined,
                AdminTask.questions => Icons.forum_outlined,
                AdminTask.proposals => Icons.upload_file_outlined,
                AdminTask.ads => Icons.campaign_outlined,
                AdminTask.reports => Icons.flag_outlined,
              },
              label: switch (task) {
                AdminTask.trainerRequests => 'Demandes de formateur',
                AdminTask.subscriptions => 'Abonnements à valider',
                AdminTask.questions => 'Questions sans réponse',
                AdminTask.proposals => 'Fichiers proposés',
                AdminTask.ads => 'Annonces à relire',
                AdminTask.reports => 'Messages signalés',
              },
              count: _overview.tasks[task],
              onTap: () => _openTask(task),
            ),
        ],
      );

  Widget _evolution() {
    final weeks = _overview.figures!.weeks;
    return DashPanel(
      title: 'Évolution',
      trailing: PillTabs(
        dense: true,
        labels: const ['Inscrits', 'Recettes'],
        index: _revenue ? 1 : 0,
        onSelected: (i) => setState(() => _revenue = i == 1),
      ),
      children: [
        Text(
            _revenue
                ? 'Abonnements validés, en francs CFA par semaine'
                : 'Nouveaux inscrits, semaine par semaine',
            style: TextStyle(
                fontSize: 12.5, letterSpacing: 0, color: AppTheme.muted)),
        const SizedBox(height: 6),
        WeekBars(
          height: 190,
          bars: [
            for (final (i, week) in weeks.indexed)
              (
                label: i == 0 || week.start.month != weeks[i - 1].start.month
                    ? shortDate(week.start)
                    : '${week.start.day}',
                value: _revenue ? week.revenue : week.signups,
                hint: 'Semaine du ${dayAndMonth(week.start)} : '
                    '${_revenue ? '${grouped(week.revenue)} F CFA' : '${grouped(week.signups)} inscrit${week.signups > 1 ? 's' : ''}'}',
              ),
          ],
        ),
      ],
    );
  }

  Widget _activity() {
    final events = _overview.figures!.activity;
    return DashPanel(
      title: 'Activité récente',
      children: [
        if (events.isEmpty)
          Text('Rien pour le moment.', style: TextStyle(color: AppTheme.muted)),
        for (final (i, event) in events.take(5).indexed)
          EventRow(
            first: i == 0,
            icon: switch (event.kind) {
              'trainer_request' => Icons.school_outlined,
              'premium_request' => Icons.workspace_premium_outlined,
              'premium_validated' => Icons.payments_outlined,
              'question' => Icons.forum_outlined,
              'library_proposal' => Icons.upload_file_outlined,
              _ => Icons.person_add_alt,
            },
            text: switch (event.kind) {
              'signup' => '${event.name} a créé son compte',
              'trainer_request' => '${event.name} demande à devenir formateur',
              'premium_request' =>
                '${event.name} demande la formule ${event.detail}',
              'premium_validated' => 'Abonnement de ${event.name} validé',
              'question' => 'Nouvelle question de ${event.name}',
              'library_proposal' => '${event.name} propose « ${event.detail} »',
              _ => event.name,
            },
            when: momentAgo(event.at),
            onTap: () => switch (event.kind) {
              'trainer_request' => _openTask(AdminTask.trainerRequests),
              'premium_request' ||
              'premium_validated' =>
                _openTask(AdminTask.subscriptions),
              'question' => _openTask(AdminTask.questions),
              'library_proposal' => _openTask(AdminTask.proposals),
              _ => _open('candidats'),
            },
          ),
      ],
    );
  }

  Widget _unavailable() => DashPanel(
        title: 'Évolution et activité',
        children: [
          const SizedBox(height: 4),
          Text(
              _loading
                  ? 'Lecture en cours…'
                  : _overview.error ?? 'Ces chiffres ne sont pas disponibles.',
              style: TextStyle(color: AppTheme.muted)),
          if (!_loading) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: QuickAction(
                  icon: Icons.refresh, label: 'Réessayer', onPressed: _load),
            ),
          ],
        ],
      );

  Widget _setup() => DashPanel(
        title: 'Pour bien démarrer',
        trailing: Text('${_overview.setupDone} sur ${SetupStep.values.length}',
            style: TextStyle(
                fontSize: 12.5, letterSpacing: 0, color: AppTheme.muted)),
        children: _steps(_openStep),
      );

  List<Widget> _steps(void Function(SetupStep step) open) {
    final next = SetupStep.values
        .where((step) => _overview.setup[step] == false)
        .firstOrNull;
    return [
      for (final step in SetupStep.values)
        StepRow(
          number: step.index + 1,
          done: _overview.setup[step] ?? false,
          next: step == next,
          title: switch (step) {
            SetupStep.plans => 'Créez vos tarifs Premium',
            SetupStep.payment => 'Indiquez où les abonnés vous paient',
            SetupStep.premium => 'Choisissez les contenus réservés',
            SetupStep.share => 'Faites connaître la plateforme',
          },
          detail: switch (step) {
            SetupStep.plans => 'Jour, semaine, mois ou année',
            SetupStep.payment =>
              'Vos numéros, visibles au moment de la demande',
            SetupStep.premium => 'Le reste est gratuit pour tous',
            SetupStep.share =>
              'Copiez l\'adresse du site pour vos candidats et formateurs',
          },
          action: switch (step) {
            SetupStep.plans => 'Créer',
            SetupStep.payment => 'Indiquer',
            SetupStep.premium => 'Choisir',
            SetupStep.share => 'Copier',
          },
          onTap: () => open(step),
        ),
    ];
  }

  /// Les candidats sont déjà là, mais des réglages manquent encore.
  Future<void> _showSetup() async {
    final step = await showDialog<SetupStep>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pour bien démarrer'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _steps((step) => Navigator.pop(context, step)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
    if (step != null && mounted) await _openStep(step);
  }

  Widget _quickActions() {
    final left = SetupStep.values.length - _overview.setupDone;
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        QuickAction(
            icon: Icons.add,
            label: 'Publier une annonce',
            onPressed: () => _open('annonces')),
        QuickAction(
            icon: Icons.upload_file_outlined,
            label: 'Ajouter un document',
            onPressed: () => _open('mediatheque')),
        QuickAction(
            icon: Icons.sell_outlined,
            label: 'Gérer les tarifs',
            onPressed: () => _openPremium(PremiumHubScreen.subscriptions)),
        if (!_starting && _overview.setupKnown && left > 0)
          QuickAction(
              icon: Icons.checklist,
              label: 'Réglages à faire · $left',
              onPressed: _showSetup),
        const ContentPublishCard(compact: true),
      ],
    );
  }
}
