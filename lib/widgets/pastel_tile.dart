import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tuile du tableau de bord : carte, liseré sarcelle à gauche et icône.
/// Au survol de la souris, elle remonte légèrement.
class PastelTile extends StatefulWidget {
  const PastelTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.color,
    this.onTap,
    this.titleFontSize = 14.5,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// Couleur de l'icône. Sarcelle par défaut.
  final Color? color;
  final VoidCallback? onTap;
  final double titleFontSize;

  @override
  State<PastelTile> createState() => _PastelTileState();
}

class _PastelTileState extends State<PastelTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final raised = _hover && widget.onTap != null;
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      transform: Matrix4.translationValues(0, raised ? -2 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        boxShadow: [
          BoxShadow(
            color: AppTheme.shadow,
            blurRadius: raised ? 20 : 8,
            offset: Offset(0, raised ? 8 : 2),
          ),
        ],
      ),
      child: Material(
        color: AppTheme.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          side: BorderSide(color: AppTheme.border),
        ),
        child: InkWell(
          onTap: widget.onTap,
          onHover: (value) => setState(() => _hover = value),
          child: Container(
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppTheme.focus, width: 3)),
            ),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.tint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(widget.icon,
                      color: widget.color ?? AppTheme.accent, size: 20),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: widget.titleFontSize,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                    height: 1.2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Flexible(
                  child: Text(
                    widget.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12, color: AppTheme.muted, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return widget.onTap == null
        ? tile
        : MergeSemantics(child: Semantics(button: true, child: tile));
  }
}
