import 'dart:math';
import 'dart:ui' show GestureSettings;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/swipe_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// D18 / Fund A: Spieluhr-Tasten werten beim Aufsetzen (Pointer-Down), nicht
/// beim Abheben. Rutschen über den Touch-Slop und zwei Finger dürfen keinen
/// Tipp verlieren oder umsortieren. Aufbau wie in `main.dart`: die Ansicht
/// liegt unter `SwipeControls`.
const _skala = 3.0;

/// Mittelpunkte der gezeichneten Tasten (4 Tasten) in Bühnen-px, siehe
/// `_SpieluhrState._pad`.
const _p4 = [(22.0, 70.0), (66.0, 70.0), (22.0, 116.0), (66.0, 116.0)];

class _Szene {
  _Szene(this.tester, this.p);
  final WidgetTester tester;
  final SpieluhrPuzzle p;

  Offset mitte(int i) {
    final perg = tester.getTopLeft(find.byKey(const ValueKey('pergament')));
    return Offset(
      perg.dx + (_p4[i].$1 + 20 - 6) * _skala,
      perg.dy + (_p4[i].$2 + 20 - 33) * _skala,
    );
  }

  Future<void> aufEingabe() async {
    for (var k = 0; k < 400 && find.text('Jetzt du!').evaluate().isEmpty; k++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Jetzt du!'), findsOneWidget, reason: 'hängt im Vorspiel');
  }

  /// Ein Finger: aufsetzen, [weg] dp nach rechts rutschen, abheben.
  Future<void> tippeMitRutsch(int pad, double weg) async {
    final g = await tester.startGesture(mitte(pad));
    await tester.pump(const Duration(milliseconds: 20));
    await g.moveBy(Offset(weg, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await g.up();
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<_Szene> _starte(
  WidgetTester tester,
  SpieluhrPuzzle p, {
  double? slopDp,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(360, 800) * 3;
  if (slopDp != null) {
    tester.view.gestureSettings = GestureSettings(
      physicalTouchSlop: slopDp * 3,
    );
  }
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SwipeControls(
          onSwipe: (_) {},
          child: minigameViewFor(
            p,
            scale: _skala,
            onSolved: () {},
            onFailed: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await dismissIntro(tester);
  return _Szene(tester, p);
}

void main() {
  late SilentAudio audio;
  setUp(() {
    TonProtokoll.leeren();
    audio = SilentAudio();
    Sfx.out = audio;
  });
  tearDown(() => Sfx.out = SilentAudio());

  for (final weg in [8.0, 20.0, 30.0]) {
    testWidgets('H2: Tipp mit $weg dp Rutschen zählt (Standard-Slop 18 dp)', (
      tester,
    ) async {
      final p = SpieluhrPuzzle.generate(0, Random(7));
      final s = await _starte(tester, p);
      await s.aufEingabe();
      await s.tippeMitRutsch(p.sequence[0], weg);
      expect(p.mistakes, 0);
      expect(p.round, 2, reason: 'Richtiger Tipp ging beim Rutschen verloren');
      expect(
        TonProtokoll.ereignisse.where((e) => e.art == 'Tipp'),
        hasLength(1),
      );
    });
  }

  testWidgets(
    'H2b: Geräte-Slop 8 dp, Runde 2: Tipp mit 10 dp Rutschen, dann sauberer '
    'zweiter Tipp → nicht „falsch“',
    (tester) async {
      final p = SpieluhrPuzzle.generate(0, Random(7));
      final s = await _starte(tester, p, slopDp: 8);
      await s.aufEingabe();
      await s.tippeMitRutsch(p.sequence[0], 0); // Runde 1
      expect(p.round, 2);
      await s.aufEingabe();
      await s.tippeMitRutsch(p.sequence[0], 10);
      await s.tippeMitRutsch(p.sequence[1], 0);
      expect(p.mistakes, 0, reason: 'Kind tippte richtig, Wertung sagt falsch');
      expect(p.round, 3);
    },
  );

  testWidgets(
    'H2c: zwei Finger – gewertet wird in der Reihenfolge des Aufsetzens, '
    'auch wenn der zweite Finger zuerst abhebt',
    (tester) async {
      final p = SpieluhrPuzzle.generate(0, Random(7));
      final s = await _starte(tester, p, slopDp: 8);
      await s.aufEingabe();
      await s.tippeMitRutsch(p.sequence[0], 0); // Runde 1
      await s.aufEingabe();
      final f1 = await tester.startGesture(s.mitte(p.sequence[0]), pointer: 11);
      await tester.pump(const Duration(milliseconds: 30));
      final f2 = await tester.startGesture(s.mitte(p.sequence[1]), pointer: 12);
      await tester.pump(const Duration(milliseconds: 30));
      await f2.up();
      await tester.pump(const Duration(milliseconds: 30));
      await f1.up();
      await tester.pump(const Duration(milliseconds: 60));
      expect(p.mistakes, 0);
      expect(p.round, 3);
    },
  );

  testWidgets('jeder Pointer zählt genau einmal: ein Ton, ein Tipp-Eintrag', (
    tester,
  ) async {
    final p = SpieluhrPuzzle.generate(0, Random(4));
    final s = await _starte(tester, p, slopDp: 8);
    await s.aufEingabe();
    audio.played.clear();
    TonProtokoll.leeren();
    await s.tippeMitRutsch(p.sequence[0], 12);
    expect(audio.played.where((x) => x.name.startsWith('note')), hasLength(1));
    expect(TonProtokoll.ereignisse.where((e) => e.art == 'Tipp'), hasLength(1));
  });

  testWidgets('Aufsetzen wertet sofort, noch vor dem Abheben', (tester) async {
    final p = SpieluhrPuzzle.generate(0, Random(4));
    final s = await _starte(tester, p, slopDp: 8);
    await s.aufEingabe();
    final g = await tester.startGesture(s.mitte(p.sequence[0]));
    await tester.pump(const Duration(milliseconds: 20));
    expect(p.round, 2, reason: 'erst beim Abheben gewertet');
    await g.up();
  });

  testWidgets('Ton-Protokoll: Pointer-Down und -Up mit Weg in dp (Spieluhr)', (
    tester,
  ) async {
    final p = SpieluhrPuzzle.generate(0, Random(4));
    final s = await _starte(tester, p, slopDp: 8);
    await s.aufEingabe();
    TonProtokoll.leeren();
    await s.tippeMitRutsch(p.sequence[0], 10);
    final zeilen = [
      for (final e in TonProtokoll.ereignisse.where((e) => e.art == 'Pointer'))
        e.text,
    ];
    expect(zeilen, hasLength(2), reason: '$zeilen');
    expect(zeilen[0], startsWith('down'));
    expect(zeilen[0], contains('pad=${p.sequence[0]}'));
    expect(zeilen[1], startsWith('up'));
    final weg = RegExp(r'weg=([\d.]+) dp').firstMatch(zeilen[1]);
    expect(weg, isNotNull, reason: zeilen[1]);
    expect(double.parse(weg!.group(1)!), closeTo(10, 0.6));
  });

  testWidgets('R6-05: jede Spieluhr-Taste hat ein eigenes Semantics-Label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final p = SpieluhrPuzzle.generate(0, Random(7));
    await _starte(tester, p);
    for (var i = 1; i <= p.pads; i++) {
      expect(
        find.bySemanticsLabel('Ton $i von ${p.pads}'),
        findsOneWidget,
        reason: 'Taste $i ohne Label',
      );
    }
    handle.dispose();
  });
}
