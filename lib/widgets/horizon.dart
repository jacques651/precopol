import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/study_repository.dart';
import '../data/repositories/theme_path_repository.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'app_shell.dart';
import 'exam_date.dart';
import 'offline_banner.dart';
import 'reload_on_nav.dart';

/// Espace candidat : le ciel, le disque et le menu posé sur l'horizon, puis la
/// rubrique choisie.
///
/// Le disque se place au-dessus de la rubrique ouverte. Sa hauteur dit où en
/// est le programme du candidat.
class HorizonScaffold extends StatefulWidget {
  const HorizonScaffold({
    super.key,
    required this.sections,
    required this.pages,
  }) : assert(sections.length == pages.length);

  final List<NavSection> sections;
  final List<Widget> pages;

  /// Décalage du texte de l'accueil sur un écran large, à droite du disque.
  static double wideInset(double width) => width / 5 * 1.45;

  @override
  State<HorizonScaffold> createState() => _HorizonScaffoldState();
}

class _HorizonScaffoldState extends State<HorizonScaffold> {
  /// Une rubrique n'est chargée qu'à sa première ouverture.
  final _visited = <int>{};

  /// Rubriques où l'on est descendu : le ciel s'y replie, le menu reste.
  final _folded = <int>{};

  bool _onScroll(ScrollNotification scroll, int index, double gain) {
    if (scroll is! ScrollUpdateNotification ||
        scroll.depth != 0 ||
        scroll.metrics.axis != Axis.vertical) {
      return false;
    }
    final metrics = scroll.metrics;
    // Replier agrandit la page : il doit rester de quoi descendre, sinon elle
    // remonterait et le ciel s'ouvrirait de nouveau.
    if (metrics.pixels > 24 &&
        (scroll.scrollDelta ?? 0) > 0 &&
        metrics.maxScrollExtent > gain + 60) {
      if (_folded.add(index)) setState(() {});
    } else if (metrics.pixels <= 0 && _folded.remove(index)) {
      setState(() {});
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) {
        final pages = widget.pages;
        final index = nav.tab < pages.length ? nav.tab : 0;
        _visited.add(index);
        final size = MediaQuery.sizeOf(context);
        final theme = Theme.of(context);
        return Scaffold(
          body: LayoutBuilder(builder: (context, constraints) {
            final sky = _skyHeight(size, index);
            return Column(
              children: [
                _Horizon(
                  sections: widget.sections,
                  index: index,
                  height: _folded.contains(index) ? kToolbarHeight : sky,
                  folded: _folded.contains(index),
                  maxHeight: constraints.maxHeight * .55,
                ),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    // Le ciel porte déjà le titre : la barre des rubriques se
                    // retire, celle des pages ouvertes reste.
                    child: Theme(
                      data: theme.copyWith(
                          appBarTheme:
                              theme.appBarTheme.copyWith(toolbarHeight: 0)),
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (scroll) =>
                            _onScroll(scroll, index, sky - kToolbarHeight),
                        child: IndexedStack(
                          index: index,
                          children: [
                            for (var i = 0; i < pages.length; i++)
                              _visited.contains(i)
                                  ? pages[i]
                                  : const SizedBox.shrink(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
          bottomNavigationBar:
              size.width < AppShell.breakpoint ? const OfflineBanner() : null,
        );
      },
    );
  }

  static double _skyHeight(Size size, int index) => index == 0
      ? (size.height * .47).clamp(170, 440)
      : (size.height * .22).clamp(96, 200);
}

class _Horizon extends StatefulWidget {
  const _Horizon({
    required this.sections,
    required this.index,
    required this.height,
    required this.folded,
    required this.maxHeight,
  });

  final List<NavSection> sections;
  final int index;
  final double height;
  final bool folded;

  /// Plafond immédiat, même pendant l'animation : la barre des espaces et la
  /// bannière hors ligne prennent une partie de l'écran.
  final double maxHeight;

  @override
  State<_Horizon> createState() => _HorizonState();
}

class _HorizonState extends State<_Horizon>
    with ReloadOnNav<_Horizon, ({StudyLog log, double ratio})> {
  @override
  Future<({StudyLog log, double ratio})> fetch(AppState state) async {
    final user = state.user!.id;
    final log = await StudyRepository().load(user);
    final groups = await ThemePathRepository().load(
      userId: user,
      cycle: state.cycle ?? Cycle.officier,
      concoursType: state.concoursType,
    );
    var total = 0, done = 0;
    for (final group in groups) {
      for (final path in group.themes) {
        total += path.steps.length;
        done += path.done;
      }
    }
    return (log: log, ratio: total == 0 ? 0.0 : done / total);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    final wide = width >= 700;
    final home = widget.index == 0;
    final height = widget.height;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 550);
    const curve = Curves.easeInOutCubic;
    final ratio = data?.ratio ?? 0;
    // Le disque pointe toujours un peu : même au premier jour, il se lève.
    final risen = .3 + .7 * ratio;
    final radius = widget.folded
        ? 9.0
        : home
            ? height * (wide ? .4 : .28)
            : height * .26;
    final column = width / widget.sections.length;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Column(
        children: [
          ConstrainedBox(
              constraints: BoxConstraints(maxHeight: widget.maxHeight),
              child: AnimatedContainer(
                duration: duration,
                curve: curve,
                height: height + top,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: AppTheme.sky,
                  ),
                ),
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: duration,
                      curve: curve,
                      left: column * (widget.index + .5) - radius,
                      bottom: 2 * radius * (risen - 1),
                      width: 2 * radius,
                      height: 2 * radius,
                      child: Semantics(
                        label: 'Programme fait à ${(ratio * 100).round()} %',
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                              color: AppTheme.frameAccent,
                              shape: BoxShape.circle),
                        ),
                      ),
                    ),
                    Positioned(
                      left: wide ? 32 : 24,
                      right: 116,
                      top: top,
                      height: kToolbarHeight,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _title(wide, home),
                      ),
                    ),
                    if (home && !widget.folded)
                      Positioned(
                        left: wide ? HorizonScaffold.wideInset(width) : 24,
                        right: 16,
                        top: wide ? null : top + kToolbarHeight + 6,
                        bottom: wide ? height * .12 : null,
                        child: _countdown(wide, height),
                      ),
                  ],
                ),
              )),
          HorizonMenu(sections: widget.sections, index: widget.index),
        ],
      ),
    );
  }

  Widget _title(bool wide, bool home) {
    final state = context.watch<AppState>();
    final name = state.userName?.trim() ?? '';
    if (wide) {
      return const Text('PRECO-POL',
          style: TextStyle(
              color: AppTheme.onFill,
              fontSize: 18,
              fontWeight: FontWeight.w600));
    }
    return home
        ? Text('Bonjour ${name.isEmpty ? 'Candidat' : name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppTheme.frameText, fontSize: 15))
        : Semantics(
            header: true,
            child: Text(widget.sections[widget.index].label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: AppTheme.onFill,
                    fontSize: widget.folded ? 19 : 28,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.6)),
          );
  }

  Future<void> _editDate(DateTime? date) async {
    final user = context.read<AppState>().user;
    if (user == null) return;
    if (await editExamDate(context, user.id, date) && mounted) await reload();
  }

  Widget _countdown(bool wide, double height) {
    final log = data?.log;
    if (log == null) return const SizedBox.shrink();
    final state = context.watch<AppState>();
    final name = state.userName?.trim() ?? '';
    final date = log.examDate;
    final days = date == null ? null : daysBetween(DateTime.now(), date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (wide)
          Text('Bonjour ${name.isEmpty ? 'Candidat' : name}',
              style: const TextStyle(color: AppTheme.frameText, fontSize: 17)),
        if (days != null && days > 0)
          Semantics(
            button: true,
            label: '$days jour${days > 1 ? 's' : ''} avant le concours. '
                'Changer la date',
            excludeSemantics: true,
            onTap: () => _editDate(date),
            child: InkWell(
              onTap: () => _editDate(date),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('$days',
                        style: TextStyle(
                            color: AppTheme.onFill,
                            fontSize: (height * (wide ? .38 : .225))
                                .clamp(44, 170)
                                .toDouble(),
                            height: 1.1,
                            fontWeight: FontWeight.w400,
                            letterSpacing: wide ? -8 : -4)),
                    SizedBox(width: wide ? 22 : 14),
                    Text('jour${days > 1 ? 's' : ''} avant le concours',
                        style: TextStyle(
                            color: AppTheme.onFill, fontSize: wide ? 21 : 17)),
                  ],
                ),
              ),
            ),
          )
        else ...[
          const SizedBox(height: 6),
          Text(
              days == null
                  ? 'Quand a lieu votre concours\u00A0?'
                  : days == 0
                      ? 'C\'est aujourd\'hui. Bon courage !'
                      : 'La date de votre concours est passée.',
              style: TextStyle(
                  color: AppTheme.onFill,
                  fontSize: wide ? 38 : 27,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.6)),
          const SizedBox(height: 6),
          TextButton(
            style: TextButton.styleFrom(
                foregroundColor: AppTheme.frameAccent,
                padding: EdgeInsets.zero),
            onPressed: () => _editDate(date),
            child: Text(days == null ? 'Ajouter la date' : 'Changer la date'),
          ),
        ],
      ],
    );
  }
}

