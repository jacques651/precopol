import 'package:flutter/material.dart';

import '../widgets/terms_view.dart';
import '../models/trainer_terms.dart';
import '../data/sharing_service.dart';
import '../data/account_service.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../models/enums.dart';
import '../models/open_training.dart';
import '../theme/app_theme.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/training_card.dart';

/// Fiche d'une formation ouverte. Renvoie vrai si la demande est envoyée.
class OpenTrainingScreen extends StatefulWidget {
  const OpenTrainingScreen({super.key, required this.training});

  final OpenTraining training;

  static String price(OpenTraining training) => training.feeAmount > 0
      ? TrainingCard.money(training.feeAmount)
      : 'Gratuit';

  @override
  State<OpenTrainingScreen> createState() => _OpenTrainingScreenState();
}

class _OpenTrainingScreenState extends State<OpenTrainingScreen> {
  bool _sending = false;
  TrainerTerms? _terms;

  @override
  void initState() {
    super.initState();
    _loadTerms();
  }

  Future<void> _loadTerms() async {
    try {
      final terms =
          await SharingService.instance?.trainingTerms(widget.training.id);
      if (mounted) setState(() => _terms = terms);
    } on AccountException {
      // La fiche reste utile sans les conditions.
    }
  }

  Future<void> _request() async {
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await FormationParticipantRepository().requestListed(widget.training.id);
      messenger.showSnackBar(const SnackBar(
          content: Text('Demande envoyée. Le formateur doit la valider.')));
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _info(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          children: [
            IconTile(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                  Text(value, style: TextStyle(color: AppTheme.ink)),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final training = widget.training;
    final dates = period(training.startsOn, training.endsOn);
    return Scaffold(
      appBar: AppBar(title: const Text('Formation ouverte')),
      body: PageBody.narrow(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          children: [
            StudyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CardTitle(training.name),
                  if ((training.center ?? '').isNotEmpty)
                    _info(Icons.location_city_outlined, 'Centre',
                        training.center!),
                  if (dates != null)
                    _info(Icons.event_outlined, 'Dates', dates),
                  _info(
                      Icons.school_outlined,
                      'Concours préparé',
                      [
                        ConcoursTypeX.fromCode(training.concoursType).label,
                        if (training.cycle != null)
                          CycleX.fromCode(training.cycle!).label,
                      ].join(' · ')),
                  _info(Icons.payments_outlined, 'Prix',
                      OpenTrainingScreen.price(training)),
                ],
              ),
            ),
            if (_terms case final terms?) ...[
              const SizedBox(height: 14),
              TermsView(terms: terms, showPrices: false),
            ],
            const SizedBox(height: 14),
            Text(
                training.feeAmount > 0
                    ? 'Le formateur valide votre demande, puis vous le réglez '
                        'directement. Votre accès s\'ouvre ensuite.'
                    : 'Votre accès s\'ouvre quand le formateur a validé votre '
                        'demande.',
                style: TextStyle(color: AppTheme.muted, height: 1.4)),
            const SizedBox(height: 14),
            FilledButton(
                onPressed: _sending ? null : _request,
                child: const Text('Demander mon inscription')),
          ],
        ),
      ),
    );
  }
}
