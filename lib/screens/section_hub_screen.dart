import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../widgets/header_banner.dart';
import '../widgets/page_body.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/tile_grid.dart';

/// Page d'une rubrique : une tuile par fonction.
class SectionHubScreen extends StatelessWidget {
  const SectionHubScreen({
    super.key,
    required this.section,
    required this.tagline,
  });

  /// Position de la rubrique dans le menu de l'espace courant.
  final int section;
  final String tagline;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final data = sectionsFor(state.isAdmin
        ? UserRole.admin
        : state.isFormateur
            ? UserRole.formateur
            : UserRole.candidat)[section];
    return Scaffold(
      appBar: AppBar(title: Text(data.label)),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            HeaderBanner(icon: data.icon, title: data.label, tagline: tagline),
            const SizedBox(height: 16),
            TileGrid(
              children: [
                for (final item in data.items)
                  PastelTile(
                    icon: item.icon,
                    title: item.label,
                    subtitle: item.subtitle,
                    onTap: () => ShellNav.instance.open(item, section: section),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
