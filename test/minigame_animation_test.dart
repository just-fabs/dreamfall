import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/views_b.dart';
import 'package:dreamfall/ui/minigames/views_c.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Bedienung und Animationen der neuen Minigames (Spec 8.1, 8.8): die
/// Darstellung läuft dem logischen Zustand nach, bei „Animationen entfernen“
/// steht der Endzustand sofort, und Eingaben während einer Animation gehen
/// weder verloren noch zählen sie doppelt.

late SilentAudio audio;
late StilleStimme stimme;

/// Pumpt eine Ansicht (Fenster 1080 × 2340, dpr 3, Maßstab 2), schließt die
/// Erklärung.
Future<void> _pump(WidgetTester tester, Puzzle p) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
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
}

/// Der State der Ansicht, für die Test-Zugriffe auf den Darstellungszustand.
dynamic _zustand(WidgetTester tester, Type view) =>
    tester.state(find.byType(view));

void main() {
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    FehlerRegel.zuruecksetzen();
  });
  tearDown(() => animationenAusOverride = null);

  // ------------------------------------------------------- Schiebepuzzle
  group('Schiebepuzzle', () {
    SchiebePuzzle neu() =>
        createPuzzle(MinigameType.schiebepuzzle, 0, Random(1)) as SchiebePuzzle;

    /// Teil neben der Lücke samt Wischrichtung zur Lücke.
    (int, Offset) nachbar(SchiebePuzzle p) {
      final b = p.blank, n = p.n;
      if (b % n > 0) return (b - 1, const Offset(90, 0));
      if (b % n < n - 1) return (b + 1, const Offset(-90, 0));
      if (b ~/ n > 0) return (b - n, const Offset(0, 90));
      return (b + n, const Offset(0, -90));
    }

    testWidgets('Rutschen: Zug zählt sofort, Teil rutscht 120 ms und landet',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (pos, _) = nachbar(p);
      final luecke = p.blank;
      await tester.tap(find.byKey(ValueKey('schiebe-$pos')));
      expect(p.moves, 1, reason: 'logischer Zug sofort');
      expect(p.board[pos], p.size - 1, reason: 'Lücke ist schon umgezogen');
      await tester.pump(const Duration(milliseconds: 30));
      final z = _zustand(tester, SchiebeView);
      expect(z.versatz(luecke), isNot(Offset.zero), reason: 'rutscht noch');
      expect(z.bewegtSich, isTrue);
      await tester.pump(const Duration(milliseconds: 150));
      expect(z.versatz(luecke), Offset.zero);
      expect(z.bewegtSich, isFalse);
      expect(p.moves, 1);
    });

    testWidgets('Reduzierte Bewegung: Endzustand sofort, nichts rutscht',
        (tester) async {
      animationenAusOverride = true;
      final p = neu();
      await _pump(tester, p);
      final (pos, _) = nachbar(p);
      await tester.tap(find.byKey(ValueKey('schiebe-$pos')));
      await tester.pump(const Duration(milliseconds: 10));
      final z = _zustand(tester, SchiebeView);
      expect(p.moves, 1);
      expect(z.bewegtSich, isFalse);
      // Auch ein ungültiger Tipp wackelt nicht.
      final nicht = [
        for (var i = 0; i < p.size; i++)
          if (i != p.blank && !p.kannSchieben(i)) i,
      ];
      await tester.tap(find.byKey(ValueKey('schiebe-${nicht.first}')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(z.bewegtSich, isFalse);
      expect(p.moves, 1);
    });

    testWidgets('Tipp während des Rutschens: gültiger zweiter Zug, nichts doppelt',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (pos, _) = nachbar(p);
      await tester.tap(find.byKey(ValueKey('schiebe-$pos')));
      await tester.pump(const Duration(milliseconds: 30));
      final z = _zustand(tester, SchiebeView);
      expect(z.bewegtSich, isTrue, reason: 'erster Zug rutscht noch');
      final zweites = [
        for (var i = 0; i < p.size; i++)
          if (p.kannSchieben(i)) i,
      ].last;
      final brett = [...p.board];
      await tester.tap(find.byKey(ValueKey('schiebe-$zweites')));
      expect(p.moves, 2, reason: 'zweiter Zug zählt genau einmal');
      expect(p.board, isNot(brett));
      await tester.pump(const Duration(milliseconds: 300));
      expect(z.bewegtSich, isFalse);
      expect(p.moves, 2);
    });

    testWidgets('Wischen in Richtung Lücke verschiebt (1 Zug)', (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (pos, richtung) = nachbar(p);
      final luecke = p.blank;
      await tester.drag(find.byKey(ValueKey('schiebe-$pos')), richtung);
      await tester.pump(const Duration(milliseconds: 30));
      expect(p.moves, 1);
      expect(p.blank, pos);
      expect(p.board[luecke], isNot(p.size - 1));
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('Wischen in falsche Richtung: kein Zug, Teil wackelt 200 ms',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (pos, richtung) = nachbar(p);
      final brett = [...p.board];
      final toene = audio.played.length;
      await tester.drag(find.byKey(ValueKey('schiebe-$pos')), -richtung);
      await tester.pump(const Duration(milliseconds: 30));
      expect(p.moves, 0);
      expect(p.board, brett);
      expect(audio.played.length, toene, reason: 'kein Ton');
      final z = _zustand(tester, SchiebeView);
      expect(z.bewegtSich, isTrue, reason: 'wackelt');
      await tester.pump(const Duration(milliseconds: 250));
      expect(z.bewegtSich, isFalse);
      expect(p.moves, 0);
    });

    testWidgets('Ungültiger Tipp wackelt, zählt nichts', (tester) async {
      final p = neu();
      await _pump(tester, p);
      final nicht = [
        for (var i = 0; i < p.size; i++)
          if (i != p.blank && !p.kannSchieben(i)) i,
      ].first;
      await tester.tap(find.byKey(ValueKey('schiebe-$nicht')));
      await tester.pump(const Duration(milliseconds: 50));
      final z = _zustand(tester, SchiebeView);
      expect(z.bewegtSich, isTrue);
      expect(p.moves, 0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(z.bewegtSich, isFalse);
    });

    testWidgets('Aus dem Baum genommen mitten im Rutschen: kein Fehler',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (pos, _) = nachbar(p);
      await tester.tap(find.byKey(ValueKey('schiebe-$pos')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });

  // -------------------------------------------------------------- Memory
  group('Memory', () {
    MemoryPuzzle neu() =>
        createPuzzle(MinigameType.memory, 1, Random(1)) as MemoryPuzzle;

    /// Zwei verschiedene Karten (Fehlpaar) und eine dritte, andere.
    (int, int, int) fehlpaar(MemoryPuzzle p) {
      final b = [
        for (var i = 1; i < p.cards.length; i++)
          if (p.cards[i] != p.cards[0]) i,
      ];
      return (0, b[0], b[1]);
    }

    /// Pumpt in 20-ms-Schritten, bis [bedingung] gilt (Timer feuern zwischen
    /// den Bildern, deshalb nicht in einem Sprung).
    Future<void> bis(WidgetTester tester, bool Function() bedingung) async {
      for (var n = 0; !bedingung(); n++) {
        expect(n, lessThan(200), reason: 'Bedingung tritt nicht ein');
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('Aufdecken dreht 150 ms: Karte zählt sofort, wird schmal, dann breit',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      await tester.tap(find.byKey(const ValueKey('memory-0')));
      expect(p.faceUp[0], isTrue, reason: 'logisch sofort offen');
      await tester.pump(const Duration(milliseconds: 40));
      final z = _zustand(tester, MemoryView);
      expect(z.kartenBreite(0), lessThan(1));
      expect(z.bewegtSich, isTrue);
      await tester.pump(const Duration(milliseconds: 40));
      expect(z.kartenBreite(0), lessThan(0.5), reason: 'um die Mitte schmal');
      await tester.pump(const Duration(milliseconds: 200));
      expect(z.kartenBreite(0), 1);
      expect(z.bewegtSich, isFalse);
      expect(p.faceUp[0], isTrue);
    });

    testWidgets('Fehlpaar: Rückdrehen läuft, Endzustand verdeckt', (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (a, b, _) = fehlpaar(p);
      await tester.tap(find.byKey(ValueKey('memory-$a')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.byKey(ValueKey('memory-$b')));
      await tester.pump(const Duration(milliseconds: 20));
      expect(p.pending, containsAll([a, b]));
      final z = _zustand(tester, MemoryView);
      await bis(tester, () => !p.faceUp[a]);
      expect(p.pending, isEmpty);
      expect(z.kartenBreite(a), lessThan(1), reason: 'dreht zurück');
      await tester.pump(const Duration(milliseconds: 300));
      expect(z.kartenBreite(a), 1);
      expect(z.kartenBreite(b), 1);
      expect(p.faceUp[a] || p.faceUp[b], isFalse);
      expect(p.fehlpaare, 1);
    });

    testWidgets('Reduzierte Bewegung: Endzustand sofort, kein Drehen',
        (tester) async {
      animationenAusOverride = true;
      final p = neu();
      await _pump(tester, p);
      final (a, b, _) = fehlpaar(p);
      final z = _zustand(tester, MemoryView);
      await tester.tap(find.byKey(ValueKey('memory-$a')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(z.bewegtSich, isFalse);
      expect(z.kartenBreite(a), 1);
      await tester.tap(find.byKey(ValueKey('memory-$b')));
      await bis(tester, () => !p.faceUp[a]);
      expect(z.bewegtSich, isFalse);
      expect(p.fehlpaare, 1);
    });

    testWidgets('Dritter Tipp während des Fehlpaars bleibt gesperrt',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (a, b, c) = fehlpaar(p);
      await tester.tap(find.byKey(ValueKey('memory-$a')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.byKey(ValueKey('memory-$b')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.byKey(ValueKey('memory-$c')));
      await tester.pump(const Duration(milliseconds: 20));
      expect(p.faceUp[c], isFalse, reason: 'gesperrt, auch mitten im Drehen');
      expect(p.fehlpaare, 1);
      await bis(tester, () => !p.faceUp[a]);
      // Nach dem Zurückdrehen geht der Tipp wieder (nicht verloren gegangen).
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(ValueKey('memory-$c')));
      await tester.pump(const Duration(milliseconds: 20));
      expect(p.faceUp[c], isTrue);
    });

    testWidgets('Zweiter Tipp mitten im Drehen der ersten Karte zählt genau einmal',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final partner = [
        for (var i = 1; i < p.cards.length; i++)
          if (p.cards[i] == p.cards[0]) i,
      ].single;
      await tester.tap(find.byKey(const ValueKey('memory-0')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(ValueKey('memory-$partner')));
      await tester.pump(const Duration(milliseconds: 30));
      expect(p.matched[0] && p.matched[partner], isTrue);
      expect(p.gefunden, 1);
      expect(p.fehlpaare, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_zustand(tester, MemoryView).bewegtSich, isFalse);
    });

    testWidgets('Aus dem Baum genommen mitten im Fehlpaar: kein Fehler, kein Timer',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final (a, b, _) = fehlpaar(p);
      await tester.tap(find.byKey(ValueKey('memory-$a')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.byKey(ValueKey('memory-$b')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });
  });

  // --------------------------------------------------------------- Rohre
  group('Rohre', () {
    RohrePuzzle neu() =>
        createPuzzle(MinigameType.rohre, 0, Random(1)) as RohrePuzzle;

    testWidgets('Drehen: Maske sofort gedreht, Teil dreht 120 ms im Uhrzeigersinn',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final alt = p.mask[0];
      await tester.tap(find.byKey(const ValueKey('rohr-0')));
      expect(p.mask[0], rohrDrehen(alt), reason: 'logisch sofort gedreht');
      expect(p.taps, 1);
      await tester.pump(const Duration(milliseconds: 30));
      final z = _zustand(tester, RohreView);
      expect(z.drehRest(0), lessThan(0), reason: 'dreht noch (vom alten Winkel her)');
      expect(z.bewegtSich, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(z.drehRest(0), 0);
      expect(z.bewegtSich, isFalse);
      expect(p.mask[0], rohrDrehen(alt));
    });

    testWidgets('Reduzierte Bewegung: Endzustand sofort', (tester) async {
      animationenAusOverride = true;
      final p = neu();
      await _pump(tester, p);
      final alt = p.mask[0];
      await tester.tap(find.byKey(const ValueKey('rohr-0')));
      await tester.pump(const Duration(milliseconds: 10));
      final z = _zustand(tester, RohreView);
      expect(z.bewegtSich, isFalse);
      expect(p.mask[0], rohrDrehen(alt));
    });

    testWidgets('Schneller Doppeltipp auf dasselbe Rohr = zwei Drehungen',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final alt = p.mask[0];
      await tester.tap(find.byKey(const ValueKey('rohr-0')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(const ValueKey('rohr-0')));
      expect(p.taps, 2);
      expect(p.mask[0], rohrDrehen(rohrDrehen(alt)));
      final z = _zustand(tester, RohreView);
      expect(z.drehRest(0), lessThan(-pi / 2),
          reason: 'zweite Drehung setzt auf dem sichtbaren Winkel auf');
      await tester.pump(const Duration(milliseconds: 300));
      expect(z.drehRest(0), 0);
      expect(p.taps, 2);
      expect(p.mask[0], rohrDrehen(rohrDrehen(alt)));
    });

    testWidgets('Aus dem Baum genommen mitten im Drehen: kein Fehler',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      await tester.tap(find.byKey(const ValueKey('rohr-0')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });

  // ------------------------------------------------------- Code-Knacker
  group('Code-Knacker', () {
    CodePuzzle neu() =>
        createPuzzle(MinigameType.codeKnacker, 0, Random(1)) as CodePuzzle;

    /// Legt die ersten `length - 1` Steine (Reihe noch nicht voll).
    Future<void> fast(WidgetTester tester, CodePuzzle p) async {
      for (var j = 0; j < p.length - 1; j++) {
        await tester.tap(find.byKey(const ValueKey('code-0')));
        await tester.pump(const Duration(milliseconds: 30));
      }
    }

    testWidgets('Volle Reihe: 350 ms Pause, dann Auswertung', (tester) async {
      final p = neu();
      await _pump(tester, p);
      await fast(tester, p);
      expect(p.rows, isEmpty);
      await tester.tap(find.byKey(const ValueKey('code-0')));
      await tester.pump(const Duration(milliseconds: 30));
      final z = _zustand(tester, CodeView);
      expect(z.wartet, isTrue);
      expect(p.rows, isEmpty, reason: 'noch nicht ausgewertet');
      await tester.pump(const Duration(milliseconds: 250));
      expect(p.rows, isEmpty, reason: '280 ms < 350 ms');
      await tester.pump(const Duration(milliseconds: 100));
      expect(p.rows.length, 1);
      expect(z.wartet, isFalse);
      expect(p.currentFilled, 0);
    });

    testWidgets('Reduzierte Bewegung: Auswertung sofort', (tester) async {
      animationenAusOverride = true;
      final p = neu();
      await _pump(tester, p);
      await fast(tester, p);
      await tester.tap(find.byKey(const ValueKey('code-0')));
      await tester.pump(const Duration(milliseconds: 10));
      expect(p.rows.length, 1);
      expect(_zustand(tester, CodeView).wartet, isFalse);
    });

    testWidgets('Tipps und Hilfe während der Pause werden ignoriert',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      await fast(tester, p);
      await tester.tap(find.byKey(const ValueKey('code-0')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(const ValueKey('code-1')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(const ValueKey('code-undo')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.byKey(const ValueKey('hilfe')));
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byKey(const ValueKey('atem-hilfe')), findsNothing);
      expect(p.rows, isEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      expect(p.rows.length, 1);
      expect(p.rows.single, [0, 0, 0], reason: 'Pausen-Tipps nicht eingereiht');
      expect(p.currentFilled, 0, reason: 'nichts in die nächste Reihe gerutscht');
      expect(p.mitHilfe, isFalse);
    });

    testWidgets('Aus dem Baum genommen während der Pause: kein Fehler, kein Timer',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      await fast(tester, p);
      await tester.tap(find.byKey(const ValueKey('code-0')));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(p.rows, isEmpty, reason: 'nach dem Schließen wird nichts mehr bewertet');
    });
  });

  // --------------------------------------------------------------- Waage
  group('Waage', () {
    WaagePuzzle neu() =>
        createPuzzle(MinigameType.waage, 0, Random(1)) as WaagePuzzle;

    String richtig(WaagePuzzle p) =>
        'waage-${p.current.options.indexOf(p.current.fehlt)}';

    testWidgets('Richtig: Waage pendelt aus und hängt am Ende in der Ziel-Neigung',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final z = _zustand(tester, WaageView);
      await tester.tap(find.byKey(ValueKey(richtig(p))));
      expect(p.index, 1, reason: 'nächste Aufgabe zählt sofort');
      var ausschlag = 0.0;
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final soll = z.neigungZiel as double;
        final ist = z.anzeigeNeigung as double;
        ausschlag = max(ausschlag, (ist - soll).abs());
      }
      expect(ausschlag, greaterThan(0.5), reason: 'pendelt sichtbar');
      expect(z.bewegtSich, isFalse);
      expect(z.anzeigeNeigung, z.neigungZiel);
    });

    testWidgets('Falsch: Neigung läuft in 200 ms zum neuen Wert, Zähler sofort',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final z = _zustand(tester, WaageView);
      final falsch = [
        for (var i = 0; i < p.current.options.length; i++)
          if (p.current.options[i] != p.current.fehlt) i,
      ].first;
      await tester.tap(find.byKey(ValueKey('waage-$falsch')));
      expect(p.wrong, isNotEmpty);
      expect(p.index, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(z.bewegtSich, isFalse);
      expect(z.anzeigeNeigung, z.neigungZiel);
    });

    testWidgets('Reduzierte Bewegung: Endzustand sofort, kein Pendeln',
        (tester) async {
      animationenAusOverride = true;
      final p = neu();
      await _pump(tester, p);
      final z = _zustand(tester, WaageView);
      await tester.tap(find.byKey(ValueKey(richtig(p))));
      await tester.pump(const Duration(milliseconds: 10));
      expect(p.index, 1);
      expect(z.bewegtSich, isFalse);
      expect(z.anzeigeNeigung, z.neigungZiel);
    });

    testWidgets('Tipp während des Pendelns: Antwort zählt einmal, Waage kommt zur Ruhe',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      final z = _zustand(tester, WaageView);
      await tester.tap(find.byKey(ValueKey(richtig(p))));
      await tester.pump(const Duration(milliseconds: 100));
      expect(z.bewegtSich, isTrue);
      await tester.tap(find.byKey(ValueKey(richtig(p))));
      expect(p.index, 2, reason: 'zweite Antwort nicht verloren, nicht doppelt');
      await tester.pump(const Duration(milliseconds: 1000));
      expect(z.bewegtSich, isFalse);
      expect(z.anzeigeNeigung, z.neigungZiel);
      expect(p.index, 2);
    });

    testWidgets('Aus dem Baum genommen mitten im Pendeln: kein Fehler',
        (tester) async {
      final p = neu();
      await _pump(tester, p);
      await tester.tap(find.byKey(ValueKey(richtig(p))));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  });
}
