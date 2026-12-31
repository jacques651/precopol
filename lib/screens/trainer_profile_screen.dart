import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    await state.setFormateurName(_name.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Nom enregistré.')));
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
                  // Avec un compte, l'administration a validé ce nom.
                  if (account != null) ...[
                    Text(
                        state.formateurName.isEmpty
                            ? account.name
                            : state.formateurName,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink)),
                    const SizedBox(height: 4),
                    Text(
                        'Nom validé par l\'administration. Contactez-la pour '
                        'le changer.',
                        style: TextStyle(color: AppTheme.muted, height: 1.4)),
                  ] else ...[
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
