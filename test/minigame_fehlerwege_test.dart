import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Fehlerwege der neuen Minigames und des Code-Knackers (Spec 8.1, 8.8),
/// alles nur über Antippen der Oberfläche.

late SilentAudio audio;
late StilleStimme stimme;

/// Pumpt eine Ansicht (Fenster 1080 × 2340, dpr 3, Maßstab 2) und schließt
/// die Erklärung.
Future<void> _pump(
  WidgetTester tester,
  Puzzle p, {
  VoidCallback? onSolved,
  VoidCallback? onFailed,
  ValueChanged<bool>? onPause,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: minigameViewFor(
          p,
          scale: 2,
          onSolved: onSolved ?? () {},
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

/// Einen Atemzug der Hilfe-Atemübung (wie in help_test.dart).
Future<void> _atmen(WidgetTester tester) async {
  final flaeche = find.byKey(const ValueKey('atem-flaeche'));
  expect(flaeche, findsOneWidget);
  final g = await tester.startGesture(tester.getCenter(flaeche));
  await tester.pump(const Duration(milliseconds: 2600));
  await g.up();
  await tester.pump(const Duration(milliseconds: 2300));
}

Future<void> _hilfeHolen(WidgetTester tester) async {
  await tapKey(tester, 'hilfe');
  await _atmen(tester);
  await _atmen(tester);
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Ein Versuch, der sicher nicht der Code ist.
List<int> _falscherVersuch(CodePuzzle p, int i) {
  var v = [for (var j = 0; j < p.length; j++) (i + j) % p.colors];
  if (v.join() == p.code.join()) v = v.reversed.toList();
  if (v.join() == p.code.join()) v[0] = (v[0] + 1) % p.colors;
  return v;
}

int _fehlerSaetze() =>
    stimme.gesagt.where((s) => s == VoiceLine.fehlerWaage).length;

void main() {
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    FehlerRegel.zuruecksetzen();
  });

  // ------------------------------------------------------------- Memory

  testWidgets('Memory: Fehlpaar sperrt Tipps, dreht dann zurück, zählt Fehler', (
    tester,
  ) async {
    final p = createPuzzle(MinigameType.memory, 1, Random(1)) as MemoryPuzzle;
    await _pump(tester, p);
    final a = 0;
    final b = [for (var i = 1; i < p.cards.length; i++) if (p.cards[i] != p.cards[a]) i].first;
    final c = [
      for (var i = 1; i < p.cards.length; i++)
        if (i != b && p.cards[i] != p.cards[a]) i,
    ].first;

    await tapKey(tester, 'memory-$a');
    await tapKey(tester, 'memory-$b');
    expect(p.faceUp[a] && p.faceUp[b], isTrue, reason: 'beide bleiben offen');
    expect(p.fehlpaare, 1, reason: 'Fehlpaar gezählt');
    expect(audio.played, contains(Sound.wrong));

    // Aufdeckzeit (900 ms bei 4 Paaren): weitere Tipps sind gesperrt.
    await tapKey(tester, 'memory-$c');
    expect(p.faceUp[c], isFalse);
    await tester.pump(const Duration(milliseconds: 700));
    await tapKey(tester, 'memory-$c');
    expect(p.faceUp[c], isFalse, reason: 'noch gesperrt');
    expect(p.faceUp[a] && p.faceUp[b], isTrue);
    expect(p.fehlpaare, 1, reason: 'gesperrte Tipps zählen nicht');

    // Danach drehen beide zurück.
    await tester.pump(const Duration(milliseconds: 300));
    expect(p.faceUp.contains(true), isFalse);
    expect(p.pending, isEmpty);

    // Und es geht weiter.
    await tapKey(tester, 'memory-$c');
    expect(p.faceUp[c], isTrue);
    expect(p.fehlpaare, 1);
  });

  // -------------------------------------------------------------- Waage

  testWidgets('Waage: Fehlersprache erst ab 2. Fehler, Schutzregel, dann gelöst', (
    tester,
  ) async {
    final p = createPuzzle(MinigameType.waage, 3, Random(1)) as WaagePuzzle;
    var geloest = false;
    await _pump(tester, p, onSolved: () => geloest = true);
    stimme.gesagt.clear();

    Future<void> falsch() async {
      final opts = p.current.options;
      final i = opts.indexWhere(
        (o) => o != p.current.fehlt && !p.wrong.contains(o) && !p.hidden.contains(o),
      );
      expect(i, greaterThanOrEqualTo(0), reason: 'noch ein falscher Knopf');
      await tapKey(tester, 'waage-$i');
    }

    int wrongToene() => audio.played.where((s) => s == Sound.wrong).length;

    await falsch();
    expect(_fehlerSaetze(), 0, reason: 'der erste Fehler bleibt still');
    expect(wrongToene(), 1, reason: 'sanfter Effekt bei jedem Fehler');
    await falsch();
    expect(_fehlerSaetze(), 1, reason: '2. Fehler in Folge: fehler_waage');
    await falsch();
    expect(_fehlerSaetze(), 1, reason: 'Schutzregel: höchstens alle 8 s');
    expect(wrongToene(), 3);
    expect(p.mistakes, 3);
    expect(p.solved, isFalse);

    // Richtig löst die Aufgabe und beendet die Fehlerfolge.
    await tapKey(tester, 'waage-${p.current.options.indexOf(p.current.fehlt)}');
    expect(p.index, 1);
    await falsch();
    expect(_fehlerSaetze(), 1, reason: 'Folge neu: wieder still');
    await tester.pump(const Duration(seconds: 9));
    await falsch();
    expect(_fehlerSaetze(), 2, reason: 'nach 8 s wieder erlaubt');
    expect(
      stimme.gesagt.where((s) => s.startsWith('fehler_')).toSet(),
      {VoiceLine.fehlerWaage},
      reason: 'nur der Waage-Satz, nie fehler_1…4',
    );

    await solveByTapping(tester, p);
    await tester.pump(const Duration(seconds: 2));
    expect(p.solved, isTrue);
    expect(p.mistakes, 5);
    expect(geloest, isTrue);
  });

  // -------------------------------------------------------------- Rohre

  testWidgets('Rohre: Hilfe dreht alle Rohre richtig, Rätsel gelöst', (
    tester,
  ) async {
    final p = createPuzzle(MinigameType.rohre, 2, Random(1)) as RohrePuzzle;
    var geloest = false;
    await _pump(tester, p, onSolved: () => geloest = true);
    expect(p.solved, isFalse);
    expect(p.mitHilfe, isFalse);

    await _hilfeHolen(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(p.mitHilfe, isTrue);
    expect(p.mask, p.loesung, reason: 'alle Rohre richtig gedreht');
    expect(p.solved, isTrue);
    expect(geloest, isTrue);
    expect(p.taps, 0, reason: 'Hilfe ist kein Tipp des Kindes');
    expect(p.fehlerFuerRang, greaterThan(0), reason: 'zählt wie ein Fehler');
  });

  // -------------------------------------------------------- Schiebepuzzle

  testWidgets('Schiebepuzzle: Tipp auf nicht verschiebbares Teil ändert nichts', (
    tester,
  ) async {
    final p = createPuzzle(MinigameType.schiebepuzzle, 0, Random(1))
        as SchiebePuzzle;
    await _pump(tester, p);
    final brett = [...p.board];
    final toene = audio.played.length;
    final nicht = [
      for (var i = 0; i < p.size; i++)
        if (!p.kannSchieben(i)) i,
    ];
    expect(nicht, isNotEmpty);
    for (final i in nicht) {
      await tapKey(tester, 'schiebe-$i');
    }
    expect(p.board, brett);
    expect(p.moves, 0, reason: 'kein Zug gezählt');
    expect(audio.played.length, toene, reason: 'kein Ton, kein wrong');
    expect(find.text('Züge: 0'), findsOneWidget);

    // Gegenprobe: ein verschiebbares Teil zählt einen Zug.
    final geht = [
      for (var i = 0; i < p.size; i++)
        if (p.kannSchieben(i)) i,
    ].first;
    await tapKey(tester, 'schiebe-$geht');
    expect(p.moves, 1);
    expect(p.board, isNot(brett));
    expect(find.text('Züge: 1'), findsOneWidget);
  });

  // -------------------------------------------------------- Code-Knacker

  testWidgets('Code-Knacker: Pin-Legende und Versuchszähler stehen im Spiel', (
    tester,
  ) async {
    final p = createPuzzle(MinigameType.codeKnacker, 4, Random(1)) as CodePuzzle;
    await _pump(tester, p);
    expect(find.text('richtig'), findsOneWidget);
    expect(find.text('nur Farbe'), findsOneWidget);
    expect(find.text('1 von ${p.maxRows}'), findsOneWidget);
    for (final k in _falscherVersuch(p, 0)) {
      await tapKey(tester, 'code-$k');
    }
    expect(find.text('richtig'), findsOneWidget, reason: 'Legende bleibt');
    expect(find.text('nur Farbe'), findsOneWidget);
    expect(find.text('2 von ${p.maxRows}'), findsOneWidget);
  });

  testWidgets(
    'Code-Knacker: 10 Fehlversuche → Auflösung → Neuer Code → leeres Spiel',
    (tester) async {
      final handle = tester.ensureSemantics();
      var p = createPuzzle(MinigameType.codeKnacker, 4, Random(1)) as CodePuzzle;
      final erster = p;
      expect(p.maxRows, 10);
      late StateSetter neuesSpiel;
      var neu = 0;
      final pausen = <bool>[];
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                neuesSpiel = setState;
                return minigameViewFor(
                  p,
                  scale: 2,
                  onSolved: () {},
                  // Wie das Spiel: gescheitert → neues Rätsel derselben Art.
                  onFailed: () {
                    neu++;
                    neuesSpiel(
                      () => p = createPuzzle(
                        MinigameType.codeKnacker,
                        4,
                        Random(2),
                      ) as CodePuzzle,
                    );
                  },
                  onPause: pausen.add,
                );
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await dismissIntro(tester);

      for (var i = 0; i < 10; i++) {
        for (final k in _falscherVersuch(p, i)) {
          await tapKey(tester, 'code-$k');
        }
      }
      expect(p.rows.length, 10);
      expect(p.failed, isTrue);
      expect(p.solved, isFalse);
      expect(find.text('Fast!'), findsOneWidget, reason: 'Banderole');
      expect(find.text('Der Code:'), findsOneWidget);
      expect(find.text('richtig'), findsNothing, reason: 'Legende weg');
      expect(neu, 0, reason: 'kein Auto-Weiter');
      // Eigene Auflösung (manuellesEnde) wie vorher: Spiel-Uhr steht.
      expect(pausen, [true, false, true]);

      // 11. Versuch nicht möglich: keine Palette mehr, nur „Neuer Code“.
      for (var k = 0; k < p.colors; k++) {
        expect(find.byKey(ValueKey('code-$k')), findsNothing);
      }
      expect(find.byKey(const ValueKey('code-undo')), findsNothing);
      expect(find.byKey(const ValueKey('code-neu')), findsOneWidget);
      p.add(0); // auch am Modell: ohne Wirkung
      expect(p.rows.length, 10);
      await tester.pump(const Duration(seconds: 5));
      expect(neu, 0);
      expect(find.bySemanticsLabel('Neuer Code'), findsOneWidget,
          reason: 'genau ein Screenreader-Knoten');

      await tapKey(tester, 'code-neu');
      await tester.pump(const Duration(milliseconds: 100));
      expect(neu, 1);
      expect(pausen.take(4), [true, false, true, false], reason: 'frei');
      expect(identical(p, erster), isFalse, reason: 'neues Rätsel');
      expect(p.rows, isEmpty, reason: '0 Versuche');
      expect(p.currentFilled, 0);
      await dismissIntro(tester);
      expect(find.text('Fast!'), findsNothing);
      expect(find.text('Der Code:'), findsNothing);
      expect(find.text('Code-Knacker'), findsOneWidget);
      expect(find.text('1 von 10'), findsOneWidget);
      expect(find.bySemanticsLabel('Versuch 1: jetzt dran, noch leer.'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('code-0')), findsOneWidget);
      // Das neue Spiel nimmt Steine an.
      await tapKey(tester, 'code-0');
      expect(p.currentFilled, 1);
      handle.dispose();
    },
  );
}
