import 'package:flutter/material.dart';

import '../config/features.dart';
import '../data/account_service.dart';
import '../data/repositories/premium_repository.dart';
import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/premium_payment_info.dart';

/// Offres Premium et demandes à valider.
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
    try {
      await _repo.refresh();
      pending = await _repo.pendingRequests();
      if (AccountService.instance != null) {
        open = await _repo.paymentsOpen();
        info = await _repo.paymentInfo();
        payments = await _repo.payments();
      }
    } catch (e) {
      error = '$e';
    }
    final plans = await _repo.plans(activeOnly: false);
    if (!mounted) return;
    setState(() {
      _plans = plans;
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

  Future<void> _create() async {
    final plan = await showDialog<_NewPlan>(
        context: context, builder: (_) => const _PlanDialog());
    if (plan == null) return;
    await _run(() => _repo.createPlan(
        name: plan.name,
        durationDays: plan.days,
        price: plan.price,
        benefits: plan.benefits));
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
        title: Text(approved ? 'Activer le Premium' : 'Refuser la demande'),
        content: Text(approved
            ? '${request.userName} aura accès à « ${request.planName} ». '
                '${request.price == null ? '' : 'Montant attendu : ${request.price!.toStringAsFixed(0)} F. '}'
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
      '${payment.amount} F',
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
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _busy ? null : _create,
            icon: const Icon(Icons.add),
            label: const Text('Nouvelle offre')),
        body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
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
                            request.planName,
                            if (request.price != null)
                              '${request.price!.toStringAsFixed(0)} F',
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
                              'Aucun numéro. Le candidat ne sait pas encore où '
                              'payer.',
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
                      _heading('Offres'),
                      const SizedBox(height: 8),
                      if (_plans.isEmpty)
                        Text('Aucune offre.',
                            style: TextStyle(color: AppTheme.muted)),
                      for (final plan in _plans)
                        Card(
                            child: SwitchListTile(
                          title: Text(plan.name),
                          subtitle: Text([
                            '${plan.durationDays} jours',
                            '${plan.price.toStringAsFixed(0)} F',
                            plan.active ? 'Proposée' : 'Retirée',
                          ].join(' · ')),
                          value: plan.active,
                          onChanged: _busy
                              ? null
                              : (active) => _run(() =>
                                  _repo.setPlanActive(plan.id, active: active)),
                        )),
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
}

typedef _NewPlan = ({String name, int days, double price, String? benefits});

class _PlanDialog extends StatefulWidget {
  const _PlanDialog();

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _name = TextEditingController();
  final _days = TextEditingController(text: '30');
  final _price = TextEditingController();
  final _benefits = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final field in [_name, _days, _price, _benefits]) {
      field.dispose();
    }
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final days = int.tryParse(_days.text.trim());
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'\s'), ''));
    // Un prix mal lu ne doit jamais devenir une offre gratuite.
    if (name.isEmpty ||
        days == null ||
        days < 1 ||
        days > 3650 ||
        price == null ||
        price < 0) {
      setState(() => _error = 'Indiquez un nom, une durée de 1 à 3650 jours et '
          'un prix en francs, sans décimales.');
      return;
    }
    final benefits = _benefits.text.trim();
    Navigator.pop<_NewPlan>(context, (
      name: name,
      days: days,
      price: price.toDouble(),
      benefits: benefits.isEmpty ? null : benefits
    ));
  }

  Widget _field(TextEditingController controller, String label,
          {bool number = false, int? max}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          maxLength: max,
          keyboardType: number ? TextInputType.number : null,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Offre Premium'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _field(_name, 'Nom', max: 80),
            _field(_days, 'Durée en jours', number: true),
            _field(_price, 'Prix en FCFA', number: true),
            _field(_benefits, 'Avantages (facultatif)', max: 500),
            if (_error != null)
              Text(_error!, style: TextStyle(color: AppTheme.danger)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(onPressed: _save, child: const Text('Créer')),
        ],
      );
}
