import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/enums.dart';
import '../models/trainer_card.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/trainer_card_form.dart';

/// Candidats associés au formateur : demandes à traiter, puis membres.
class TrainerMembersScreen extends StatefulWidget {
  const TrainerMembersScreen({super.key});

  @override
  State<TrainerMembersScreen> createState() => _TrainerMembersScreenState();
}

class _TrainerMembersScreenState extends State<TrainerMembersScreen> {
  final _service = SharingService.instance!;
  List<TrainerLink> _links = [];
  TrainerCard? _card;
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
    try {
      final links = await _service.myMembers();
      _card = await _service.myTrainerCard();
      _links = links;
    } on AccountException catch (failed) {
      error = failed.message;
    }
    if (!mounted) return;
    setState(() {
      _error = error;
      _loading = false;
    });
  }

  Future<void> _act(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    var message = done;
    try {
      await action();
    } on AccountException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(TrainerLink link) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirer ce membre'),
        content: Text('${link.name} ne sera plus membre chez vous. Ses '
            'inscriptions à vos formations ne changent pas.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Retirer')),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _act(() => _service.endTrainerLink(link.id), 'Membre retiré.');
    }
  }

  Future<void> _openCard() async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => TrainerCardScreen(card: _card!)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Membres')),
        body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: _error == null ? _content() : [_failure()],
                  ),
                ),
        ),
      );

  Widget _failure() => StudyCard(
        child: Column(children: [
          Text(_error!, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('Réessayer')),
        ]),
      );

  List<Widget> _content() {
    final waiting = [
      for (final link in _links)
        if (link.status == TrainerLinkStatus.pending) link
    ];
    final members = [
      for (final link in _links)
        if (link.status == TrainerLinkStatus.accepted) link
    ];
    return [
      if (_card case final card?)
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const IconTile(Icons.badge_outlined),
            title: const Text('Ma fiche publique',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(card.listed
                ? 'Visible dans la liste des formateurs'
                : 'Absente de la liste : les candidats ne vous trouvent pas'),
            trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
            onTap: _openCard,
          ),
        ),
      const SizedBox(height: 20),
      CardTitle('Demandes en attente · ${waiting.length}'),
      const SizedBox(height: 8),
      if (waiting.isEmpty) _empty('Aucune demande pour le moment.'),
      for (final link in waiting) _request(link),
      const SizedBox(height: 20),
      CardTitle('Mes membres · ${members.length}'),
      const SizedBox(height: 8),
      if (members.isEmpty)
        _empty('Les candidats que vous acceptez apparaissent ici.'),
      for (final link in members)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: const IconTile(Icons.person_outline),
            title: Text(link.name,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(_concours(link)),
            trailing: IconButton(
              tooltip: 'Retirer ce membre',
              icon: const Icon(Icons.person_remove_outlined),
              onPressed: _busy ? null : () => _remove(link),
            ),
          ),
        ),
    ];
  }

  Widget _empty(String text) =>
      Text(text, style: TextStyle(color: AppTheme.muted));

  String _concours(TrainerLink link) =>
      [link.concoursType?.label, link.cycle?.label].nonNulls.join(' · ');

  Widget _request(TrainerLink link) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CardTitle(link.name),
              Text(_concours(link), style: TextStyle(color: AppTheme.muted)),
              if (link.message.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(link.message),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => _service.reviewTrainerLink(link.id,
                                approved: false),
                            'Demande refusée.'),
                    child: const Text('Refuser'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => _service.reviewTrainerLink(link.id,
                                approved: true),
                            '${link.name} est maintenant membre.'),
                    child: const Text('Accepter'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      );
}

/// Ce que les candidats lisent sur le formateur.
class TrainerCardScreen extends StatelessWidget {
  const TrainerCardScreen({super.key, required this.card});

  final TrainerCard card;

  Future<void> _save(BuildContext context, TrainerCard edited) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await SharingService.instance!.saveTrainerCard(edited);
    } on AccountException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Fiche enregistrée.')));
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ma fiche publique')),
        body: PageBody.narrow(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              StudyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CardTitle(card.name),
                    Text('Ce nom se change dans « Mon profil ».',
                        style: TextStyle(color: AppTheme.muted)),
                    const SizedBox(height: 16),
                    TrainerCardForm(
                      initial: card,
                      submitLabel: 'Enregistrer',
                      onSubmit: (edited) => _save(context, edited),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
