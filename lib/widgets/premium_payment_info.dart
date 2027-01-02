import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';

/// Où payer le Premium et, si une demande attend, la référence du paiement.
class PremiumPaymentCard extends StatefulWidget {
  const PremiumPaymentCard({super.key, required this.info, this.onReference});

  final PremiumPaymentInfo info;

  /// Null quand aucune demande n'attend.
  final Future<void> Function(String reference)? onReference;

  @override
  State<PremiumPaymentCard> createState() => _PremiumPaymentCardState();
}

class _PremiumPaymentCardState extends State<PremiumPaymentCard> {
  final _reference = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() => _busy = true);
    var message = 'Référence envoyée à l\'administrateur.';
    try {
      await widget.onReference!(_reference.text);
    } on AccountException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Comment payer',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              if (widget.info.instructions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(widget.info.instructions),
              ],
              for (final method in widget.info.methods)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading:
                      Icon(Icons.payments_outlined, color: AppTheme.accent),
                  title: SelectableText([
                    method.name,
                    if (method.number.isNotEmpty) method.number,
                  ].join(' · ')),
                  subtitle: method.holder.isEmpty
                      ? null
                      : Text('Au nom de ${method.holder}'),
                ),
              if (widget.onReference != null) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _reference,
                  maxLength: PremiumPaymentInfo.maxReference,
                  decoration: const InputDecoration(
                      labelText: 'Référence reçue après le paiement'),
                ),
                OutlinedButton(
                    onPressed: _busy ? null : _send,
                    child: const Text('Envoyer la référence')),
              ],
            ],
          ),
        ),
      );
}

/// Numéros saisis par l'administrateur, un par moyen de paiement.
class PremiumPaymentDialog extends StatefulWidget {
  const PremiumPaymentDialog({super.key, required this.info});

  final PremiumPaymentInfo info;

  @override
  State<PremiumPaymentDialog> createState() => _PremiumPaymentDialogState();
}

typedef _Row = ({
  TextEditingController name,
  TextEditingController number,
  TextEditingController holder
});

class _PremiumPaymentDialogState extends State<PremiumPaymentDialog> {
  late final _instructions =
      TextEditingController(text: widget.info.instructions);
  late final List<_Row> _rows = [
    for (final method in widget.info.methods) _row(method),
    if (widget.info.methods.isEmpty)
      _row(const PaymentMethod(name: 'Orange Money')),
  ];
  String? _error;

  static _Row _row(PaymentMethod method) => (
        name: TextEditingController(text: method.name),
        number: TextEditingController(text: method.number),
        holder: TextEditingController(text: method.holder),
      );

  @override
  void dispose() {
    _instructions.dispose();
    for (final row in _rows) {
      row.name.dispose();
      row.number.dispose();
      row.holder.dispose();
    }
    super.dispose();
  }

  void _save() {
    final methods = [
      for (final row in _rows)
        // Une ligne sans numéro est une ligne laissée vide.
        if (row.number.text.trim().isNotEmpty)
          PaymentMethod(
              name: row.name.text,
              number: row.number.text,
              holder: row.holder.text),
    ];
    final problem = TrainerTerms(methods: methods).problem;
    if (problem != null) return setState(() => _error = problem);
    Navigator.pop(context,
        PremiumPaymentInfo(instructions: _instructions.text, methods: methods));
  }

  Widget _field(TextEditingController controller, String label, int max,
          {bool phone = false, int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          maxLength: max,
          maxLines: lines,
          keyboardType: phone ? TextInputType.phone : null,
          decoration: InputDecoration(labelText: label, counterText: ''),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Vos numéros de paiement'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _field(_instructions, 'Explications (facultatif)',
                PremiumPaymentInfo.maxInstructions,
                lines: 3),
            for (final row in _rows) ...[
              const Divider(),
              _field(row.name, 'Moyen de paiement', TrainerTerms.maxMethodName),
              _field(row.number, 'Numéro', TrainerTerms.maxNumber, phone: true),
              _field(row.holder, 'Au nom de', TrainerTerms.maxHolder),
            ],
            if (_rows.length < TrainerTerms.maxMethods)
              TextButton.icon(
                  onPressed: () => setState(
                      () => _rows.add(_row(const PaymentMethod(name: '')))),
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter un numéro')),
            if (_error != null)
              Text(_error!, style: TextStyle(color: AppTheme.danger)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(onPressed: _save, child: const Text('Enregistrer')),
        ],
      );
}
