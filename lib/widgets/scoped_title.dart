import 'package:flutter/material.dart';

import '../models/formation.dart';
import '../theme/app_theme.dart';

/// Titre d'une liste, avec la formation concernée s'il y en a une.
class ScopedTitle extends StatelessWidget {
  const ScopedTitle(this.title, {super.key, this.formation});

  final String title;
  final Formation? formation;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (formation != null)
            Text(formation!.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.frameAccent)),
        ],
      );
}
