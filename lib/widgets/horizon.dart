import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'page_body.dart';

/// Accueil d'un espace : le ciel, le disque, puis le contenu.
///
/// En descendant, le ciel se replie pour laisser la place au contenu.
class SkyPage extends StatefulWidget {
  const SkyPage({
    super.key,
    required this.title,
    required this.child,
    this.ratio = 0,
    this.ratioLabel,
    this.trailing,
    this.actions = const [],
    this.compact = false,
  });

  final String title;

  /// Un ciel bas sur ordinateur, quand le menu est déjà au-dessus.
  final bool compact;

  /// Hauteur du disque, de 0 à 1, et ce qu'elle signifie.
  final double ratio;
  final String? ratioLabel;

  /// Information à droite du titre, ou dessous sur téléphone.
  final Widget Function(bool wide)? trailing;

  /// Boutons en haut à droite.
  final List<Widget> actions;

  /// Contenu qui défile.
  final Widget child;

  @override
  State<SkyPage> createState() => _SkyPageState();
}

class _SkyPageState extends State<SkyPage> {
  bool _folded = false;

  bool _onScroll(ScrollNotification scroll, double gain) {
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
      if (!_folded) setState(() => _folded = true);
    } else if (metrics.pixels <= 0 && _folded) {
      setState(() => _folded = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final low = wide && widget.compact;
    final open = low
        ? 72.0
        : wide
            ? 128.0
            : widget.compact
                ? 112.0
                : 150.0;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxHeight: constraints.maxHeight * .5),
                child: low ? _low(open) : _sky(wide, open),
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: NotificationListener<ScrollNotification>(
                  onNotification: (scroll) =>
                      !low && _onScroll(scroll, open - kToolbarHeight),
                  child: widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tout sur une ligne : le titre, l'information et les boutons.
  Widget _low(double height) => Container(
        height: height,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.frameAccent)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppTheme.sky,
          ),
        ),
        child: PageBody(
          maxWidth: 1240,
          child: Stack(
            children: [
              const Positioned(left: 24, bottom: 0, child: Sunrise(radius: 52)),
              Positioned.fill(
                left: 150,
                right: 12,
                child: Row(
                  children: [
                    Expanded(child: _title(26)),
                    if (widget.trailing != null) widget.trailing!(true),
                    const SizedBox(width: 8),
                    IconButtonTheme(
                      data: IconButtonThemeData(
                          style: IconButton.styleFrom(
                              foregroundColor: AppTheme.frameIcon)),
                      child: Row(children: widget.actions),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _sky(bool wide, double open) {
    final top = MediaQuery.paddingOf(context).top;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 550);
    const curve = Curves.easeInOutCubic;
    // Le disque pointe toujours un peu : même au premier jour, il se lève.
    final risen = .3 + .7 * widget.ratio;
    final radius = _folded
        ? 9.0
        : wide
            ? 68.0
            : 40.0;
    return AnimatedContainer(
      duration: duration,
      curve: curve,
      height: (_folded ? kToolbarHeight : open) + top,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.frameAccent)),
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
            // Sur téléphone, le disque laisse la gauche au texte.
            left: wide ? 140 - radius : null,
            right: wide ? null : 24,
            bottom: 2 * radius * (risen - 1),
            width: 2 * radius,
            height: 2 * radius,
            child: Semantics(
              label: widget.ratioLabel,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                    color: AppTheme.frameAccent, shape: BoxShape.circle),
              ),
            ),
          ),
          Positioned(
            left: wide ? 32 : 16,
            right: 116,
            top: top,
            height: kToolbarHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: wide
                  ? const Text('PRECO-POL',
                      style: TextStyle(
                          color: AppTheme.onFill,
                          fontSize: 18,
                          fontWeight: FontWeight.w600))
                  : _title(20),
            ),
          ),
          if (widget.actions.isNotEmpty)
            Positioned(
              top: top,
              right: wide ? 20 : 8,
              height: kToolbarHeight,
              child: IconButtonTheme(
                data: IconButtonThemeData(
                    style:
                        IconButton.styleFrom(foregroundColor: AppTheme.onFill)),
                child: Row(children: widget.actions),
              ),
            ),
          if (!_folded && wide)
            Positioned(left: 232, right: 400, bottom: 20, child: _title(30)),
          if (!_folded && widget.trailing != null)
            Positioned(
              left: wide ? null : 16,
              right: wide ? 24 : 120,
              width: wide ? 360 : null,
              top: top + kToolbarHeight,
              bottom: wide ? 12 : 16,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: wide ? Alignment.bottomRight : Alignment.bottomLeft,
                child: widget.trailing!(wide),
              ),
            ),
        ],
      ),
    );
  }

  Widget _title(double size) => Semantics(
        header: true,
        child: Text(widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: AppTheme.onFill,
                fontSize: size,
                fontWeight: FontWeight.w600,
                letterSpacing: -.6)),
      );
}

/// Ce qui attend une réponse, dans le ciel du formateur et de l'administrateur.
class SkyNote extends StatelessWidget {
  const SkyNote(this.text, {super.key, this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(text,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: onTap == null ? FontWeight.w400 : FontWeight.w600,
                  color: onTap == null
                      ? AppTheme.frameText
                      : AppTheme.frameAccent)),
        ),
      );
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
