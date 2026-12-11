import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Spieluhr mit echtem Tipp-Takt (80–150 ms) und Zeitablauf. Prüft die
/// Zustandsmaschine Vorspiel → Eingabe → Wertung → Wiederholen auf der
/// Dart-Seite (D17: erst belegen, dann reparieren):
/// * kein Tipp geht verloren oder wird falsch gewertet,
/// * die Melodie startet nur nach einer Wertung (Runde fertig oder Fehler),
/// * die Eingabe bleibt nie dauerhaft gesperrt,
/// * Hintergrund und zurück ändert den Spielstand nicht.
class _Lauf {
  _Lauf(this.tester, this.p, this.audio);

  final WidgetTester tester;
  final SpieluhrPuzzle p;
  final SilentAudio audio;
  bool solved = false;

  /// Wie oft das Vorspiel begonnen hat (Wechsel „Jetzt du!“ → „Hör gut zu“).
  int vorspiele = 0;
  bool _zeigte = false;

  bool get zeigtVor => find.text('Hör gut zu ...').evaluate().isNotEmpty;
  bool get zeigtEingabe => find.text('Jetzt du!').evaluate().isNotEmpty;

  void _beobachte() {
    final z = zeigtVor;
    if (z && !_zeigte) vorspiele++;
    _zeigte = z;
  }

  /// Lässt [ms] Millisekunden in 10-ms-Bildern vergehen.
  Future<void> warte(int ms) async {
    for (var t = 0; t < ms; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      _beobachte();
    }
  }

  Future<void> tipp(int pad, {int dannMs = 100}) async {
    await tester.tap(
      find.byKey(ValueKey('spieluhr-$pad')),
      warnIfMissed: false,
    );
    _beobachte();
    await warte(dannMs);
  }

  Future<void> aufEingabe() async {
    for (var k = 0; k < 600 && !zeigtEingabe; k++) {
      await warte(50);
    }
    expect(zeigtEingabe, isTrue, reason: 'Eingabe blieb gesperrt (Vorspiel hängt)');
  }

  int get noten => audio.played.where((s) => s.name.startsWith('note')).length;
}

