import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/tariff.dart';
import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/tariff_dialog.dart';

/// Tarifs, conditions et moyens de paiement du formateur. Les candidats les lisent sur
/// sa fiche ; les numéros ne s'affichent qu'à ceux qu'il a acceptés.
class TrainerTermsScreen extends StatefulWidget {
  const TrainerTermsScreen({super.key});

  @override
  State<TrainerTermsScreen> createState() => _TrainerTermsScreenState();
}

class _Method {
  _Method([PaymentMethod method = const PaymentMethod(name: '')])
      : name = TextEditingController(text: method.name),
        number = TextEditingController(text: method.number),
        holder = TextEditingController(text: method.holder);

  final TextEditingController name;
  final TextEditingController number;
  final TextEditingController holder;

  bool get isEmpty =>
      [name, number, holder].every((field) => field.text.trim().isEmpty);

  PaymentMethod get value => PaymentMethod(
      name: name.text.trim(),
      number: number.text.trim(),
      holder: holder.text.trim());

  void dispose() {
    name.dispose();
    number.dispose();
    holder.dispose();
  }
}

class _TrainerTermsScreenState extends State<TrainerTermsScreen> {
  final _conditions = TextEditingController();
  final _methods = <_Method>[];
  List<Tariff> _prices = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _conditions.dispose();
    for (final method in _methods) {
      method.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final terms = await SharingService.instance!.myTrainerTerms();
      if (!mounted) return;
      _prices = terms.prices;
      _conditions.text = terms.conditions;
      _methods.addAll(terms.methods.map(_Method.new));
      if (_methods.isEmpty) _methods.add(_Method());
    } on AccountException catch (error) {
      _error = error.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Crée un tarif, ou remplace celui de rang [index].
  Future<void> _editPrice([int? index]) async {
    final price = await editTariff(context,
        title: index == null ? 'Nouveau tarif' : 'Modifier le tarif',
        initial: index == null ? null : _prices[index]);
    if (price == null) return;
    final prices = [..._prices];
    if (index == null) {
      prices.add(price);
    } else {
      prices[index] = price;
    }
    await _savePrices(prices);
  }

  Future<void> _deletePrice(Tariff price) async {
    final sure = await confirmTariffDelete(
        context, price.name, 'Il ne sera plus affiché sur votre fiche.');
    if (sure) {
      await _savePrices([
        for (final other in _prices)
          if (!identical(other, price)) other
      ]);
    }
  }

  /// Enregistré tout de suite, sans toucher au texte en cours de saisie.
  Future<void> _savePrices(List<Tariff> prices) async {
    prices.sort((a, b) => a.days.compareTo(b.days));
    setState(() => _saving = true);
    var message = 'Tarifs enregistrés. Ils s\'affichent sur votre fiche.';
    try {
      await SharingService.instance!.saveTrainerPrices(prices);
      _prices = prices;
    } on AccountException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final terms = TrainerTerms(conditions: _conditions.text.trim(), methods: [
      for (final method in _methods)
        if (!method.isEmpty) method.value,
    ]);
    var message = terms.problem;
    if (message == null) {
      setState(() => _saving = true);
      try {
        await SharingService.instance!.saveTrainerTerms(terms);
        message = 'Enregistré. Les candidats le voient sur votre fiche.';
      } on AccountException catch (error) {
        message = error.message;
      }
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tarifs et conditions')),
        body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: _error == null
                      ? _form()
                      : [
                          Text(_error!,
                              style: TextStyle(color: AppTheme.warning)),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                                onPressed: _load,
                                child: const Text('Réessayer')),
                          ),
                        ],
                ),
        ),
      );

  List<Widget> _form() => [
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardTitle('Vos tarifs'),
              const SizedBox(height: 4),
              Text(
                  'Ce que vous demandez à vos candidats. Ils vous paient '
                  'directement. Le prix d\'une session se règle dans ses '
                  'informations.',
                  style: TextStyle(color: AppTheme.muted, height: 1.4)),
              const SizedBox(height: 8),
              if (_prices.isEmpty)
                Text('Aucun tarif affiché.',
                    style: TextStyle(color: AppTheme.muted)),
              for (final (index, price) in _prices.indexed)
                TariffRow(
                    tariff: price,
                    onEdit: _saving ? null : () => _editPrice(index),
                    onDelete: _saving ? null : () => _deletePrice(price)),
              const SizedBox(height: 8),
              if (_prices.length < Tariff.maxCount)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44)),
                      onPressed: _saving ? null : _editPrice,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Nouveau tarif')),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardTitle('Vos conditions'),
              const SizedBox(height: 4),
              Text('Tout le monde les lit avant de vous envoyer une demande.',
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 12),
              TextField(
                controller: _conditions,
                maxLength: TrainerTerms.maxConditions,
                minLines: 3,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Conditions à remplir',
                    hintText: 'Ex. Payer la moitié à l\'inscription, être '
                        'présent aux devoirs du samedi'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardTitle('Vos moyens de paiement'),
              const SizedBox(height: 4),
              Text(
                  'Le candidat vous paie directement. Il ne voit les numéros '
                  'qu\'une fois accepté.',
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 12),
              for (final method in _methods) _row(method),
              if (_methods.length < TrainerTerms.maxMethods)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: () => setState(() => _methods.add(_Method())),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Ajouter un moyen')),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Envoi...' : 'Enregistrer')),
        ),
      ];

  Widget _row(_Method method) {
    Widget field(TextEditingController controller, String label, int max,
            [String? hint, TextInputType? keyboard]) =>
        TextField(
          controller: controller,
          maxLength: max,
          keyboardType: keyboard,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
              labelText: label, hintText: hint, counterText: ''),
        );
    final name = field(
        method.name, 'Moyen', TrainerTerms.maxMethodName, 'Ex. Orange Money');
    final number = field(method.number, 'Numéro', TrainerTerms.maxNumber, null,
        TextInputType.phone);
    final holder =
        field(method.holder, 'Au nom de (facultatif)', TrainerTerms.maxHolder);
    final remove = IconButton(
        tooltip: 'Retirer ce moyen',
        onPressed: () => setState(() => _methods.remove(method)),
        icon: Icon(Icons.delete_outline, color: AppTheme.muted));
    return Padding(
      key: ObjectKey(method),
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= 640
            ? Row(children: [
                Expanded(child: name),
                const SizedBox(width: 10),
                Expanded(child: number),
                const SizedBox(width: 10),
                Expanded(child: holder),
                remove,
              ])
            : Column(children: [
                Row(children: [Expanded(child: name), remove]),
                const SizedBox(height: 10),
                number,
                const SizedBox(height: 10),
                holder,
                const Divider(height: 24),
              ]),
      ),
    );
  }
}
