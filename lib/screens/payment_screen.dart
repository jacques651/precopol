import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/account_service.dart';
import '../data/repositories/premium_repository.dart';
import '../models/tariff.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

Future<bool> _openPage(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Paiement d'une offre Premium sur la page du prestataire.
///
/// Seul le serveur dit si le paiement est reçu. Renvoie `true` à la fermeture
/// quand le Premium est activé.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.plan, this.open = _openPage});

  final PremiumPlan plan;

  /// Remplacé dans les tests.
  final Future<bool> Function(Uri url) open;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen>
    with WidgetsBindingObserver {
  final _repo = PremiumRepository();
  PaymentPage? _page;
  bool _busy = true;
  bool _opened = false;
  bool _paid = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour depuis la page de paiement.
    if (state == AppLifecycleState.resumed && _opened && !_paid) _check();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _page = null;
      _message = null;
    });
    try {
      _page = await AccountService.instance!.startPayment(widget.plan.id);
    } on AccountException catch (error) {
      _message = error.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open() async {
    // Ouvert directement par l'appui : un navigateur bloque sinon la page.
    final opened = await widget.open(_page!.url).catchError((_) => false);
    if (!mounted) return;
    setState(() {
      _opened = _opened || opened;
      _message = opened ? null : 'La page de paiement ne s\'est pas ouverte.';
    });
  }

  Future<void> _check() async {
    final page = _page;
    if (page == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final status = await _repo.checkPayment(page.id);
      _paid = status == PaymentStatus.paid;
      if (status == PaymentStatus.failed) {
        _page = null;
        _opened = false;
        _message = 'Le paiement a été annulé ou refusé. Rien n\'est activé.';
      } else if (!_paid) {
        _message = 'Paiement pas encore reçu. Si vous venez de payer, '
            'patientez un instant puis vérifiez à nouveau.';
      }
    } on AccountException catch (error) {
      _message = error.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _actions() {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (_paid) {
      return FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Continuer'));
    }
    if (_page == null) {
      return OutlinedButton.icon(
          onPressed: _start,
          icon: const Icon(Icons.refresh),
          label: const Text('Réessayer'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
          onPressed: _open,
          icon: const Icon(Icons.open_in_new),
          label: const Text('Ouvrir la page de paiement')),
      if (_opened) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: _check,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('J\'ai payé, vérifier')),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return Scaffold(
      appBar: AppBar(title: const Text('Paiement')),
      body: PageBody.narrow(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(plan.name,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                        '${_page?.amount ?? plan.price.toStringAsFixed(0)} F · '
                        '${periodLabel(plan.durationDays)}',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary)),
                    const SizedBox(height: 10),
                    Text(
                        'Orange Money ou Moov Money, sur la page de notre '
                        'prestataire PayDunya. PRECO-POL ne vous demande jamais '
                        'votre code secret.',
                        style: TextStyle(color: AppTheme.muted)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('Mode d\'essai : aucun argent réel n\'est demandé.',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.warning)),
            const SizedBox(height: 16),
            if (_paid)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text('Paiement reçu. Votre Premium est actif.',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppTheme.success)),
              ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(_message!),
              ),
            _actions(),
          ],
        ),
      ),
    );
  }
}
