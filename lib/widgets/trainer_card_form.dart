import 'package:flutter/material.dart';

import '../models/trainer_card.dart';

/// Renseignements d'un formateur, pour sa demande puis pour sa fiche publique.
class TrainerCardForm extends StatefulWidget {
  const TrainerCardForm({
    super.key,
    this.initial,
    this.application = false,
    required this.submitLabel,
    required this.onSubmit,
  });

  final TrainerCard? initial;

  /// Demande de profil : ajoute le nom et l'expérience.
  final bool application;
  final String submitLabel;

  /// Affiche lui-même ses erreurs : la saisie reste en place.
  final Future<void> Function(TrainerCard card) onSubmit;

  @override
  State<TrainerCardForm> createState() => _TrainerCardFormState();
}

class _TrainerCardFormState extends State<TrainerCardForm> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _city = TextEditingController(text: widget.initial?.city);
  late final _specialties =
      TextEditingController(text: widget.initial?.specialties);
  late final _bio = TextEditingController(text: widget.initial?.bio);
  late final _phone = TextEditingController(text: widget.initial?.phone);
  late final _experience =
      TextEditingController(text: widget.initial?.experience);
  late bool _showPhone = widget.initial?.showPhone ?? false;
  late bool _listed = widget.initial?.listed ?? true;
  bool _sending = false;
  String? _nameError;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _city,
      _specialties,
      _bio,
      _phone,
      _experience
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.application && _name.text.trim().isEmpty) {
      setState(() => _nameError = 'Écrivez le nom à afficher.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _nameError = null;
      _sending = true;
    });
    try {
      await widget.onSubmit(TrainerCard(
        id: widget.initial?.id ?? '',
        name: _name.text.trim(),
        city: _city.text,
        specialties: _specialties.text,
        bio: _bio.text,
        phone: _phone.text,
        showPhone: _showPhone,
        listed: _listed,
        experience: _experience.text,
      ));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _field(TextEditingController controller, String label, int maxLength,
          {String? hint,
          String? helper,
          String? error,
          int lines = 1,
          TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          maxLength: maxLength,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 3,
          keyboardType: keyboard,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            helperText: helper,
            helperMaxLines: 2,
            errorText: error,
            counterText: '',
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          ),
        ),
      );

  /// Deux par deux sur ordinateur, l'un sous l'autre sur téléphone.
  Widget _pair(bool wide, Widget left, Widget right) => wide
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 20),
            Expanded(child: right),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, right]);

  Widget _switch(String title, String subtitle, bool value,
          ValueChanged<bool> onChanged) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(title, style: const TextStyle(fontSize: 14.5)),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 700;
          final city = _field(_city, 'Ville', 80);
          final specialties = _field(_specialties, 'Matières enseignées', 200,
              hint: 'Ex. Police judiciaire, culture générale');
          final phone =
              _field(_phone, 'Téléphone', 30, keyboard: TextInputType.phone);
          final bio = _field(_bio, 'Présentation', 600, lines: 3);
          final submit = FilledButton(
            onPressed: _sending ? null : _submit,
            child: Text(_sending ? 'Envoi...' : widget.submitLabel),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.application) ...[
                _pair(
                    wide,
                    _field(_name, 'Nom du formateur ou centre', 120,
                        hint: 'Ex. Centre de formation X', error: _nameError),
                    city),
                _pair(wide, specialties, phone),
                _pair(
                    wide,
                    bio,
                    _field(_experience, 'Votre expérience', 1000,
                        lines: 3,
                        helper: 'Lue seulement par l\'administrateur.')),
              ] else ...[
                _pair(wide, city, phone),
                specialties,
                bio,
              ],
              _pair(
                wide,
                _switch(
                    'Figurer dans la liste des formateurs',
                    'Nom, ville, matières et présentation, visibles par tous.',
                    _listed,
                    (value) => setState(() => _listed = value)),
                _switch('Montrer aussi mon téléphone', 'Dans cette même liste.',
                    _showPhone, (value) => setState(() => _showPhone = value)),
              ),
              const SizedBox(height: 10),
              if (wide)
                Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(width: 280, child: submit))
              else
                submit,
            ],
          );
        },
      );
}
