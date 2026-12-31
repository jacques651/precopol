import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Un motif tissé, inspiré du Faso Dan Fani. Chaque thème garde le sien.
class Motif {
  const Motif._(this._rows, this.ground, this.yarn);

  final List<String> _rows;
  final Color ground;
  final Color yarn;

  static const List<Motif> all = [
    Motif._([
      '1000000001', '0100000010', '0010000100', '0001001000', '0000110000', //
      '0000110000', '0001001000', '0010000100', '0100000010', '1000000001',
    ], AppTheme.fill, AppTheme.clothCotton),
    Motif._([
      '1100000011', '0110000110', '0011001100', '0001111000', '0000110000', //
      '1100000011', '0110000110', '0011001100', '0001111000', '0000110000',
    ], AppTheme.clothIndigo, AppTheme.clothCotton),
    Motif._([
      '0000110000', '0000110000', '0011111100', '0011111100', '0000110000', //
      '0000110000', '1100000011', '1100000011', '1100000011', '1100000011',
    ], AppTheme.clothOchre, AppTheme.clothBrown),
    Motif._([
      '1111100000', '1111100000', '1111100000', '1111100000', '1111100000', //
      '0000011111', '0000011111', '0000011111', '0000011111', '0000011111',
    ], AppTheme.clothBrick, AppTheme.clothCotton),
    Motif._([
      '1111111111', '0000000000', '1111111111', '1111111111', '0000000000', //
      '0000000000', '1111111111', '0000000000', '0101010101', '1010101010',
    ], AppTheme.focus, AppTheme.frame),
  ];

  static Motif of(int id) => all[(id - 1) % all.length];

  /// Dessine le motif dans [area], par carreaux de [cell].
  void paint(Canvas canvas, Rect area, double cell, {double opacity = 1}) {
    if (area.isEmpty) return;
    canvas.save();
    canvas.clipRect(area);
    canvas.drawRect(
        area, Paint()..color = ground.withValues(alpha: ground.a * opacity));
    final threads = Path();
    final weft = Path();
    final lines = (area.height / cell).ceil();
    final columns = (area.width / cell).ceil();
    for (var y = 0; y < lines; y++) {
      final row = _rows[y % _rows.length];
      final top = area.top + y * cell;
      var x = 0;
      while (x < columns) {
        if (row[x % row.length] == '0') {
          x++;
          continue;
        }
        final start = x;
        while (x < columns && row[x % row.length] == '1') {
          x++;
        }
        threads.addRect(Rect.fromLTWH(
            area.left + start * cell, top, (x - start) * cell, cell));
      }
      weft.addRect(Rect.fromLTWH(area.left, top + cell - 1, area.width, 1));
    }
    canvas.drawPath(
        threads, Paint()..color = yarn.withValues(alpha: yarn.a * opacity));
    canvas.drawPath(weft, Paint()..color = AppTheme.clothShade);
    canvas.restore();
  }
}

/// Avancement d'un thème : la partie faite est tissée, le motif à venir se
/// devine sous les fils. La valeur est toujours écrite à côté.
class WeaveBand extends StatelessWidget {
  const WeaveBand({
    super.key,
    required this.motif,
    required this.value,
    this.height = 52,
  });

  final Motif motif;
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => _Cloth(
        height: height,
        painter: _BandPainter(
          motif: motif,
          value: value.clamp(0, 1),
          warp: AppTheme.warp,
          thread: AppTheme.warpThread,
        ),
      );
}

/// Petit carré de tissu, ou de fils nus tant que ce n'est pas fait.
class WeaveSwatch extends StatelessWidget {
  const WeaveSwatch({
    super.key,
    required this.motif,
    this.done = true,
    this.size = 48,
  });

  final Motif motif;
  final bool done;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: size,
          child: _Cloth(
            height: size,
            painter: _SwatchPainter(
              motif: done ? motif : null,
              cell: size / 10,
              warp: AppTheme.warp,
              thread: AppTheme.warpThread,
            ),
          ),
        ),
      );
}

/// Un jour de la semaine : ses bandes se touchent pour former un tissu.
class WeaveDay extends StatelessWidget {
  const WeaveDay({super.key, required this.motif, this.height = 88});

  /// Vide tant que la journée n'est pas validée.
  final Motif? motif;
  final double height;

  @override
  Widget build(BuildContext context) => _Cloth(
        height: height,
        painter: _SwatchPainter(
          motif: motif,
          cell: 4.5,
          warp: AppTheme.warp,
          thread: AppTheme.warpThread,
        ),
      );
}

/// Lisière tissée : la signature de PRECO-POL sur le cadre sombre.
class WeaveEdge extends StatelessWidget {
  const WeaveEdge({super.key, this.height = 10});

  final double height;

  @override
  Widget build(BuildContext context) =>
      _Cloth(height: height, painter: const _EdgePainter());
}

/// Le métier à tisser : une bande par thème, qui descend avec l'avancement.
class WeaveLoom extends StatelessWidget {
  const WeaveLoom({super.key, required this.bands, this.height});

