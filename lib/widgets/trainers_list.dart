import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/trainer_card.dart';
import '../screens/account_screen.dart';
import '../screens/identification_screen.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';

/// Formateurs validés, visibles par tous. Le candidat demande à en suivre un ;
/// si le formateur accepte, il devient l'un de ses membres.
class TrainersList extends StatefulWidget {
  const TrainersList({super.key, required this.title, this.hideEmpty = false});

  final Widget title;

  /// Ne rien afficher tant qu'aucun formateur n'est dans la liste.
  final bool hideEmpty;

  @override
  State<TrainersList> createState() => _TrainersListState();
}

typedef _Trainers = ({List<TrainerCard> cards, List<TrainerLink> links});

/// Le candidat est connu : par son compte avec le serveur, sinon par son
/// parcours.
bool _known(AppState state) =>
    state.hasProfile &&
    (AccountService.instance == null || state.account != null);

class _TrainersListState extends State<TrainersList> {
  _Trainers? data;
  bool failed = false;
  bool? _wasKnown;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(reload);
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(reload);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final known = _known(context.watch<AppState>());
    if (known == _wasKnown) return;
    _wasKnown = known;
    reload();
  }

  /// La liste se lit sans compte ni parcours ; hors ligne, elle reste en place.
  Future<void> reload() async {
    final service = SharingService.instance;
    if (service == null || !mounted) return;
    final known = _known(context.read<AppState>());
    final request = ++_request;
    try {
      final cards = await service.publicTrainers();
      var links = known ? data?.links ?? <TrainerLink>[] : <TrainerLink>[];
      try {
        if (known) links = await service.myTrainers();
      } on AccountException {
        // La liste publique reste utile sans l'état des demandes.
      }
      final value = (cards: cards, links: links);
      if (!mounted || request != _request) return;
      setState(() {
        data = value;
        failed = false;
      });
    } catch (error, stackTrace) {
      if (error is! AccountException) {
        logRecoverableError('trainers_list', error, stackTrace);
      }
      if (mounted && request == _request) setState(() => failed = true);
    }
  }

  TrainerLink? _linkOf(TrainerCard card) {
    for (final link in data?.links ?? const <TrainerLink>[]) {
      if (link.trainerId == card.id) return link;
    }
    return null;
  }

  Future<void> _open(TrainerCard card) async {
    final link = _linkOf(card);
    final message = await showDialog<String>(
      context: context,
      builder: (_) => _TrainerDialog(card: card, link: link),
    );
    if (message == null || !mounted) return;
    if (link != null && link.status != TrainerLinkStatus.refused) {
      return _run(
          () => SharingService.instance!.endTrainerLink(link.id),
          link.status == TrainerLinkStatus.pending
              ? 'Demande annulée.'
              : 'Vous ne suivez plus ${card.name}.');
    }
    // La page d'accueil se ferme quand le parcours est créé : la demande part
    // quand même, avec ce qui a été écrit.
    final state = context.read<AppState>();
    if (!_known(state)) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.showSnackBar(SnackBar(
          content: Text('Présentez-vous d\'abord : votre demande partira '
              'ensuite à ${card.name}.')));
      await Navigator.push(
          context,
          MaterialPageRoute<void>(
              builder: (_) => AccountService.instance == null
                  ? const IdentificationScreen()
                  : const AccountScreen(create: true)));
      if (!_known(state)) return;
      return _send(card, message, messenger);
    }
    await _send(card, message, ScaffoldMessenger.of(context));
  }

  Future<void> _send(
          TrainerCard card, String message, ScaffoldMessengerState messenger) =>
      _run(
          () => SharingService.instance!
              .requestTrainerLink(card.id, message: message),
          'Demande envoyée à ${card.name}. Sa réponse s\'affichera dans '
          '« Formations ».',
          messenger);

  Future<void> _run(Future<void> Function() action, String done,
      [ScaffoldMessengerState? messenger]) async {
    final target = messenger ?? ScaffoldMessenger.of(context);
    var text = done;
    try {
      await action();
    } on AccountException catch (error) {
      text = error.message;
    }
    target
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    if (SharingService.instance == null) return const SizedBox.shrink();
    final cards = data?.cards;
    if (cards == null && !failed) return const SizedBox.shrink();
    if (widget.hideEmpty && (cards ?? const []).isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          widget.title,
          const SizedBox(height: 8),
          if (cards == null) ...[
            Text('La liste demande une connexion Internet.',
                style: TextStyle(color: AppTheme.muted)),
            Align(
              alignment: Alignment.centerLeft,
              child:
                  TextButton(onPressed: reload, child: const Text('Réessayer')),
            ),
          ] else if (cards.isEmpty)
            Text('Les formateurs validés apparaîtront ici.',
                style: TextStyle(color: AppTheme.muted))
          else
            for (final card in cards) _row(card),
        ],
      ),
    );
  }

  Widget _row(TrainerCard card) {
    final link = _linkOf(card);
    final mine = context.read<AppState>().account?.id == card.id;
    final about = [card.city, card.specialties]
        .map((text) => text.trim())
        .where((text) => text.isNotEmpty)
        .join(' · ');
    // Une ligne, un seul bouton pour les lecteurs d'écran.
    return MergeSemantics(
        child: Semantics(
            button: !mine,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: mine ? null : () => _open(card),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                      border:
                          Border(bottom: BorderSide(color: AppTheme.border))),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppTheme.tint,
                        child: Text(
                            card.name.trim().isEmpty
                                ? '·'
                                : card.name
                                    .trim()
                                    .characters
                                    .first
                                    .toUpperCase(),
                            style: TextStyle(
                                color: AppTheme.accent,
                                fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(card.name,
                                style: TextStyle(
                                    color: AppTheme.ink,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600)),
                            if (about.isNotEmpty)
                              Text(about,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppTheme.muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(mine ? 'Vous' : link?.status.label ?? 'Suivre',
                          style: TextStyle(
                              color: AppTheme.accent,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            )));
  }
}

/// Présentation d'un formateur. Renvoie le message à lui transmettre, ou null
/// si la personne ferme la fenêtre.
class _TrainerDialog extends StatefulWidget {
  const _TrainerDialog({required this.card, required this.link});

  final TrainerCard card;
  final TrainerLink? link;

  @override
  State<_TrainerDialog> createState() => _TrainerDialogState();
}

class _TrainerDialogState extends State<_TrainerDialog> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final status = widget.link?.status;
    final asking = status == null || status == TrainerLinkStatus.refused;
    // Le formateur montre son téléphone à ses membres, ou à tous.
    final phone =
        (widget.link?.phone ?? '').isNotEmpty ? widget.link!.phone : card.phone;
    return AlertDialog(
      title: Text(card.name),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, text) in [
                ('Ville', card.city),
                ('Matières', card.specialties),
                ('Téléphone', phone),
              ])
                if (text.trim().isNotEmpty) Text('$label : $text'),
              if (card.bio.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(card.bio, style: const TextStyle(height: 1.45)),
              ],
              const SizedBox(height: 16),
              Text(
                  switch (status) {
                    null => 'S\'il accepte votre demande, vous devenez l\'un '
                        'de ses membres.',
                    TrainerLinkStatus.pending =>
                      'Votre demande est envoyée. Il ne l\'a pas encore lue.',
                    TrainerLinkStatus.accepted => 'Vous êtes l\'un de ses '
                        'membres.',
                    TrainerLinkStatus.refused =>
                      'Votre dernière demande n\'a pas été acceptée.',
                  },
                  style: TextStyle(color: AppTheme.muted, height: 1.4)),
              if (asking) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _message,
                  maxLength: 300,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Message (facultatif)', counterText: ''),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer')),
        if (asking)
          FilledButton(
              onPressed: () => Navigator.pop(context, _message.text),
              child: const Text('Envoyer ma demande'))
        else
          TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: Text(status == TrainerLinkStatus.pending
                  ? 'Annuler ma demande'
                  : 'Ne plus le suivre')),
      ],
    );
  }
}
