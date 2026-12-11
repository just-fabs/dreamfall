import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/farben.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/views_c.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Fix-Runde 4b: B21 (Waage-Gewicht zählbar) und B22 (Rohre kontrastreich,
/// laufender Pixel).

Future<State> _pump(
  WidgetTester tester,
  Puzzle p,
) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: minigameViewFor(p, scale: 2, onSolved: () {}, onFailed: () {}),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await dismissIntro(tester);
  await tester.pump(const Duration(milliseconds: 50));
  return tester.state(find.byWidgetPredicate((w) => w is MinigameView));
}

void main() {
  setUp(() => Sfx.out = SilentAudio());
  tearDown(() => animationenAusOverride = null);

  group('B21 Waage: Punkte am Gewicht', () {
    test('Punktmuster: Anzahl = Wert, getrennt vom Umriss und voneinander', () {
      for (var n = 1; n <= 9; n++) {
        final punkte = waagePunkte(n);
        expect(punkte.length, n, reason: 'Wert $n');
        expect(punkte.toSet().length, n, reason: 'keine doppelten Punkte');
        for (final (x, y) in punkte) {
          // Säckchen 14 × 14: Umriss bei 0 und 13, Punkte 2 × 2.
          expect(x, greaterThanOrEqualTo(2), reason: 'Abstand zum Umriss');
          expect(y, greaterThanOrEqualTo(2));
          expect(x + 2, lessThanOrEqualTo(12));
          expect(y + 2, lessThanOrEqualTo(12));
        }
        for (var i = 0; i < n; i++) {
          for (var j = i + 1; j < n; j++) {
            final a = punkte[i], b = punkte[j];
            final getrennt = (a.$1 - b.$1).abs() >= 3 || (a.$2 - b.$2).abs() >= 3;
            expect(getrennt, isTrue, reason: 'Punkte berühren sich nicht');
          }
        }
      }
    });

    for (final rang in [0, 1]) {
      testWidgets('Waage R$rang: gemalte Punkte = Gewicht', (tester) async {
        final p = createPuzzle(MinigameType.waage, rang, Random(3)) as WaagePuzzle;
        final state = await _pump(tester, p);
        final gemalt = (state as dynamic).gemalt as List<(int, int)>;
        // Links und rechts (ohne das gesuchte Gewicht) stehen gemalt.
        expect(
          gemalt.length,
          p.current.links.length + p.current.rechts.length,
        );
        for (final (wert, punkte) in gemalt) {
          expect(punkte, wert, reason: 'Punkte entsprechen dem Gewicht');
        }
        expect(
          gemalt.map((e) => e.$1).toList()..sort(),
          [...p.current.links, ...p.current.rechts]..sort(),
        );
      });
    }
  });

  group('B22 Rohre: Kontrast und laufender Pixel', () {
    test('Strom : leeres Rohr ≥ 3 : 1, Rohre heben sich vom Pergament ab', () {
      expect(
        KinderFarben.kontrast(rohrStromFarbe, rohrLeerFarbe),
        greaterThanOrEqualTo(3),
        reason: 'Leuchtdichte Strom : leer',
      );
      for (final brett in [const Color(0xFFEFDCB1), const Color(0xFFE6D3A3)]) {
        expect(
          KinderFarben.kontrast(rohrLeerFarbe, brett),
          greaterThanOrEqualTo(3),
          reason: 'leeres Rohr : Brett',
        );
      }
    });

    test('Laufender Pixel liegt im Rohr und wandert', () {
      const c = 24.0;
      const mask = rohrW | rohrO | rohrS;
      final a = rohrLaufPixel(mask, c, 0);
      final b = rohrLaufPixel(mask, c, 5);
      expect(a.length, 3, reason: 'ein Pixel je offenem Arm');
      expect(a, isNot(b));
      for (var k = 0; k < 11; k++) {
        for (final (x, y) in rohrLaufPixel(mask, c, k)) {
          expect(x, inInclusiveRange(0, c - 2));
          expect(y, inInclusiveRange(0, c - 2));
        }
      }
    });

    RohrePuzzle geloest() {
      final p = createPuzzle(MinigameType.rohre, 0, Random(1)) as RohrePuzzle;
      for (var i = 0; i < p.mask.length; i++) {
        p.mask[i] = p.loesung[i];
      }
      return p;
    }

    testWidgets('Der Pixel bewegt sich mit der Zeit', (tester) async {
      animationenAusOverride = false;
      final state = await _pump(tester, geloest());
      final d = state as dynamic;
      final schritte = <int>{};
      for (var i = 0; i < 12; i++) {
        schritte.add(d.laufSchritt(d.t as double) as int);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(schritte.length, greaterThan(3), reason: 'Pixel läuft');
    });

    testWidgets('Bei „Animationen entfernen“ steht er ruhig', (tester) async {
      animationenAusOverride = true;
      final state = await _pump(tester, geloest());
      final d = state as dynamic;
      for (var i = 0; i < 5; i++) {
        expect(d.laufSchritt(d.t as double), 0);
        await tester.pump(const Duration(milliseconds: 300));
      }
    });
  });

  group('B20 Hilfe-Knopf', () {
    testWidgets('Hilfe mindestens 48 dp hoch bei s = 2', (tester) async {
      final p = createPuzzle(MinigameType.rohre, 0, Random(1));
      await _pump(tester, p);
      final r = tester.getRect(find.byKey(const ValueKey('hilfe')));
      expect(r.height, greaterThanOrEqualTo(48));
      expect(r.width, greaterThanOrEqualTo(48));
      expect(hilfeKnopfHoehe(3), 19);
    });
  });
}