/// Les rubriques, sur la ligne d'horizon.
class HorizonMenu extends StatelessWidget {
  const HorizonMenu({super.key, required this.sections, required this.index});

  final List<NavSection> sections;

  /// Vide quand la page ouverte n'est dans aucune rubrique.
  final int? index;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return Material(
      color: AppTheme.frame,
      shape: const Border(top: BorderSide(color: AppTheme.frameAccent)),
      child: SizedBox(
        height: wide ? 60 : 52,
        child: Row(
          children: [
            for (final (i, section) in sections.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  label: section.label,
                  excludeSemantics: true,
                  onTap: () => ShellNav.instance.selectSection(i),
                  child: InkWell(
                    onTap: () => ShellNav.instance.selectSection(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          section.tabLabel ?? section.label,
                          style: TextStyle(
                            fontSize: wide ? 16 : 13,
                            color: i == index
                                ? AppTheme.onFill
                                : AppTheme.frameText,
                            fontWeight:
                                i == index ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Un disque qui se remplit de bas en haut. La valeur est écrite à côté.
class SunDisc extends StatelessWidget {
  const SunDisc({super.key, required this.value, this.size = 44});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: _DiscPainter(
              value.clamp(0, 1).toDouble(), AppTheme.sun, AppTheme.sunRing),
        ),
      );
}

class _DiscPainter extends CustomPainter {
  const _DiscPainter(this.value, this.fill, this.ring);

  final double value;
  final Color fill;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 1;
    if (value > 0) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(0, center.dy + radius - 2 * radius * value,
            size.width, size.height))
        ..drawCircle(center, radius, Paint()..color = fill)
        ..restore();
    }
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = value == 1 ? fill : ring);
  }

  @override
  bool shouldRepaint(_DiscPainter old) =>
      old.value != value || old.fill != fill || old.ring != ring;
}

/// Le disque à demi levé, pour les pages sans candidat.
class Sunrise extends StatelessWidget {
  const Sunrise({super.key, required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: .56,
            child: Container(
              width: 2 * radius,
              height: 2 * radius,
              decoration: const BoxDecoration(
                  color: AppTheme.frameAccent, shape: BoxShape.circle),
            ),
          ),
        ),
      );
}
