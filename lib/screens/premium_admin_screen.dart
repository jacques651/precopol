import 'package:flutter/material.dart';

import '../config/features.dart';
import '../data/account_service.dart';
import '../data/repositories/premium_repository.dart';
import '../models/tariff.dart';
import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/premium_payment_info.dart';
import '../widgets/study_widgets.dart';
import '../widgets/tariff_dialog.dart';

/// Formules des candidats et des formateurs, et demandes à valider.
class PremiumAdminScreen extends StatefulWidget {
  const PremiumAdminScreen({super.key, this.embedded = false});

  /// Affiché dans l'onglet d'une page qui a déjà son titre.
  final bool embedded;

  @override
  State<PremiumAdminScreen> createState() => _PremiumAdminScreenState();
}

class _PremiumAdminScreenState extends State<PremiumAdminScreen> {
  final _repo = PremiumRepository();
  List<PremiumPlan> _plans = const [];
  List<PremiumPlan> _trainerPlans = const [];

  /// Jours d'essai d'un formateur. Null sans serveur ou hors ligne.
  int? _trialDays;
  List<PremiumRequest> _pending = const [];
  List<PremiumPayment> _payments = const [];

  /// Null sans serveur ou hors ligne.
  bool? _paymentsOpen;
  PremiumPaymentInfo? _info;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? error;
    var pending = _pending;
    var payments = _payments;
    var open = _paymentsOpen;
    var info = _info;
    var trial = _trialDays;
    try {
      await _repo.refresh();
      pending = await _repo.pendingRequests();
      if (AccountService.instance != null) {
        open = await _repo.paymentsOpen();
        info = await _repo.paymentInfo();
        trial = await AccountService.instance!.trainerTrialDays();
        payments = await _repo.payments();
      }
    } catch (e) {
      error = '$e';
    }
    final plans = await _repo.plans(activeOnly: false);
    final trainerPlans =
        await _repo.plans(activeOnly: false, audience: PlanAudience.trainer);
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _trainerPlans = trainerPlans;
      _trialDays = trial;
      _pending = pending;
      _payments = payments;
      _paymentsOpen = open;
      _info = info;
      _error = error;
      _loading = false;
    });
  }

  /// Une action à la fois : un double appui ne valide pas deux fois.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
    if (mounted) await _load();
    if (mounted) setState(() => _busy = false);
  }

  static const _kept = 'Les abonnements en cours et les demandes déjà envoyées '
      'gardent leur prix et leur durée.';

  Future<void> _create(PlanAudience audience) async {
    final first = audience == PlanAudience.trainer &&
        !_trainerPlans.any((plan) => plan.active);
    final tariff = await editTariff(context,
        title: audience == PlanAudience.trainer
            ? 'Formule pour les formateurs'
            : 'Formule pour les candidats',
        note: first
            ? 'Dès cette première formule, chaque formateur a '
                '${_days(_trialDays ?? 0)} d\'essai, puis doit payer pour '
                'créer et publier.'
            : null);
    if (tariff != null) {
      await _run(() => _repo.createPlan(tariff, audience: audience));
    }
  }

  Future<void> _edit(PremiumPlan plan) async {
    final tariff = await editTariff(context,
        title: 'Modifier la formule', initial: plan.tariff, note: _kept);
    if (tariff != null) await _run(() => _repo.updatePlan(plan, tariff));
  }

  Future<void> _delete(PremiumPlan plan) async {
    final sure = await confirmTariffDelete(
        context, plan.name, 'Elle ne sera plus proposée. $_kept');
    if (sure) await _run(() => _repo.deletePlan(plan.id));
  }

  static String _days(int days) => days > 1 ? '$days jours' : '$days jour';

  Future<void> _editTrial() async {
    final days = await showDialog<int>(
        context: context, builder: (_) => _TrialDialog(days: _trialDays!));
    if (days != null) {
      await _run(() => AccountService.instance!.saveTrainerTrialDays(days));
    }
  }

  Future<void> _editInfo() async {
    final info = await showDialog<PremiumPaymentInfo>(
        context: context, builder: (_) => PremiumPaymentDialog(info: _info!));
    if (info != null) await _run(() => _repo.savePaymentInfo(info));
  }

  Future<void> _review(PremiumRequest request, bool approved) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(!approved
            ? 'Refuser la demande'
            : request.audience == PlanAudience.trainer
                ? 'Activer l\'abonnement'
                : 'Activer le Premium'),
        content: Text(approved
            ? '${request.userName} aura accès à « ${request.planName} ». '
                '${request.price == null ? '' : 'Montant attendu : ${francs(request.price!)}. '}'
                '${request.reference.isEmpty ? '' : 'Référence notée : ${request.reference}. '}'
                'Validez seulement après avoir vu l\'argent sur votre téléphone.'
            : 'La demande de ${request.userName} sera refusée.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(approved ? 'Activer' : 'Refuser')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() => _repo.review(id: request.id, approved: approved));
  }

  static String _paymentLine(PremiumPayment payment) {
    final day = payment.createdAt;
    String two(int value) => value.toString().padLeft(2, '0');
    return [
      payment.planName,
      francs(payment.amount),
      '${two(day.day)}/${two(day.month)}/${day.year}',
      switch (payment.status) {
        PaymentStatus.paid => 'Reçu',
        PaymentStatus.failed => 'Annulé',
        PaymentStatus.pending => 'En cours',
      },
      if (payment.test) 'Essai',
    ].join(' · ');
  }

  Text _heading(String text) => Text(text,
      style: TextStyle(
          fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.primary));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: widget.embedded ? null : AppBar(title: const Text('Premium')),
        body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(_error!,
                              style: TextStyle(color: AppTheme.danger)),
                        ),
                      _heading('Demandes en attente'),
                      const SizedBox(height: 8),
                      if (_pending.isEmpty)
                        Text('Aucune demande.',
                            style: TextStyle(color: AppTheme.muted)),
                      for (final request in _pending)
                        Card(
                            child: ListTile(
                          title: Text(request.userName),
                          subtitle: Text([
                            if (request.audience == PlanAudience.trainer)
                              'Formateur',
                            request.planName,
                            if (request.price != null) francs(request.price!),
                            request.reference.isEmpty
                                ? 'Sans référence'
                                : 'Référence ${request.reference}',
                          ].join(' · ')),
                          trailing: Wrap(children: [
                            IconButton(
                                tooltip: 'Refuser',
                                onPressed: _busy
                                    ? null
                                    : () => _review(request, false),
                                icon:
                                    Icon(Icons.close, color: AppTheme.danger)),
                            IconButton(
                                tooltip: 'Activer',
                                onPressed:
                                    _busy ? null : () => _review(request, true),
                                icon:
                                    Icon(Icons.check, color: AppTheme.success)),
                          ]),
                        )),
                      if (_info != null) ...[
                        const SizedBox(height: 16),
                        _heading('Vos numéros de paiement'),
                        const SizedBox(height: 8),
                        if (_info!.isEmpty)
                          Text(
                              'Aucun numéro. Les candidats et les formateurs ne '
                              'savent pas encore où payer.',
                              style: TextStyle(color: AppTheme.danger))
                        else
                          PremiumPaymentCard(info: _info!),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                              onPressed: _busy ? null : _editInfo,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Modifier')),
                        ),
                      ],
                      const SizedBox(height: 16),
                      _plansCard(
                          PlanAudience.candidate,
                          'Formules Premium des candidats',
                          'Le candidat choisit la formule qui lui convient.',
                          _plans),
                      if (AccountService.instance != null) ...[
                        const SizedBox(height: 14),
                        _plansCard(
                            PlanAudience.trainer,
                            'Formules des formateurs',
                            _trainerPlans.any((plan) => plan.active)
                                ? 'Après l\'essai gratuit, un formateur paie '
                                    'pour créer et publier. Ses données sont '
                                    'toujours gardées.'
                                : 'Sans formule proposée, leur espace reste '
                                    'gratuit.',
                            _trainerPlans),
                      ],
                      if (kOnlinePayment && _paymentsOpen != null) ...[
                        const SizedBox(height: 16),
                        _heading('Paiement en ligne'),
                        const SizedBox(height: 8),
                        Card(
                            child: SwitchListTile(
                          title: const Text('Orange Money et Moov Money'),
                          subtitle: const Text(
                              'Mode d\'essai · aucun argent réel. Un paiement '
                              'd\'essai réussi active le Premium.'),
                          value: _paymentsOpen!,
                          onChanged: _busy
                              ? null
                              : (open) => _run(() => AccountService.instance!
                                  .savePaymentsOpen(open)),
                        )),
                        for (final payment in _payments)
                          Card(
                              child: ListTile(
                            title: Text(payment.userName),
                            subtitle: Text(_paymentLine(payment)),
                          )),
                      ],
                    ],
                  ),
                ),
        ),
      );

  Widget _plansCard(PlanAudience audience, String title, String note,
          List<PremiumPlan> plans) =>
      StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardTitle(title),
            const SizedBox(height: 4),
            Text(note, style: TextStyle(color: AppTheme.muted, height: 1.4)),
            if (audience == PlanAudience.trainer && _trialDays != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    onPressed: _busy ? null : _editTrial,
                    icon: const Icon(Icons.hourglass_bottom_outlined, size: 18),
                    label: Text('Essai gratuit : ${_days(_trialDays!)}')),
              ),
            const SizedBox(height: 6),
            if (plans.isEmpty)
              Text('Aucune formule.', style: TextStyle(color: AppTheme.muted)),
            for (final plan in plans)
              TariffRow(
                tariff: plan.tariff,
                status: plan.active ? null : 'Masquée',
                leading: Tooltip(
                  message: plan.active ? 'Masquer' : 'Proposer',
                  child: Switch(
                      value: plan.active,
                      onChanged: _busy
                          ? null
                          : (active) => _run(() =>
                              _repo.setPlanActive(plan.id, active: active))),
                ),
                onEdit: _busy ? null : () => _edit(plan),
                onDelete: _busy ? null : () => _delete(plan),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _busy ? null : () => _create(audience),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Nouvelle formule')),
            ),
          ],
        ),
      );
}

/// Durée de l'essai offert à un formateur après sa validation.
class _TrialDialog extends StatefulWidget {
  const _TrialDialog({required this.days});

  final int days;

  @override
  State<_TrialDialog> createState() => _TrialDialogState();
}

class _TrialDialogState extends State<_TrialDialog> {
  late final _days = TextEditingController(text: '${widget.days}');
  String? _error;

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  void _save() {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 365) {
      setState(() => _error = 'Indiquez un nombre de 0 à 365.');
      return;
    }
    Navigator.pop(context, days);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Essai gratuit des formateurs'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('L\'essai commence quand vous validez le formateur. Un '
                'changement vaut aussi pour les essais en cours.'),
            const SizedBox(height: 12),
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: 'Nombre de jours', errorText: _error),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(onPressed: _save, child: const Text('Enregistrer')),
        ],
      );
}
