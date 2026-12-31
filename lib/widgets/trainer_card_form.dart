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
        padding: const EdgeInsets.only(bottom: 12),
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
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.application)
            _field(_name, 'Nom à afficher comme formateur', 120,
                hint: 'Ex. Centre de formation X', error: _nameError),
          _field(_city, 'Ville', 80),
          _field(_specialties, 'Matières enseignées', 200,
              hint: 'Ex. Police judiciaire, culture générale'),
          _field(_bio, 'Présentation', 600, lines: 3),
          _field(_phone, 'Téléphone', 30, keyboard: TextInputType.phone),
          if (widget.application)
            _field(_experience, 'Votre expérience', 1000,
                lines: 3, helper: 'Lue seulement par l\'administrateur.'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Figurer dans la liste des formateurs'),
            subtitle: const Text('Tout le monde peut la lire. Votre nom, votre '
                'ville, vos matières et votre présentation y sont montrés.'),
            value: _listed,
            onChanged: (value) => setState(() => _listed = value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Montrer aussi mon téléphone'),
            value: _showPhone,
            onChanged: (value) => setState(() => _showPhone = value),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _sending ? null : _submit,
            child: Text(_sending ? 'Envoi...' : widget.submitLabel),
          ),
        ],
      );
}
