import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/lichter_aus.dart';
import 'package:dreamfall/minigames/logik.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/minigames/sudoku.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/minigames/was_kommt.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/minigames/wortraten.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  expect(f, findsOneWidget, reason: 'Knopf $key fehlt');
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 30));
  // Code-Knacker: volle Reihe wird erst nach 350 ms ausgewertet (Spec 8.8.1).
  if (RegExp(r'^code-\d+$').hasMatch(key)) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Erklärung wegtippen („Los!“), falls sie noch offen ist.
Future<void> dismissIntro(WidgetTester tester) async {
  final los = find.byKey(const ValueKey('minigame-los'));
  if (los.evaluate().isNotEmpty) {
    await tester.tap(los);
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// Löst das Rätsel nur über Antippen der Oberfläche.
Future<void> solveByTapping(WidgetTester tester, Puzzle p) async {
  await dismissIntro(tester);
  switch (p) {
    case RechenPuzzle r:
      while (!r.solved) {
        await tapKey(
          tester,
          'rechnen-${r.current.options.indexOf(r.current.answer)}',
        );
      }
    case MusterPuzzle m:
      while (!m.solved) {
        await tapKey(
          tester,
          'muster-${m.current.options.indexOf(m.expected)}',
        );
      }
    case LichterPuzzle l:
      for (final i in [...l.needed]) {
        await tapKey(tester, 'licht-$i');
      }
    case SpieluhrPuzzle s:
      while (!s.solved) {
        // Vorführung abwarten, dann nachspielen.
        await tester.pump(const Duration(seconds: 5));
        final round = s.round;
        for (var k = 0; k < round; k++) {
          await tapKey(tester, 'spieluhr-${s.sequence[k]}');
        }
      }
    case WortPuzzle w:
      for (final c in w.word.split('').toSet()) {
        if (!w.guessed.contains(c)) await tapKey(tester, 'wort-$c');
      }
    case CodePuzzle c:
      for (final g in c.code) {
        await tapKey(tester, 'code-$g');
      }
    case SudokuPuzzle s:
      for (var i = 0; i < s.cells.length; i++) {
        if (s.cells[i] >= 0) continue;
        await tapKey(tester, 'sudoku-cell-$i');
        await tapKey(tester, 'sudoku-sym-${s.solution[i]}');
      }
    case LogikPuzzle l:
      for (var i = 0; i < l.n; i++) {
        if (l.placed[i] == null) {
          await tapKey(tester, 'logik-$i-${l.solution[i]}');
        }
      }
    case SchiebePuzzle s:
      // Den Weg der Hilfe tippen: Teil neben der Lücke.
      for (var n = 0; !s.solved; n++) {
        expect(n, lessThan(400), reason: 'Schiebepuzzle löst sich nicht');
        await tapKey(tester, 'schiebe-${s.hinweisPlatz}');
      }
    case RohrePuzzle r:
      for (final i in r.weg) {
        for (var n = 0; !r.solved && r.mask[i] != r.loesung[i]; n++) {
          expect(n, lessThan(4), reason: 'Rohr $i dreht nicht');
          await tapKey(tester, 'rohr-$i');
        }
      }
    case WaagePuzzle w:
      for (var n = 0; !w.solved; n++) {
        expect(n, lessThan(20), reason: 'Waage löst sich nicht');
        await tapKey(
          tester,
          'waage-${w.current.options.indexOf(w.current.fehlt)}',
        );
      }
    case SchattenPuzzle s:
      // Richtige Karten tippen; nach jeder Aufgabe läuft das Spiel nach
      // 800 ms weiter. Nach der letzten steht die Lösung (Bild, bei den
      // ersten drei Rätseln auch das Wölkchen) kurz da, dann „Geschafft!“.
      for (var n = 0; !s.solved; n++) {
        expect(n, lessThan(3), reason: 'Schattenbilder löst sich nicht');
        for (final i in s.aufgabe.richtigeKarten) {
          await tapKey(tester, 'schatten-karte-$i');
        }
        if (!s.solved) await tester.pump(const Duration(milliseconds: 850));
      }
      await schattenBisGeschafft(tester);
    case WasPasstNichtPuzzle w:
      // Die richtige Karte tippen; nach jeder Aufgabe läuft das Spiel nach
      // 800 ms weiter. Nach der letzten steht die Lösung 0,8 s, dann
      // „Geschafft!“.
      for (var n = 0; !w.solved; n++) {
        expect(n, lessThan(3), reason: 'Was passt nicht? löst sich nicht');
        await tapKey(tester, 'passt-karte-${w.aufgabe.zielIndex}');
        if (!w.solved) await tester.pump(const Duration(milliseconds: 850));
      }
      await schattenBisGeschafft(tester);
    case SpiegelPuzzle s:
      // Teich-Felder so lange weiterschalten, bis sie dem Spiegelbild
      // gleichen (Tipp-Zyklus leer → Stern → Mond → leer). Danach steht die
      // Welle 0,5 s, dann „Geschafft!“.
      for (var i = 0; i < s.aufgabe.felder; i++) {
        for (var n = 0; s.feld(i) != s.aufgabe.loesung[i]; n++) {
          expect(n, lessThan(3), reason: 'Spiegelbild: Feld $i');
          await tapKey(tester, 'spiegel-feld-$i');
        }
      }
      expect(s.solved, isTrue);
      await schattenBisGeschafft(tester);
    case SternbildPuzzle s:
      // Sterne der Reihe nach antippen; danach laufen die Linien, das Bild
      // erscheint in 600 ms, dann „Geschafft!“.
      for (var i = 0; i < s.aufgabe.anzahl; i++) {
        await tapKey(tester, 'stern-$i');
      }
      expect(s.solved, isTrue);
      await schattenBisGeschafft(tester);
    case MemoryPuzzle m:
      for (var n = 0; !m.solved; n++) {
        expect(n, lessThan(40), reason: 'Memory löst sich nicht');
        final a = m.matched.indexOf(false);
        final b = [
          for (var i = 0; i < m.cards.length; i++)
            if (i != a && m.cards[i] == m.cards[a]) i,
        ].single;
        await tapKey(tester, 'memory-$a');
        await tapKey(tester, 'memory-$b');
      }
  }
}

/// Wartet in 50-ms-Schritten (höchstens 3 s), bis „Geschafft!“ steht: bei
/// Schattenbilder zeigt das Spiel erst die Lösung (ux-spec 10.1).
Future<void> schattenBisGeschafft(WidgetTester tester) async {
  for (var n = 0; n < 60 && find.text('Geschafft!').evaluate().isEmpty; n++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
