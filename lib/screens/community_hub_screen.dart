import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/header_banner.dart';
import '../widgets/pastel_tile.dart';
import 'aide_screen.dart';
import 'forum_screen.dart';
import 'groups_screen.dart';

class CommunityHubScreen extends StatelessWidget {
  const CommunityHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Communauté')),
      backgroundColor: AppTheme.surface,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: <Widget>[
          const HeaderBanner(
            title: 'Communauté',
            tagline: 'Forum général et échanges utiles',
            subtitle:
                'La communauté générale est distincte des forums privés de '
                'session afin de préserver le contexte pédagogique.',
          ),
          const SizedBox(height: 18),
          _differenceCard(),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.92,
            children: <Widget>[
              PastelTile(
                icon: Icons.forum_outlined,
                title: 'Forum général',
                subtitle: 'Discussions ouvertes à la communauté',
                color: AppTheme.navy,
                onTap: () => _push(context, const ForumScreen()),
              ),
              PastelTile(
                icon: Icons.groups_outlined,
                title: 'Forums de session',
                subtitle: 'Groupes privés réservés aux membres validés',
                color: AppTheme.indigo,
                onTap: () => _push(context, const GroupsScreen()),
              ),
              PastelTile(
                icon: Icons.rule_outlined,
                title: 'Règles et modération',
                subtitle: 'Comprendre le cadre de participation',
                color: AppTheme.accent,
                onTap: () => _push(context, const AideScreen()),
              ),
              PastelTile(
                icon: Icons.school_outlined,
                title: 'Usage recommandé',
                subtitle: 'Séparer entraide générale et formation privée',
                color: AppTheme.success,
                onTap: () => _push(context, const AideScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _differenceCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.navy.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Deux espaces complémentaires',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 12),
          _line(
            title: 'Forum général',
            description: 'entraide, questions ouvertes, échanges larges.',
          ),
          const SizedBox(height: 10),
          _line(
            title: 'Forum privé de session',
            description: 'annonces, cours, corrigés et suivi d’un formateur.',
          ),
        ],
      ),
    );
  }

  Widget _line({required String title, required String description}) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(color: AppTheme.ink, height: 1.45),
        children: <InlineSpan>[
          TextSpan(
            text: '$title : ',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          TextSpan(text: description),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}
