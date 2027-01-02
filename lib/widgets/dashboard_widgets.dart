import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'study_widgets.dart';

/// Nombre avec une espace entre les milliers.
String grouped(int value) => value
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '\u00a0');

/// Un chiffre clé. Sans [value], il n'est pas connu.
class FigureCard extends StatelessWidget {
  const FigureCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
    this.good = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final String detail;

  /// Le détail est une bonne nouvelle.
  final bool good;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width < 600;
    return Semantics(
      container: true,
      button: onTap != null,
      child: _edge(Card(
        margin: const EdgeInsets.only(left: 3),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Row(
              children: [
                if (!small) ...[IconTile(icon), const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: TextStyle(
                              fontSize: 12.5,
                              height: 1.3,
                              letterSpacing: 0,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.muted)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(value ?? '·',
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: small ? 21 : 24,
                                height: 1.2,
                                letterSpacing: -.4,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                      ),
                      Text(detail,
                          style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              letterSpacing: 0,
                              fontWeight:
                                  good ? FontWeight.w600 : FontWeight.w400,
                              color: good ? AppTheme.success : AppTheme.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      )),
    );
  }

  /// Le liseré de gauche suit l'arrondi de la carte.
  static Widget _edge(Widget card) => Stack(
        fit: StackFit.passthrough,
        children: [
          const Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 24,
            child: DecoratedBox(
              decoration: BoxDecoration(
                  color: AppTheme.focus,
                  borderRadius:
                      BorderRadius.horizontal(left: Radius.circular(16))),
            ),
          ),
          card,
        ],
      );
}

/// Un cadre du tableau de bord.
class DashPanel extends StatelessWidget {
  const DashPanel(
      {super.key, required this.title, this.trailing, required this.children});

  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                // En grands caractères, le second passe à la ligne.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Semantics(header: true, child: CardTitle(title)),
                    ),
                    if (trailing != null) trailing!,
                  ],
                ),
              ),
              ...children,
            ],
          ),
        ),
      );
}

/// Filet entre deux lignes d'un cadre.
Widget _line(bool first, Widget child) => DecoratedBox(
      decoration: BoxDecoration(
          border:
              first ? null : Border(top: BorderSide(color: AppTheme.border))),
      child: child,
    );

/// Une tâche et son nombre. Sans [count], il n'est pas connu.
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
    this.first = false,
  });

  final IconData icon;
  final String label;
  final int? count;
  final VoidCallback onTap;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    final waiting = count != null && count > 0;
    final color = waiting ? AppTheme.accent : AppTheme.muted;
    final wide = MediaQuery.sizeOf(context).width >= 960;
    return _line(
      first,
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: wide ? 38 : 48),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 14,
                            letterSpacing: 0,
                            color: waiting ? AppTheme.ink : AppTheme.muted))),
                const SizedBox(width: 8),
                Container(
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  alignment: Alignment.center,
                  decoration: waiting
                      ? BoxDecoration(
                          color: AppTheme.fill,
                          borderRadius: BorderRadius.circular(99))
                      : null,
                  child: Text(count == null ? '·' : '$count',
                      style: TextStyle(
                          fontSize: 12.5,
                          letterSpacing: 0,
                          fontWeight:
                              waiting ? FontWeight.w700 : FontWeight.w500,
                          color: waiting ? AppTheme.onFill : AppTheme.muted)),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right, size: 18, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un événement récent et le moment où il a eu lieu.
class EventRow extends StatelessWidget {
  const EventRow({
    super.key,
    required this.icon,
    required this.text,
    required this.when,
    this.onTap,
    this.first = false,
  });

  final IconData icon;
  final String text;
  final String when;
  final VoidCallback? onTap;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: AppTheme.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text,
                    maxLines: wide ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        letterSpacing: 0,
                        color: AppTheme.ink)),
                Text(when,
                    style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        letterSpacing: 0,
                        color: AppTheme.muted)),
              ],
            ),
          ),
        ],
      ),
    );
    return _line(
      first,
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          // Sur ordinateur, la phrase coupée se lit en entier au survol.
          child: wide
              ? Tooltip(message: text, excludeFromSemantics: true, child: row)
              : row,
        ),
      ),
    );
  }
}

/// Une étape à faire, ou déjà faite.
class StepRow extends StatelessWidget {
  const StepRow({
    super.key,
    required this.number,
    required this.title,
    required this.detail,
    required this.action,
    required this.onTap,
    this.done = false,
    this.next = false,
  });

