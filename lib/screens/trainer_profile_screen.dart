import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/account_service.dart';
import '../navigation/leave_space.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/appearance_tile.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import 'aide_screen.dart';

/// Mon profil du formateur : centre, compte et apparence.
class TrainerProfileScreen extends StatefulWidget {
  const TrainerProfileScreen({super.key});

  @override
  State<TrainerProfileScreen> createState() => _TrainerProfileScreenState();
}

class _TrainerProfileScreenState extends State<TrainerProfileScreen> {
  late final _name =
      TextEditingController(text: context.read<AppState>().formateurName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(AppState state) async {
    FocusScope.of(context).unfocus();
    var message = 'Nom enregistré.';
    try {
      await state.setFormateurName(_name.text);
    } on AccountException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final account = state.account;
    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: PageBody.narrow(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            StudyCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardTitle('Mon centre'),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _name,
                    onSubmitted: (_) => _save(state),
                    decoration: const InputDecoration(
                        labelText: 'Nom du centre ou du formateur'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: () => _save(state),
                      child: const Text('Enregistrer')),
                  if (account != null) ...[
                    const SizedBox(height: 8),
                    Text(
                        'Les formations déjà créées gardent leur nom de '
                        'centre. Changez-le dans leurs informations.',
                        style: TextStyle(color: AppTheme.muted, height: 1.4)),
                  ],
                ],
              ),
            ),
            if (account != null) ...[
              const SizedBox(height: 14),
              StudyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CardTitle('Mon compte'),
                    const SizedBox(height: 8),
                    Text(account.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(account.email,
                        style: TextStyle(color: AppTheme.muted)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            const AppearanceTile(),
            const SizedBox(height: 4),
            _tile(
              icon: Icons.help_outline,
              title: 'Aide',
              onTap: () => Navigator.push(context,
                  MaterialPageRoute<void>(builder: (_) => const AideScreen())),
            ),
            _tile(
              icon: Icons.logout,
              title: 'Quitter l\'espace formateur',
              onTap: () => confirmLeaveSpace(context, state),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
          {required IconData icon,
          required String title,
          required VoidCallback onTap}) =>
      Card(
        margin: const EdgeInsets.symmetric(vertical: 5),
        child: ListTile(
          leading: Icon(icon, color: AppTheme.accent),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
          onTap: onTap,
        ),
      );
}