Future<_Lauf> _starte(
  WidgetTester tester,
  SpieluhrPuzzle p,
  SilentAudio audio,
) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(360, 800) * 3;
  addTearDown(tester.view.reset);
  final lauf = _Lauf(tester, p, audio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: minigameViewFor(
          p,
          scale: 3,
          onSolved: () => lauf.solved = true,
          onFailed: () {},
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  await dismissIntro(tester);
  return lauf;
}

void main() {
  late SilentAudio audio;
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
  });
  tearDown(() => Sfx.out = SilentAudio());

  /// Löst das ganze Rätsel mit Tipp-Abstand aus [takt] (ms je Tipp).
  Future<_Lauf> spieleDurch(
    WidgetTester tester,
    SpieluhrPuzzle p,
    int Function() takt,
  ) async {
    final s = await _starte(tester, p, audio);
    var runden = 0;
    while (!p.solved) {
      expect(++runden, lessThan(30), reason: 'Endlosschleife');
      await s.aufEingabe();
      final runde = p.round;
      for (final pad in List<int>.of(p.sequence.take(runde))) {
        await s.tipp(pad, dannMs: takt());
        expect(p.mistakes, 0, reason: 'Tipp auf Taste $pad falsch gewertet');
      }
      expect(
        p.solved || p.round == runde + 1,
        isTrue,
        reason: 'Runde $runde nicht geschafft (Tipp verloren?)',
      );
    }
    await tester.pump(const Duration(seconds: 2));
    expect(s.solved, isTrue);
    return s;
  }

  for (final rang in [0, 3, 6]) {
    testWidgets(
      'R$rang im festen 100-ms-Takt: nichts verloren, nie falsch, je Runde '
      'genau ein Vorspiel mit genau so vielen Tönen wie die Melodie lang ist',
      (tester) async {
        final p = SpieluhrPuzzle.generate(rang, Random(rang + 11));
        final s = await spieleDurch(tester, p, () => 100);
        expect(s.vorspiele, p.rounds, reason: 'Melodie startete ungewollt neu');
        // Je Runde r: r Vorspiel-Töne + r Tipp-Töne.
        final erwartet = 2 * (p.rounds * (p.rounds + 1) ~/ 2);
        expect(s.noten, erwartet);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Tipp-Takt zufällig 80–150 ms: nichts verloren, nie falsch', (
    tester,
  ) async {
    final rng = Random(5);
    final p = SpieluhrPuzzle.generate(5, rng);
    final s = await spieleDurch(tester, p, () => 80 + rng.nextInt(71));
    expect(s.vorspiele, p.rounds);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'falscher Tipp: genau eine Wertung „falsch“, genau ein neues Vorspiel, '
    'dieselbe Runde, Eingabe beginnt wieder bei Ton 1',
    (tester) async {
      final p = SpieluhrPuzzle.generate(0, Random(2));
      final s = await _starte(tester, p, audio);
      await s.aufEingabe();
      expect(s.vorspiele, 1);
      await s.tipp(p.sequence[0]); // Runde 1 geschafft
      await s.aufEingabe();
      expect(p.round, 2);
      expect(s.vorspiele, 2);

      // Runde 2: erster Ton richtig, zweiter falsch.
      await s.tipp(p.sequence[0]);
      final falsch = (p.sequence[1] + 1) % p.pads;
      await s.tipp(falsch, dannMs: 10);
      expect(p.mistakes, 1);
      expect(p.round, 2, reason: 'dieselbe Runde noch mal');
      expect(p.inputPos, 0);
      expect(s.zeigtVor, isTrue, reason: 'nach dem Fehler: Melodie noch mal');
      await s.aufEingabe();
      expect(s.vorspiele, 3, reason: 'genau ein Neustart nach einem Fehler');
      expect(p.mistakes, 1);

      await s.tipp(p.sequence[0]);
      await s.tipp(p.sequence[1]);
      expect(p.round, 3);
      expect(p.mistakes, 1);
    },
  );

  testWidgets(
    '50 Tipps im 100-ms-Takt (wild verteilt): keine Ausnahme, Eingabe bleibt '
    'nicht gesperrt, danach löst sich das Rätsel wieder normal',
    (tester) async {
      final p = SpieluhrPuzzle.generate(4, Random(8));
      final s = await _starte(tester, p, audio);
      final rng = Random(9);
      for (var k = 0; k < 50; k++) {
        await s.tipp(rng.nextInt(p.pads));
      }
      expect(tester.takeException(), isNull);
      // Egal wie viele Fehler: Eingabe kommt wieder, und mit richtigen Tipps
      // geht es weiter bis zum Ende.
      var runden = 0;
      while (!p.solved) {
        expect(++runden, lessThan(40));
        await s.aufEingabe();
        final vorher = (p.round, p.mistakes);
        for (final pad in List<int>.of(p.sequence.take(p.round))) {
          await s.tipp(pad);
        }
        expect(p.mistakes, vorher.$2, reason: 'richtiger Tipp falsch gewertet');
        expect(p.solved || p.round == vorher.$1 + 1, isTrue);
      }
    },
  );

  testWidgets(
    'Tipp im selben Bild, in dem „Jetzt du!“ erscheint, zählt; ein Bild '
    'davor (Vorspiel) wird ignoriert und verschiebt nichts',
    (tester) async {
      final p = SpieluhrPuzzle.generate(1, Random(6));
      final s = await _starte(tester, p, audio);
      var davor = 0;
      for (var k = 0; k < 2000 && !s.zeigtEingabe; k++) {
        davor = p.inputPos;
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(s.zeigtEingabe, isTrue);
      expect(davor, 0);
      expect(p.mistakes, 0);
      await s.tipp(p.sequence[0], dannMs: 10);
      expect(p.round, 2, reason: 'Tipp direkt nach Freigabe verloren');
      expect(p.mistakes, 0);
    },
  );

  for (final inVorspiel in [true, false]) {
    testWidgets(
      'App im Hintergrund und zurück ${inVorspiel ? 'mitten im Vorspiel' : 'mitten in der Eingabe'}: '
      'Spielstand bleibt, Eingabe kommt, keine Ausnahme',
      (tester) async {
        final p = SpieluhrPuzzle.generate(2, Random(3));
        final s = await _starte(tester, p, audio);
        await s.aufEingabe();
        await s.tipp(p.sequence[0]); // Runde 2 beginnt (Vorspiel)
        if (inVorspiel) {
          await s.warte(300);
          expect(s.zeigtVor, isTrue);
        } else {
          await s.aufEingabe();
          await s.tipp(p.sequence[0]);
          expect(p.inputPos, 1);
        }
        final (runde, pos, fehler) = (p.round, p.inputPos, p.mistakes);
        final b = tester.binding;
        for (final z in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          b.handleAppLifecycleStateChanged(z);
        }
        await tester.pump(const Duration(seconds: 3));
        for (final z in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          b.handleAppLifecycleStateChanged(z);
        }
        await s.warte(50);
        expect((p.round, p.mistakes), (runde, fehler));
        if (!inVorspiel) expect(p.inputPos, pos);
        await s.aufEingabe();
        for (final pad in List<int>.of(p.sequence.take(p.round)).skip(
          inVorspiel ? 0 : pos,
        )) {
          await s.tipp(pad);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