  final int number;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;
  final bool done;

  /// La première qui reste : son bouton est le plus visible.
  final bool next;

  @override
  Widget build(BuildContext context) => _line(
        number == 1,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Semantics(
                label: done ? 'Étape $number, faite' : 'Étape $number',
                excludeSemantics: true,
                child: Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done ? AppTheme.fill : null,
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: done ? AppTheme.fill : AppTheme.accent,
                        width: 1.5),
                  ),
                  child: done
                      ? const Icon(Icons.check,
                          size: 17, color: AppTheme.onFill)
                      : Text('$number',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.accent)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 14,
                            letterSpacing: 0,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink)),
                    Text(detail,
                        style: TextStyle(
                            fontSize: 12.5,
                            letterSpacing: 0,
                            color: AppTheme.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              next
                  ? FilledButton(
                      onPressed: onTap,
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 40)),
                      child: Text(action))
                  : TextButton(
                      onPressed: onTap, child: Text(done ? 'Revoir' : action)),
            ],
          ),
        ),
      );
}

typedef WeekBar = ({String label, int value, String hint});

/// Une valeur par semaine. La dernière barre, la semaine en cours, est pleine
/// et porte sa valeur ; les autres la donnent au survol ou au toucher.
class WeekBars extends StatelessWidget {
  const WeekBars({super.key, required this.bars, this.height = 164});

  final List<WeekBar> bars;
  final double height;

  /// Haut de l'échelle : un nombre rond, dont la moitié est entière.
  static int top(int highest) {
    var unit = 1;
    while (true) {
      for (final step in const [2, 4, 10]) {
        if (highest <= step * unit) return step * unit;
      }
      unit *= 10;
    }
  }

  @override
  Widget build(BuildContext context) {
    const line = 16.0;
    final highest = bars.fold(0, (n, bar) => bar.value > n ? bar.value : n);
    final scale = top(highest);
    // La place de la valeur au-dessus d'une barre qui touche le haut.
    const head = 12.0;
    final plot = height - head - 22;
    final small = TextStyle(
        fontSize: 11,
        height: 1.2,
        letterSpacing: 0,
        color: AppTheme.muted,
        fontFeatures: const [FontFeature.tabularFigures()]);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: head - line / 2),
                child: SizedBox(
                  height: plot + line,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final value in [scale, scale ~/ 2, 0])
                        SizedBox(
                            height: line,
                            child: Center(
                                widthFactor: 1,
                                child: Text(grouped(value), style: small))),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Stack(
                children: [
                  for (final part in const [0.0, .5, 1.0])
                    Positioned(
                      left: 0,
                      right: 0,
                      top: head + plot * part,
                      child: Container(height: 1, color: AppTheme.border),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, bar) in bars.indexed)
                        Expanded(
                            child: _bar(bar, i == bars.length - 1,
                                plot * bar.value / scale, plot + head, small)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(
          WeekBar bar, bool last, double size, double base, TextStyle small) =>
      Semantics(
        label: bar.hint,
        excludeSemantics: true,
        child: Tooltip(
          message: bar.hint,
          excludeFromSemantics: true,
          triggerMode: TooltipTriggerMode.tap,
          child: Column(
            children: [
              SizedBox(
                height: base,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  clipBehavior: Clip.none,
                  children: [
                    // Toute la colonne répond au survol.
                    const SizedBox.expand(
                        child: ColoredBox(color: Colors.transparent)),
                    FractionallySizedBox(
                      widthFactor: .56,
                      child: Container(
                        height: size,
                        constraints: const BoxConstraints(maxWidth: 24),
                        decoration: BoxDecoration(
                          color: last
                              ? AppTheme.focus
                              : Color.alphaBlend(
                                  AppTheme.focus.withValues(alpha: .55),
                                  AppTheme.card),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                      ),
                    ),
                    if (last && bar.value > 0)
                      Positioned(
                        bottom: size + 1,
                        left: -24,
                        right: -24,
                        child: Text(grouped(bar.value),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.visible,
                            style: small.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(bar.label,
                    maxLines: 1,
                    style: last ? small.copyWith(color: AppTheme.ink) : small),
              ),
            ],
          ),
        ),
      );
}

/// Un raccourci.
class QuickAction extends StatelessWidget {
  const QuickAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppTheme.card,
          foregroundColor: AppTheme.accent,
          side: BorderSide(color: AppTheme.border),
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          textStyle: const TextStyle(
              fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
}
