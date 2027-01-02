import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../navigation/shell_nav.dart';
import '../utils/app_logger.dart';
import '../widgets/admin_questions.dart';
import '../widgets/page_body.dart';
import '../widgets/pill_tabs.dart';
import '../widgets/premium_contents_admin.dart';
import 'premium_admin_screen.dart';

/// Premium de l'administrateur : les abonnements et leurs offres, ce qui est
/// réservé, et les questions des abonnés.
class PremiumHubScreen extends StatefulWidget {
  const PremiumHubScreen({super.key});

  static const subscriptions = 0;
  static const contents = 1;
  static const questions = 2;

  /// Onglet affiché. Le tableau de bord le choisit avant d'ouvrir la page.
  static final ValueNotifier<int> tab = ValueNotifier<int>(subscriptions);

  @override
  State<PremiumHubScreen> createState() => _PremiumHubScreenState();
}

class _PremiumHubScreenState extends State<PremiumHubScreen> {
  int _waiting = 0;

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(_count);
    PremiumHubScreen.tab.addListener(_onTab);
    _count();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_count);
    PremiumHubScreen.tab
      ..removeListener(_onTab)
      ..value = PremiumHubScreen.subscriptions;
    super.dispose();
  }

  void _onTab() => setState(() {});

  Future<void> _count() async {
    try {
      final questions =
          await SharingService.instance?.adminQuestions() ?? const [];
      _show(questions.where((question) => !question.isAnswered).length);
    } on AccountException {
      return; // Hors ligne : le dernier nombre connu reste affiché.
    } catch (error, stackTrace) {
      logRecoverableError('premium_hub', error, stackTrace);
    }
  }

  void _show(int waiting) {
    if (!mounted) return;
    setState(() => _waiting = waiting);
    ShellNav.instance.facts.value = {
      ...ShellNav.instance.facts.value,
      'offres': MenuFact(
          text: waiting == 0
              ? null
              : '$waiting question${waiting > 1 ? 's' : ''} d\'abonnés sans '
                  'réponse.',
          pending: waiting),
    };
  }

  @override
  Widget build(BuildContext context) {
    final index = PremiumHubScreen.tab.value;
    final short = MediaQuery.sizeOf(context).width < 480;
    return Scaffold(
      appBar: AppBar(title: const Text('Premium')),
      body: Column(
        children: [
          PageBody(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                child: PillTabs(
                  labels: [
                    short ? 'Abonnés' : 'Abonnements',
                    'Contenus',
                    if (SharingService.instance != null)
                      _waiting == 0 ? 'Questions' : 'Questions · $_waiting',
                  ],
                  index: index,
                  onSelected: (i) => PremiumHubScreen.tab.value = i,
                ),
              ),
            ),
          ),
          Expanded(
            child: switch (index) {
              PremiumHubScreen.subscriptions =>
                const PremiumAdminScreen(embedded: true),
              PremiumHubScreen.contents =>
                const PageBody(child: PremiumContentsAdmin()),
              _ => PageBody(child: AdminQuestions(onWaiting: _show)),
            },
          ),
        ],
      ),
    );
  }
}
