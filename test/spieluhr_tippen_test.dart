import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Mittelpunkte der GEZEICHNETEN Tasten in Bühnen-px – Kopie der Zahlen aus
/// `_SpieluhrState._pad` (views_a.dart). Ändert sich die Zeichnung, muss
/// dieser Test mit.
(double, double) _mitteGezeichnet(int pads, int i) {
  const p4 = [(22.0, 70.0), (66.0, 70.0), (22.0, 116.0), (66.0, 116.0)];
  const p5 = [
    (20.0, 72.0),
    (50.0, 72.0),
    (80.0, 72.0),
    (35.0, 104.0),
    (65.0, 104.0),
  ];
  return pads == 5
      ? (p5[i].$1 + 14, p5[i].$2 + 14)
      : (p4[i].$1 + 20, p4[i].$2 + 20);
}

class _Szene {
  _Szene(this.tester, this.p, this.scale);
  final WidgetTester tester;
  final SpieluhrPuzzle p;
  final double scale;
  bool solved = false;

  /// Bildschirmpunkt der gezeichneten Tastenmitte. Ausgangspunkt ist das
  /// unsichtbare „pergament“-Widget (Bühne x = 6, y = 33), nicht die
  /// Tipp-Widgets selbst – so wird Zeichnung gegen Trefferfläche geprüft.
  Offset mitte(int i) {
    final perg = tester.getTopLeft(find.byKey(const ValueKey('pergament')));
    final (mx, my) = _mitteGezeichnet(p.pads, i);
    return Offset(
      perg.dx + (mx - 6) * scale,
      perg.dy + (my - 33) * scale,
    );
  }

  Future<void> tipp(int i, {int ms = 120}) async {
    await tester.tapAt(mitte(i));
    await tester.pump(Duration(milliseconds: ms));
  }

  Future<void> aufEingabe() async {
    for (var k = 0; k < 400 && find.text('Jetzt du!').evaluate().isEmpty; k++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Jetzt du!'), findsOneWidget, reason: 'hängt im Vorspiel');
  }
}

Future<_Szene> _starte(
  WidgetTester tester,
  SpieluhrPuzzle p, {
  required double scale,
  Size dp = const Size(360, 800),
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = dp * 3;
  addTearDown(tester.view.reset);
  final szene = _Szene(tester, p, scale);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: minigameViewFor(
          p,
          scale: scale,
          onSolved: () => szene.solved = true,
          onFailed: () {},
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await dismissIntro(tester);
  return szene;
}

void main() {
  late SilentAudio audio;
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
  });
  tearDown(() => Sfx.out = SilentAudio());

  for (final scale in [2.0, 3.0]) {
    for (final rang in [0, 5, 6]) {
      testWidgets(
        'Tipps auf die gezeichneten Tastenmitten (Zoom $scale, R$rang, '
        '360×800 dp): richtige Melodie → nie „wrong“, Spiel wird gelöst',
        (tester) async {
          final p = SpieluhrPuzzle.generate(rang, Random(rang + 1));
          final s = await _starte(tester, p, scale: scale);
          var runden = 0;
          while (!p.solved) {
            expect(++runden, lessThan(20), reason: 'Endlosschleife');
            await s.aufEingabe();
            final melodie = List<int>.of(p.sequence.take(p.round));
            for (final pad in melodie) {
              await s.tipp(pad);
              expect(p.mistakes, 0, reason: 'Tipp auf Taste $pad = falsch');
            }
          }
          expect(p.rounds, p.sequence.length);
          await tester.pump(const Duration(seconds: 2));
          expect(s.solved, isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    '30 schnelle Tipps (40 ms, wild verteilt) → keine Exception; danach '
    'reagiert die Spieluhr noch und die nächste Runde läuft',
    (tester) async {
      final p = SpieluhrPuzzle.generate(5, Random(3));
      final s = await _starte(tester, p, scale: 2);
      final rng = Random(7);
      for (var k = 0; k < 30; k++) {
        await tester.tapAt(s.mitte(rng.nextInt(p.pads)));
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(tester.takeException(), isNull);
      // Nicht hängen geblieben: Vorspiel endet, dann zählt die Eingabe.
      await s.aufEingabe();
      audio.played.clear();
      final vorher = p.round;
      final fehler = p.mistakes;
      for (final pad in p.sequence.take(p.round)) {
        await s.tipp(pad);
      }
      expect(p.mistakes, fehler);
      expect(p.round, vorher + 1, reason: 'Runde nicht geschafft');
      // Jede Taste hat ihren Ton gespielt (Tasten reagieren).
      expect(
        audio.played.where((x) => x.name.startsWith('note')).length,
        greaterThanOrEqualTo(vorher),
      );
      // Und die folgende Runde wird wieder vorgespielt.
      await s.aufEingabe();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tipps im Vorspiel und in der Pause davor werden ignoriert und '
    'verschieben die Eingabeposition nicht',
    (tester) async {
      final p = SpieluhrPuzzle.generate(0, Random(2));
      final s = await _starte(tester, p, scale: 2);
      // sofort nach „Los!“: Vorspiel läuft
      for (var k = 0; k < 5; k++) {
        await s.tipp((p.sequence[0] + 1) % 4, ms: 30);
      }
      expect(p.mistakes, 0);
      expect(p.inputPos, 0);
      await s.aufEingabe();
      await s.tipp(p.sequence[0]);
      expect(p.round, 2);
      // Tipp in der 0,4-s-Pause vor dem nächsten Vorspiel: ignoriert
      await s.tipp((p.sequence[0] + 1) % 4, ms: 30);
      expect(p.mistakes, 0);
      expect(p.inputPos, 0);
    },
  );

  testWidgets(
    'ein einzelner Tipp löst genau einen Pad-Ton aus (kein Doppelzählen)',
    (tester) async {
      final p = SpieluhrPuzzle.generate(0, Random(4));
      final s = await _starte(tester, p, scale: 2);
      await s.aufEingabe();
      audio.played.clear();
      await s.tipp(p.sequence[0]);
      expect(
        audio.played.where((x) => x.name.startsWith('note')).length,
        1,
      );
      expect(p.round, 2);
    },
  );
}