  final List<({Motif motif, double value})> bands;

  /// Sans hauteur, le métier remplit la place donnée.
  final double? height;

  /// Un métier d'exemple, pour les pages sans candidat.
  WeaveLoom.sample({super.key, this.height})
      : bands = [
          for (final (i, value) in const [.85, .55, .7, .38, .6].indexed)
            (motif: Motif.all[i], value: value),
        ];

  @override
  Widget build(BuildContext context) =>
      _Cloth(height: height, painter: _LoomPainter(bands));
}

class _Cloth extends StatelessWidget {
  const _Cloth({required this.painter, this.height});

  final CustomPainter painter;
  final double? height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: ClipRect(
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: CustomPaint(painter: painter),
            ),
          ),
        ),
      );
}

class _BandPainter extends CustomPainter {
  const _BandPainter({
    required this.motif,
    required this.value,
    required this.warp,
    required this.thread,
  });

  final Motif motif;
  final double value;
  final Color warp;
  final Color thread;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final cell = size.height / 10;
    canvas.drawRect(all, Paint()..color = warp);
    motif.paint(canvas, all, cell, opacity: .34);
    final lines = Path();
    for (var y = 2.5; y < size.height; y += 5) {
      lines.addRect(Rect.fromLTWH(0, y, size.width, 1));
    }
    canvas.drawPath(lines, Paint()..color = thread);
    if (value <= 0) return;
    final width = size.width * value;
    motif.paint(canvas, Rect.fromLTWH(0, 0, width, size.height), cell);
    if (value < 1) {
      canvas.drawRect(Rect.fromLTWH(width, 0, 4, size.height),
          Paint()..color = AppTheme.loomWood);
    }
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.motif != motif ||
      old.value != value ||
      old.warp != warp ||
      old.thread != thread;
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter({
    required this.motif,
    required this.cell,
    required this.warp,
    required this.thread,
  });

  final Motif? motif;
  final double cell;
  final Color warp;
  final Color thread;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final cloth = motif;
    if (cloth != null) {
      cloth.paint(canvas, all, cell);
      return;
    }
    canvas.drawRect(all, Paint()..color = warp);
    final lines = Path();
    for (var x = 2.5; x < size.width; x += 5) {
      lines.addRect(Rect.fromLTWH(x, 0, 1, size.height));
    }
    canvas.drawPath(lines, Paint()..color = thread);
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.motif != motif ||
      old.cell != cell ||
      old.warp != warp ||
      old.thread != thread;
}

class _EdgePainter extends CustomPainter {
  const _EdgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const width = 50.0;
    for (var i = 0; i * width < size.width; i++) {
      Motif.all[i % Motif.all.length].paint(
          canvas,
          Rect.fromLTWH(i * width, 0, math.min(width, size.width - i * width),
              size.height),
          size.height / 5);
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => false;
}

class _LoomPainter extends CustomPainter {
  const _LoomPainter(this.bands);

  final List<({Motif motif, double value})> bands;

  static const double _beam = 14;

  /// Les premiers rangs sont toujours montés : ils montrent chaque motif.
  static const double _start = .1;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTheme.frame);
    if (bands.isNotEmpty) {
      final count = math.max(
          bands.length, bands.length * (size.width / 66 / bands.length).ceil());
      final width = size.width / count;
      final cell = width / 10;
      final room = size.height - _beam;
      final warp = Path();
      for (var i = 0; i < count; i++) {
        final band = bands[i % bands.length];
        final x = i * width;
        final strip = Rect.fromLTWH(x + 1, _beam, width - 2, room);
        band.motif.paint(canvas, strip, cell, opacity: .32);
        for (var t = x + 4; t < x + width - 2; t += 5) {
          warp.addRect(Rect.fromLTWH(t, _beam, 1, room));
        }
      }
      canvas.drawPath(warp, Paint()..color = AppTheme.frameThread);
      for (var i = 0; i < count; i++) {
        final band = bands[i % bands.length];
        final x = i * width;
        final value = _start + (1 - _start) * band.value.clamp(0, 1);
        final woven = Rect.fromLTWH(x + 1, _beam, width - 2, room * value);
        band.motif.paint(canvas, woven, cell);
        canvas.drawRect(Rect.fromLTWH(x + width - 6, _beam, 5, woven.height),
            Paint()..color = AppTheme.clothShade);
        if (value < 1) {
          canvas.drawRect(Rect.fromLTWH(x + 1, woven.bottom, width - 2, 3),
              Paint()..color = AppTheme.clothCotton);
        }
      }
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, _beam),
        Paint()..color = AppTheme.loomWood);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 4),
        Paint()..color = AppTheme.loomWoodLight);
  }

  @override
  bool shouldRepaint(_LoomPainter old) {
    if (old.bands.length != bands.length) return true;
    for (var i = 0; i < bands.length; i++) {
      if (old.bands[i] != bands[i]) return true;
    }
    return false;
  }
}
