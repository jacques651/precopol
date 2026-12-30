import 'package:flutter/material.dart';

import '../data/repositories/trainer_application_repository.dart';
import '../theme/app_theme.dart';

/// File de validation des demandes d'accès formateur.
class TrainerApplicationsAdminScreen extends StatefulWidget {
  const TrainerApplicationsAdminScreen({super.key});

  @override
  State<TrainerApplicationsAdminScreen> createState() =>
      _TrainerApplicationsAdminScreenState();
}

class _TrainerApplicationsAdminScreenState
    extends State<TrainerApplicationsAdminScreen> {
  final _repository = TrainerApplicationRepository();
  List<TrainerApplication> _applications = [];
  bool _loading = true;
  String? _processingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final applications = await _repository.pending();
    if (!mounted) return;
    setState(() {
      _applications = applications;
      _loading = false;
    });
  }

  Future<void> _confirmReview(
      TrainerApplication application, bool approved) async {
    final action = approved ? 'valider' : 'refuser';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${approved ? 'Valider' : 'Refuser'} la demande'),
        content: Text(
          approved
              ? 'La validation crée l’accès formateur personnel de ${application.name}. La personne pourra ensuite l’ouvrir depuis le suivi de sa demande.'
              : 'La demande de ${application.name} sera refusée. La personne verra ce statut dans son suivi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action[0].toUpperCase() + action.substring(1)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _review(application, approved);
  }

  Future<void> _review(TrainerApplication application, bool approved) async {
    setState(() => _processingId = application.id);
    await _repository.review(application, approved);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(approved
          ? 'Demande formateur validée.'
          : 'Demande formateur refusée.'),
    ));
    await _load();
    if (mounted) setState(() => _processingId = null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF2F5F7),
        appBar: AppBar(title: const Text('Demandes formateur')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _applications.isEmpty
                ? const Center(
                    child: Text('Aucune demande en attente.',
                        style: TextStyle(color: Colors.black54)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _applications.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F0FA),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(children: [
                            Icon(Icons.info_outline, color: AppTheme.navy),
                            SizedBox(width: 10),
                            Expanded(
                                child: Text(
                              'Valider une demande active l’espace personnel du formateur. Il y créera ensuite ses sessions et traitera les demandes de candidats.',
                              style:
                                  TextStyle(color: AppTheme.navy, height: 1.35),
                            )),
                          ]),
                        );
                      }
                      final application = _applications[index - 1];
                      final processing = _processingId == application.id;
                      return Card(
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                const CircleAvatar(
                                  backgroundColor: Color(0xFFE8F0FA),
                                  child: Icon(Icons.person_outline,
                                      color: AppTheme.navy),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(application.name,
                                      style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800)),
                                ),
                              ]),
                              const SizedBox(height: 6),
                              Text(
                                application.candidateName?.trim().isNotEmpty ==
                                        true
                                    ? 'Candidat : ${application.candidateName}'
                                    : 'Candidat : profil ${application.userId}',
                                style: const TextStyle(color: Colors.black54),
                              ),
                              const SizedBox(height: 14),
                              Row(children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: processing
                                        ? null
                                        : () =>
                                            _confirmReview(application, false),
                                    child: const Text('Refuser'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: processing
                                        ? null
                                        : () =>
                                            _confirmReview(application, true),
                                    child: Text(processing ? '...' : 'Valider'),
                                  ),
                                ),
                              ]),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      );
}
