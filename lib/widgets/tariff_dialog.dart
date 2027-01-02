import 'package:flutter/material.dart';

import '../models/tariff.dart';
import '../theme/app_theme.dart';

/// Saisie d'un prix pour une durée. Renvoie le tarif, ou null si on annule.
Future<Tariff?> editTariff(BuildContext context,
        {required String title, Tariff? initial, String? note}) =>
    showDialog<Tariff>(
        context: context,
        builder: (_) =>
            TariffDialog(title: title, initial: initial, note: note));

class TariffDialog extends StatefulWidget {
  const TariffDialog({super.key, required this.title, this.initial, this.note});

  final String title;
  final Tariff? initial;

  /// Ce que le changement ne modifie pas.
  final String? note;

  @override
  State<TariffDialog> createState() => _TariffDialogState();
}

class _TariffDialogState extends State<TariffDialog> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _price =
      TextEditingController(text: widget.initial?.price.toString());
  late final _details = TextEditingController(text: widget.initial?.details);
  late final _days =
      TextEditingController(text: widget.initial?.days.toString());

  /// Null : une autre durée, saisie en jours.
  late int? _period = widget.initial == null
      ? 30
      : tariffPeriods.containsKey(widget.initial!.days)
          ? widget.initial!.days
          : null;
  String? _error;

  @override
  void dispose() {
    for (final field in [_name, _price, _details, _days]) {
      field.dispose();
    }
    super.dispose();
  }

  void _save() {
    final days = _period ?? int.tryParse(_days.text.trim());
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'\s'), ''));
    if (days == null || days < 1 || days > Tariff.maxDays) {
      setState(() => _error = 'Indiquez une durée de 1 à 3650 jours.');
      return;
    }
    // Un prix mal lu ne doit jamais devenir une offre gratuite.
    if (price == null || price < 0 || price > Tariff.maxPrice) {
      setState(() => _error = 'Indiquez un prix en francs, sans décimales.');
      return;
    }
    final name = _name.text.trim();
    Navigator.pop(
        context,
        Tariff(
            name: name.isEmpty ? _defaultName(days) : name,
            days: days,
            price: price,
            details: _details.text.trim()));
  }

  static String _defaultName(int days) => switch (days) {
        1 => 'Journée',
        7 => 'Semaine',
        30 => 'Mensuel',
        365 => 'Forfait annuel',
        _ => '$days jours',
      };

  Widget _field(TextEditingController controller, String label,
          {bool number = false, int? max, String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: controller,
          maxLength: max,
          keyboardType: number ? TextInputType.number : null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
              labelText: label, hintText: hint, counterText: ''),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Durée', style: TextStyle(color: AppTheme.muted)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final MapEntry(key: days, value: label)
                      in tariffPeriods.entries)
                    _choice(label, days),
                  _choice('Autre durée', null),
                ]),
                if (_period == null)
                  _field(_days, 'Nombre de jours', number: true),
                _field(_price, 'Prix en francs CFA', number: true),
                _field(_name, 'Nom (facultatif)',
                    max: Tariff.maxName,
                    hint: _period == null ? null : _defaultName(_period!)),
                _field(_details, 'Ce qui est compris (facultatif)', max: 300),
                if (widget.note != null) ...[
                  const SizedBox(height: 12),
                  Text(widget.note!,
                      style: TextStyle(color: AppTheme.muted, height: 1.4)),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: AppTheme.danger)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: _save,
              child: Text(widget.initial == null ? 'Créer' : 'Enregistrer')),
        ],
      );

  Widget _choice(String label, int? days) => ChoiceChip(
      label: Text(label),
      selected: _period == days,
      onSelected: (_) => setState(() => _period = days));
}

/// Ligne d'un tarif, avec ses actions quand on peut le changer.
class TariffRow extends StatelessWidget {
  const TariffRow(
      {super.key,
      required this.tariff,
      this.onEdit,
      this.onDelete,
      this.leading,
      this.status});

  final Tariff tariff;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final Widget? leading;
  final String? status;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tariff.name,
                    style: TextStyle(
                        color: AppTheme.ink, fontWeight: FontWeight.w700)),
                Text('${francs(tariff.price)} ${periodLabel(tariff.days)}',
                    style: TextStyle(
                        color: AppTheme.ink,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                if (tariff.details.isNotEmpty || status != null)
                  Text(
                      [
                        if (status != null) status!,
                        if (tariff.details.isNotEmpty) tariff.details,
                      ].join(' · '),
                      style: TextStyle(color: AppTheme.muted, height: 1.35)),
              ],
            ),
          ),
          if (onEdit != null)
            IconButton(
                tooltip: 'Modifier ${tariff.name}',
                onPressed: onEdit,
                icon: Icon(Icons.edit_outlined, color: AppTheme.accent)),
          if (onDelete != null)
            IconButton(
                tooltip: 'Supprimer ${tariff.name}',
                onPressed: onDelete,
                icon: Icon(Icons.delete_outline, color: AppTheme.danger)),
        ]),
      );
}

/// Demande une confirmation avant de supprimer un tarif.
Future<bool> confirmTariffDelete(
        BuildContext context, String name, String consequence) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer « $name » ?'),
        content: Text(consequence),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Supprimer')),
        ],
      ),
    ) ??
    false;
