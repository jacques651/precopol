import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/theme/app_theme.dart';
import 'package:police_concours_bf/widgets/weave.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
}

void main() {
  tearDown(() => AppTheme.isDark = false);

  test('chaque thème garde son motif, même ajouté par l\'administrateur', () {
    expect({for (var id = 1; id <= 5; id++) Motif.of(id)}, hasLength(5));
    expect(Motif.of(6), Motif.of(1));
    expect(Motif.of(1234), Motif.of(1234));
  });

  test('les motifs se distinguent de leur fond', () {
    for (final motif in Motif.all) {
      expect(_contrast(motif.ground, motif.yarn), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('les tissus se dessinent à toutes les tailles, sans être lus',
      (tester) async {
    final semantics = tester.ensureSemantics();
    for (final dark in [false, true]) {
      AppTheme.isDark = dark;
      for (final width in [1.0, 320.0, 1920.0]) {
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: width,
              child: Column(
                children: [
                  WeaveLoom.sample(height: 120),
                  const WeaveLoom(bands: [], height: 40),
                  for (final value in [-1.0, 0.0, .4, 1.0, 2.0])
                    WeaveBand(motif: Motif.of(3), value: value),
                  WeaveDay(motif: Motif.of(2), height: 20),
                  const WeaveDay(motif: null, height: 20),
                  const WeaveEdge(),
                ],
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
    expect(find.semantics.byLabel(RegExp('.+')), findsNothing);
    semantics.dispose();
  });
}
