import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Carte de l'accueil et du profil.
class StudyCard extends StatelessWidget {
  const StudyCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(padding: const EdgeInsets.all(18), child: child),
      );
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.ink));
}

/// Icône sur fond clair.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppTheme.tint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: color ?? AppTheme.accent),
      );
}

/// Taux de réussite d'un thème. Sans [rate], le thème n'est pas commencé.
class RateBar extends StatelessWidget {
  const RateBar({super.key, required this.label, required this.rate});

  final String label;
  final double? rate;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(label, style: TextStyle(color: AppTheme.ink))),
              const SizedBox(width: 12),
              Text(rate == null ? '·' : '${rate!.round()} %',
                  style: TextStyle(
                      color: AppTheme.ink,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (rate ?? 0) / 100,
              minHeight: 8,
              backgroundColor: AppTheme.surfaceAlt,
            ),
          ),
        ],
      );
}
