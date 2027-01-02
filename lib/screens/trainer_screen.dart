import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/open_training.dart';
import '../models/trainer_card.dart';
import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/terms_view.dart';
import 'open_training_screen.dart';

/// Fiche complète d'un formateur. Renvoie le message à lui transmettre, ou null
/// si la personne revient sans rien demander.
class TrainerScreen extends StatefulWidget {
  const TrainerScreen({super.key, required this.card, required this.link});

  final TrainerCard card;
  final TrainerLink? link;

  @override
  State<TrainerScreen> createState() => _TrainerScreenState();
}

class _TrainerScreenState extends State<TrainerScreen> {
  final _message = TextEditingController();
  TrainerTerms? _terms;
  List<OpenTraining> _trainings = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final terms = await SharingService.instance!.trainerTerms(widget.card.id);
      if (!mounted) return;
      setState(() => _terms = terms ?? const TrainerTerms());
    } on AccountException catch (error) {
      if (mounted) setState(() => _error = error.message);
      return;
    }
    try {
      final all = await AccountService.instance?.openTrainings() ?? const [];
      if (!mounted) return;
      setState(() => _trainings = [
            for (final training in all)
              if (training.trainerId == widget.card.id) training,
          ]);
    } on AccountException {
      // Le catalogue demande un compte ; la fiche se lit sans lui.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.card.name)),
        body: PageBody(
          maxWidth: 1080,
          child: LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 860;
            final left = [
              _about(),
              if (_trainings.isNotEmpty) ...[
                const SizedBox(height: 12),
                _formations(),
              ],
              const SizedBox(height: 12),
              _request(),
            ];
            final right = switch ((_terms, _error)) {
              (final terms?, _) => TermsView(terms: terms),
              (_, final error?) => StudyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(error, style: TextStyle(color: AppTheme.warning)),
                      TextButton(
                          onPressed: _load, child: const Text('Réessayer')),
                    ],
                  ),
                ),
              _ => const Center(child: CircularProgressIndicator()),
            };
            return ListView(
              padding: const EdgeInsets.all(16),
              children: wide
                  ? [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: left)),
                          const SizedBox(width: 16),
                          Expanded(child: right),
                        ],
                      ),
                    ]
                  : [
                      ...left.take(left.length - 1),
                      right,
                      const SizedBox(height: 12),
                      left.last,
                    ],
            );
          }),
        ),
      );

  Widget _about() {
    final card = widget.card;
    // Le formateur montre son téléphone à ses membres, ou à tous.
    final phone =
        (widget.link?.phone ?? '').isNotEmpty ? widget.link!.phone : card.phone;
    return StudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(card.name),
          const SizedBox(height: 6),
          for (final (label, text) in [
            ('Ville', card.city),
            ('Matières', card.specialties),
            ('Téléphone', phone),
          ])
            if (text.trim().isNotEmpty)
              Text('$label : $text', style: TextStyle(color: AppTheme.ink)),
          const SizedBox(height: 8),
          Text(
              card.bio.trim().isEmpty
                  ? 'Ce formateur n\'a pas encore écrit de présentation.'
                  : card.bio,
              style: TextStyle(
                  color:
                      card.bio.trim().isEmpty ? AppTheme.muted : AppTheme.ink,
                  height: 1.45)),
        ],
      ),
    );
  }

  Widget _formations() => StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CardTitle('Ses formations'),
            const SizedBox(height: 4),
            for (final training in _trainings)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(training.name),
                subtitle: Text([
                  if ((training.center ?? '').isNotEmpty) training.center!,
                  if (period(training.startsOn, training.endsOn)
                      case final dates?)
                    dates,
                ].join(' · ')),
                trailing: Text(OpenTrainingScreen.price(training),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<bool>(
                        builder: (_) =>
                            OpenTrainingScreen(training: training))),
              ),
          ],
        ),
      );

  Widget _request() {
    final status = widget.link?.status;
    final asking = status == null || status == TrainerLinkStatus.refused;
    if (asking && _terms?.accepting == false) {
      return StudyCard(
          child: Text(
              'Ce formateur ne reçoit pas de nouvelles demandes pour le '
              'moment.',
              style: TextStyle(color: AppTheme.muted, height: 1.4)));
    }
    return StudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              switch (status) {
                null => 'S\'il accepte votre demande, vous devenez l\'un '
                    'de ses membres.',
                TrainerLinkStatus.pending =>
                  'Votre demande est envoyée. Il ne l\'a pas encore lue.',
                TrainerLinkStatus.accepted => 'Vous êtes l\'un de ses membres.',
                TrainerLinkStatus.refused =>
                  'Votre dernière demande n\'a pas été acceptée.',
              },
              style: TextStyle(color: AppTheme.muted, height: 1.4)),
          const SizedBox(height: 12),
          if (asking) ...[
            TextField(
              controller: _message,
              maxLength: 300,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                  labelText: 'Message (facultatif)', counterText: ''),
            ),
            const SizedBox(height: 12),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: asking
                ? FilledButton(
                    onPressed: () => Navigator.pop(context, _message.text),
                    child: const Text('Envoyer ma demande'))
                : OutlinedButton(
                    onPressed: () => Navigator.pop(context, ''),
                    child: Text(status == TrainerLinkStatus.pending
                        ? 'Annuler ma demande'
                        : 'Ne plus le suivre')),
          ),
        ],
      ),
    );
  }
}
