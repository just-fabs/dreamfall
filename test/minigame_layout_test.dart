import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/views_b.dart';
import 'package:dreamfall/ui/minigames/views_c.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Layout der vier neuen Minigames und des Code-Knackers (Spec 8.1, 8.8):
/// Tippziele je Rang, Lage im Pergament, 5×5-Symbole, Semantik, Auflösung.

const _stufen = [3.0, 2.0];

/// Bildkante für die Stein-Pixeltests (graue Fläche, Stein oben links).
const _steinB = 16;

/// Zeichnet Stein [farbe] (Kante [n]) auf 16 × 16 px grauen Grund (RGBA).
Future<Uint8List> _steinBild(WidgetTester tester, int farbe, int n) async {
  final bytes = await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final g = Px(ui.Canvas(rec));
    g.rect(0, 0, _steinB, _steinB, hex('#a0a0a0'));
    zeichneCodeStein(g, 0, 0, farbe, n: n);
    g.flush();
    final img = await rec.endRecording().toImage(_steinB, _steinB);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

int _rgb(int r, int g, int b) => (r << 16) | (g << 8) | b;

int _pixel(Uint8List d, int x, int y) {
  final i = (y * _steinB + x) * 4;
  return _rgb(d[i], d[i + 1], d[i + 2]);
}

int _farbeRgb(ui.Color c) => _rgb(
  (c.r * 255).round(),
  (c.g * 255).round(),
  (c.b * 255).round(),
);

/// Pumpt eine Ansicht in Handy-Größe (180 × 266 Bühnen-px, Maßstab [s]: so
/// breit ist ein 360-dp-Handy bei s = 2). Die Bühne (128 px) steht mittig.
Future<void> _pump(
  WidgetTester tester,
  Puzzle p,
  double s, {
  ValueChanged<bool>? onPause,
  VoidCallback? onFailed,
}) async {
  tester.view.physicalSize = Size(180 * s, 266 * s);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: minigameViewFor(
          p,
          scale: s,
          onSolved: () {},
          onFailed: onFailed ?? () {},
          onPause: onPause,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await dismissIntro(tester);
  await tester.pump(const Duration(milliseconds: 50));
}

/// Tippfläche in Bühnen-px: (Breite, Höhe, links, rechts, unten).
({double w, double h, double l, double r, double b}) _flaeche(
  WidgetTester tester,
  String key,
  double s,
) {
  final f = find.byKey(ValueKey(key));
  expect(f, findsOneWidget, reason: key);
  final r = tester.getRect(f);
  // Bei dieser Fenstergröße liegt die Bühne 1 px höher (oy = -1) und 26 px
  // (x0) weiter rechts als die Bühnen-Koordinaten.
  return (
    w: r.width / s,
    h: r.height / s,
    l: r.left / s - 26,
    r: r.right / s - 26,
    b: r.bottom / s + 1,
  );
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  group('Tippziele ≥ 16 Bühnen-px (48 dp bei 3×), im Pergament', () {
    for (final s in _stufen) {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        testWidgets('Schiebepuzzle R$rang, ${s}x', (tester) async {
          final p = createPuzzle(MinigameType.schiebepuzzle, rang, Random(1));
          await _pump(tester, p, s);
          const n = 3; // D16: nie 4×4
          for (var i = 0; i < n * n; i++) {
            final f = _flaeche(tester, 'schiebe-$i', s);
            // Spec 8.1.1: 36 px, Brett 108 px.
            expect(f.w, closeTo(108 / n, 0.01));
            expect(f.h, closeTo(108 / n, 0.01));
            expect(f.l, greaterThanOrEqualTo(6));
            expect(f.r, lessThanOrEqualTo(122));
            expect(f.b, lessThanOrEqualTo(170));
          }
        });

        testWidgets('Rohre R$rang, ${s}x', (tester) async {
          final p = createPuzzle(MinigameType.rohre, rang, Random(1));
          await _pump(tester, p, s);
          final mind = mindestTreffer(s);
          final f0 = _flaeche(tester, 'rohr-0', s);
          // B20: Zelle mindestens 48 dp (Spec 8.1.2: 18).
          expect(f0.w, max(18.0, mind));
          expect(f0.h, f0.w);
          final plus = (tester.state(find.byType(RohreView)) as dynamic)
              .hoeheExtra as int;
          var rechts = -999.0;
          var unten = 0.0;
          for (var i = 0; i < 100; i++) {
            if (find.byKey(ValueKey('rohr-$i')).evaluate().isEmpty) break;
            final f = _flaeche(tester, 'rohr-$i', s);
            rechts = max(rechts, f.r);
            unten = max(unten, f.b);
            expect(f.l, greaterThanOrEqualTo(-22), reason: 'Raster im Fenster');
          }
          expect(rechts, lessThanOrEqualTo(150), reason: 'Raster im Fenster');
          expect(unten, lessThanOrEqualTo(186 + plus));
        });

        testWidgets('Waage R$rang, ${s}x', (tester) async {
          final p = createPuzzle(MinigameType.waage, rang, Random(1));
          await _pump(tester, p, s);
          for (var i = 0; find.byKey(ValueKey('waage-$i')).evaluate().isNotEmpty; i++) {
            final f = _flaeche(tester, 'waage-$i', s);
            expect(f.w, greaterThanOrEqualTo(26));
            expect(f.h, greaterThanOrEqualTo(26), reason: 'Spec: 26 × 26');
            expect(f.b, lessThanOrEqualTo(196), reason: 'über „Welches fehlt?“');
          }
        });

        testWidgets('Memory R$rang, ${s}x', (tester) async {
          final p =
              createPuzzle(MinigameType.memory, rang, Random(1)) as MemoryPuzzle;
          await _pump(tester, p, s);
          // Spec 8.1.4: 26 (bis R4), 24 (R5), 20 (R6). R5 hier 22 (Pergament);
          // B20: nie unter 48 dp.
          final alt = rang <= 4 ? 26.0 : (rang == 5 ? 22.0 : 20.0);
          final soll = max(alt, mindestTreffer(s));
          final plus = (tester.state(find.byType(MemoryView)) as dynamic)
              .hoeheExtra as int;
          var unten = 0.0;
          for (var i = 0; i < p.cards.length; i++) {
            final f = _flaeche(tester, 'memory-$i', s);
            expect(f.w, soll, reason: 'Kartenkante R$rang');
            expect(f.h, soll);
            expect(f.l, greaterThanOrEqualTo(-22));
            expect(f.r, lessThanOrEqualTo(150));
            unten = max(unten, f.b);
          }
          expect(unten, lessThanOrEqualTo(214 + plus),
              reason: 'über der Hilfe-Leiste');
        });

        testWidgets('Code-Knacker R$rang, ${s}x', (tester) async {
          final p = createPuzzle(MinigameType.codeKnacker, rang, Random(1))
              as CodePuzzle;
          await _pump(tester, p, s);
          final mind = mindestTreffer(s);
          final plus = (tester.state(find.byType(CodeView)) as dynamic)
              .hoeheExtra as int;
          for (var k = 0; k < p.colors; k++) {
            final f = _flaeche(tester, 'code-$k', s);
            expect(f.w, max(16.0, mind), reason: 'Palette mind. 48 dp');
            expect(f.h, f.w);
            expect(f.l, greaterThanOrEqualTo(-22));
            expect(f.r, lessThanOrEqualTo(150));
          }
          final u = _flaeche(tester, 'code-undo', s);
          expect(u.w, greaterThanOrEqualTo(48));
          expect(u.h, greaterThanOrEqualTo(mind));
          expect(u.b, lessThanOrEqualTo(215 + plus),
              reason: 'über der Hilfe-Leiste');
        });
      }
    }
  });

  group('Code-Knacker: Symbole, Semantik, Auflösung', () {
    test('6 Farben haben 6 verschiedene 5×5-Symbole mit Namen', () {
      expect(codeSymbole.length, 6);
      expect(codeFarbNamen.length, 6);
      expect(codeSymbolNamen.length, 6);
      for (final sym in codeSymbole) {
        expect(sym.length, 5);
        for (final z in sym) {
          expect(z.length, 5);
        }
      }
      final formen = {for (final s in codeSymbole) s.join('/')};
      expect(formen.length, 6, reason: 'Form unterscheidet jede Farbe');
      expect({...codeGemIndex}.length, 6);
      expect(codeSymbolNamen.toSet().length, 6);
    });

    // R4a-01: Die Farbe des Steins muss trotz Symbol klar erkennbar bleiben.
    for (final n in [8, 11]) {
      testWidgets('Stein ${n}x$n: je Farbe überwiegt die Farbe, Symbol bleibt '
          'in der Scheibe', (tester) async {
        for (var k = 0; k < 6; k++) {
          final bild = await _steinBild(tester, k, n);
          final stein = hex(codeSteinFarben[k]);
          final symbol = hex(codeSymbolFarben[k]);
          var farbe = 0, sym = 0, ausserhalb = 0;
          for (var y = 0; y < _steinB; y++) {
            for (var x = 0; x < _steinB; x++) {
              final c = _pixel(bild, x, y);
              final inScheibe = x < n && y < n && inCodeScheibe(x, y, n);
              if (c == _farbeRgb(symbol)) {
                sym++;
                if (!inScheibe) ausserhalb++;
              } else if (c == _farbeRgb(stein)) {
                farbe++;
              }
            }
          }
          final anteil = farbe / (farbe + sym);
          expect(sym, greaterThan(0), reason: '${codeFarbNamen[k]}: Symbol da');
          expect(ausserhalb, 0, reason: '${codeFarbNamen[k]}: Symbol in Scheibe');
          expect(anteil, greaterThanOrEqualTo(0.6),
              reason: '${codeFarbNamen[k]} n=$n: Farbe $farbe, Symbol $sym');
        }
      });

      testWidgets('Stein ${n}x$n: Symbole paarweise unterscheidbar', (
        tester,
      ) async {
        final masken = <Set<int>>[];
        for (var k = 0; k < 6; k++) {
          final bild = await _steinBild(tester, k, n);
          final symbol = _farbeRgb(hex(codeSymbolFarben[k]));
          masken.add({
            for (var i = 0; i < _steinB * _steinB; i++)
              if (_pixel(bild, i % _steinB, i ~/ _steinB) == symbol) i,
          });
        }
        for (var a = 0; a < 6; a++) {
          for (var b = a + 1; b < 6; b++) {
            final unterschied = masken[a].difference(masken[b]).length +
                masken[b].difference(masken[a]).length;
            expect(unterschied, greaterThanOrEqualTo(6),
                reason: '${codeSymbolNamen[a]} gegen ${codeSymbolNamen[b]}');
          }
        }
      });
    }

    testWidgets('Zeilen und Palette haben Semantik-Labels', (tester) async {
      final handle = tester.ensureSemantics();
      final p =
          createPuzzle(MinigameType.codeKnacker, 4, Random(1)) as CodePuzzle;
      await _pump(tester, p, 3);
      // Palette: Farbname und Symbolname.
      expect(find.bySemanticsLabel('Rot, Punkt'), findsOneWidget);
      expect(find.bySemanticsLabel('Löschen'), findsOneWidget);
      expect(find.bySemanticsLabel('Versuch 1: jetzt dran, noch leer.'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Versuch 2: noch leer.'), findsOneWidget);
      // Einen Versuch abgeben: Farben und Pins stehen im Label.
      final versuch = [0, 1, 2, 3];
      for (final k in versuch) {
        await tester.tap(find.byKey(ValueKey('code-$k')));
        await tester.pump(const Duration(milliseconds: 430));
      }
      final fb = p.feedback.single;
      expect(
        find.bySemanticsLabel(
          'Versuch 1: Rot, Gelb, Grün, Blau. '
          '${fb.exact} richtig, ${fb.near} nur Farbe.',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('Auflösung nach 10 Versuchen: Banderole „Fast!“, Pause an', (
      tester,
    ) async {
      final pausen = <bool>[];
      var neu = 0;
      final p =
          createPuzzle(MinigameType.codeKnacker, 4, Random(1)) as CodePuzzle;
      await _pump(tester, p, 3, onPause: pausen.add, onFailed: () => neu++);
      expect(find.text('Code-Knacker'), findsOneWidget);
      pausen.clear();
      for (var i = 0; i < p.maxRows; i++) {
        var versuch = [for (var j = 0; j < p.length; j++) (i + j) % p.colors];
        if (versuch.join() == p.code.join()) versuch = versuch.reversed.toList();
        if (versuch.join() == p.code.join()) versuch[0] = (versuch[0] + 1) % 6;
        for (final k in versuch) {
          await tester.tap(find.byKey(ValueKey('code-$k')));
          await tester.pump(const Duration(milliseconds: 430));
        }
      }
      expect(p.failed, isTrue);
      expect(find.text('Fast!'), findsOneWidget);
      expect(find.text('Code-Knacker'), findsNothing);
      expect(find.text('Der Code:'), findsOneWidget);
      expect(pausen, [true], reason: 'Uhr/Nebel stehen in der Auflösung');
      expect(neu, 0, reason: 'kein Auto-Weiter');
      await tester.pump(const Duration(seconds: 10));
      expect(neu, 0);
      await tester.tap(find.byKey(const ValueKey('code-neu')));
      await tester.pump(const Duration(milliseconds: 30));
      expect(neu, 1);
      expect(pausen, [true, false]);
    });

    testWidgets('Im Spiel: Level-Nebel steht in der Auflösung, läuft danach',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 3,
          setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
          .game!;
      game.session.started = true;
      // R4a-03: das Rätsel öffnet auf dem echten Weg (setzt auch die Art, die
      // `puzzleFailed` braucht), nicht per `currentPuzzle = …`.
      game.difficulty.record(MinigameType.codeKnacker, mistakes: 0);
      game.puzzleOeffnen(MinigameType.codeKnacker);
      final p = game.currentPuzzle as CodePuzzle;
      final rangVorher = game.difficulty.rangFor(MinigameType.codeKnacker);
      expect(rangVorher, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 100));
      await dismissIntro(tester);
      final fog = game.session.fog;
      var vorher = fog.elapsed;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(fog.elapsed, greaterThan(vorher), reason: 'läuft im Spiel');
      for (var i = 0; i < p.maxRows; i++) {
        var versuch = [for (var j = 0; j < p.length; j++) (i + j) % p.colors];
        if (versuch.join() == p.code.join()) versuch = versuch.reversed.toList();
        if (versuch.join() == p.code.join()) versuch[0] = (versuch[0] + 1) % 6;
        for (final k in versuch) {
          await tapKey(tester, 'code-$k');
        }
      }
      expect(p.failed, isTrue);
      vorher = fog.elapsed;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(fog.elapsed, vorher, reason: 'Nebel steht in der Auflösung');
      expect(game.session.paused, isTrue);
      await tapKey(tester, 'code-neu');
      await tester.pump(const Duration(milliseconds: 100));
      // Das neue Rätsel öffnet wie jedes: mit Erklärung (Nebel steht), nach
      // „Los!“ läuft die Uhr wieder.
      await dismissIntro(tester);
      expect(game.session.paused, isFalse, reason: 'danach läuft die Uhr');
      vorher = fog.elapsed;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(fog.elapsed, greaterThan(vorher), reason: 'Nebel läuft wieder');
      // Spec 8.8.2: neues Rätsel derselben Art, Rang −1, kein gelöstes Rätsel.
      expect(game.currentPuzzle, isNotNull);
      expect(identical(game.currentPuzzle, p), isFalse);
      expect(game.currentPuzzle!.type, MinigameType.codeKnacker);
      expect(game.difficulty.rangFor(MinigameType.codeKnacker), rangVorher - 1);
      expect(game.session.solved, isEmpty, reason: 'zählt nicht als gelöst');
    });
  });
}
