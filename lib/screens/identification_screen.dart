import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Configuration compacte du profil candidat et de son parcours.
class IdentificationScreen extends StatefulWidget {
  const IdentificationScreen({super.key});
  @override
  State<IdentificationScreen> createState() => _IdentificationScreenState();
}

class _IdentificationScreenState extends State<IdentificationScreen> {
  final _lastName = TextEditingController();
  final _firstName = TextEditingController();
  Gender _gender = Gender.camarade;
  ConcoursType _type = ConcoursType.professionnel;
  Cycle _cycle = Cycle.officier;
  bool _busy = false;

  @override
  void dispose() {
    _lastName.dispose();
    _firstName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final last = _lastName.text.trim();
    final first = _firstName.text.trim();
    if (last.isEmpty || first.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Indiquez votre nom et votre prénom.')));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    await context
        .read<AppState>()
        .setProfile(_cycle, _type, name: '$last $first');
    // Ferme cet écran : l'espace du candidat s'affiche dessous.
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Créer votre parcours')),
        body: PageBody(
            maxWidth: 960,
            child: SafeArea(
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                    children: [
                  _intro(),
                  const SizedBox(height: 18),
                  _sections(
                      _section('1', 'Votre identité', Icons.person_outline, [
                        DropdownButtonFormField<Gender>(
                            isExpanded: true,
                            initialValue: _gender,
                            decoration:
                                const InputDecoration(labelText: 'Civilité'),
                            items: Gender.values
                                .map((item) => DropdownMenuItem(
                                    value: item, child: Text(item.label)))
                                .toList(),
                            onChanged: (value) =>
                                setState(() => _gender = value ?? _gender)),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(
                              child: _textField(_lastName, 'Nom',
                                  TextCapitalization.characters)),
                          const SizedBox(width: 10),
                          Expanded(
                              child: _textField(_firstName, 'Prénom',
                                  TextCapitalization.words))
                        ]),
                      ]),
                      _section('2', 'Votre concours', Icons.flag_outlined, [
                        DropdownButtonFormField<ConcoursType>(
                            isExpanded: true,
                            initialValue: _type,
                            decoration: const InputDecoration(
                                labelText: 'Type de concours'),
                            items: ConcoursType.values
                                .map((item) => DropdownMenuItem(
                                    value: item, child: Text(item.label)))
                                .toList(),
                            onChanged: (value) => setState(() {
                                  _type = value ?? _type;
                                  if (!_type.corps.contains(_cycle)) {
                                    _cycle = _type.corps.first;
                                  }
                                })),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<Cycle>(
                            isExpanded: true,
                            initialValue: _cycle,
                            decoration: const InputDecoration(
                                labelText: 'Cycle préparé'),
                            items: _type.corps
                                .map((item) => DropdownMenuItem(
                                    value: item, child: Text(item.label)))
                                .toList(),
                            onChanged: (value) =>
                                setState(() => _cycle = value ?? _cycle)),
                      ])),
                  const SizedBox(height: 12),
                  _summary(),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                      onPressed: _busy ? null : _submit,
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppTheme.onFill))
                          : const Icon(Icons.arrow_forward),
                      label:
                          Text(_busy ? 'Création...' : 'Créer mon parcours')),
                ]))),
      );

  /// Côte à côte sur ordinateur : tout le formulaire tient à l'écran.
  Widget _sections(Widget identity, Widget contest) => LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 760
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [identity, contest])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                  Expanded(child: identity),
                  Expanded(child: contest),
                ]));

  Widget _intro() => Row(children: [
        Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
                color: AppTheme.onFill,
                borderRadius: BorderRadius.circular(16)),
            child: Image.asset('assets/images/preco_pn_logo.jpeg')),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Dites-nous ce que vous préparez',
              style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary)),
          const SizedBox(height: 2),
          Text('C\'est gratuit et sans mot de passe',
              style: TextStyle(color: AppTheme.ink))
        ]))
      ]);
  Widget _section(
          String number, String title, IconData icon, List<Widget> children) =>
      Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: AppTheme.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                  radius: 14,
                  backgroundColor: AppTheme.fill,
                  child: Text(number,
                      style: const TextStyle(
                          color: AppTheme.onFill,
                          fontWeight: FontWeight.w800))),
              const SizedBox(width: 9),
              Icon(icon, color: AppTheme.accent),
              const SizedBox(width: 7),
              Text(title,
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppTheme.primary))
            ]),
            const SizedBox(height: 13),
            ...children
          ]));
  Widget _textField(TextEditingController controller, String label,
          TextCapitalization capitalization) =>
      TextField(
          controller: controller,
          textCapitalization: capitalization,
          decoration: InputDecoration(labelText: label));
  Widget _summary() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: AppTheme.primary.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(Icons.auto_awesome_outlined, color: AppTheme.accent),
        const SizedBox(width: 10),
        Expanded(
            child: Text('${_type.short} · ${_cycle.label}',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.primary)))
      ]));
}
