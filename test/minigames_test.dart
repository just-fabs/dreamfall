import 'dart:math';

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/lichter_aus.dart';
import 'package:dreamfall/minigames/logik.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/minigames/sudoku.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/minigames/was_kommt.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/minigames/wortraten.dart';
import 'package:dreamfall/pixel/minigame_neu.dart';
import 'package:flutter_test/flutter_test.dart';

const seeds = 200;

/// Prüft über die Spiel-Logik, dass der Endstand eine gültige Lösung ist
/// (nicht nur, dass `solved` wahr meldet).
bool gueltigeLoesung(Puzzle p) {
  switch (p) {
    case SudokuPuzzle s:
      return s.cells.indexed.every((e) => e.$2 == s.solution[e.$1]) &&
          SudokuPuzzle.isValid([...s.cells], s.size, s.boxW, s.boxH);
    case LogikPuzzle l:
      return [for (var i = 0; i < l.n; i++) l.placed[i]].toString() ==
              l.solution.toString() &&
          l.clues.every((c) => (l.solution[c.item] == c.house) == c.equal);
    case WortPuzzle w:
      return w.word.split('').every(w.guessed.contains) && !w.failed;
    case LichterPuzzle l:
      return !l.awake.contains(true);
    case CodePuzzle c:
      return c.rows.isNotEmpty &&
          c.rows.last.toString() == c.code.toString() &&
          c.feedback.last.exact == c.length;
    case SpieluhrPuzzle s:
      return s.round > s.rounds;
    case RechenPuzzle r:
      return r.index == r.tasks.length;
    case MusterPuzzle m:
      return m.index == m.tasks.length && m.filled == 0;
    case WaagePuzzle w:
      return w.index == w.tasks.length;
    case SchiebePuzzle s:
      return [for (var i = 0; i < s.board.length; i++) s.board[i] == i]
          .every((x) => x);
    case RohrePuzzle r:
      return r.strom.contains(r.zielReihe * r.breite + r.breite - 1) &&
          r.mask.length == r.loesung.length;
    case MemoryPuzzle m:
      return m.matched.every((x) => x) && m.pending.isEmpty;
    case WasPasstNichtPuzzle w:
      // Die laufende Aufgabe zeigt die richtige Karte, das Rätsel ist gelöst
      // (Hilfe löst das ganze Rätsel).
      return w.solved &&
          w.aufgabeGeloest &&
          w.karte(w.aufgabe.zielIndex) == WpnKartenZustand.richtig;
    case SpiegelPuzzle s:
      // Der Teich zeigt genau das Spiegelbild, das Rätsel ist gelöst.
      return s.solved && s.teichStimmt && s.teich.length == s.aufgabe.felder;
    case SternbildPuzzle s:
      // Alle Sterne verbunden: das Bild ist da, das Rätsel ist gelöst.
      return s.solved && s.aufgabe.sterne.length == s.aufgabe.anzahl;
    case SchattenPuzzle s:
      // Die laufende Aufgabe zeigt alle richtigen Karten, das Rätsel ist
      // gelöst (Hilfe löst das ganze Rätsel).
      return s.solved &&
          s.aufgabeGeloest &&
          s.aufgabe.richtigeKarten.every(
            (i) => s.karte(i) == SchattenKarte.richtig,
          );
  }
  return false;
}

/// Spielt ein Rätsel fehlerfrei, wie ein Kind, das die Lösung kennt.
void solvePerfectly(Puzzle p) {
  switch (p) {
    case SudokuPuzzle s:
      for (var i = 0; i < s.cells.length; i++) {
        if (s.cells[i] < 0) {
          expect(s.place(i ~/ s.size, i % s.size, s.solution[i]), isTrue);
        }
      }
    case LogikPuzzle l:
      for (var i = 0; i < l.n; i++) {
        if (l.placed[i] == null) expect(l.tap(i, l.solution[i]), isTrue);
      }
    case RechenPuzzle r:
      while (!r.solved) {
        expect(r.answer(r.current.answer), isTrue);
      }
    case WortPuzzle w:
      for (final c in w.word.split('').toSet()) {
        w.guess(c);
      }
    case LichterPuzzle li:
      for (final i in [...li.needed]) {
        li.press(i);
      }
    case SpieluhrPuzzle sp:
      while (!sp.solved) {
        final r = sp.press(sp.sequence[sp.inputPos]);
        expect(r, isNot(SpieluhrResult.wrong));
      }
    case MusterPuzzle m:
      while (!m.solved) {
        expect(m.answer(m.expected), isTrue);
      }
    case CodePuzzle c:
      for (final g in c.code) {
        c.add(g);
      }
    case SchiebePuzzle s:
      while (!s.solved) {
        expect(s.tap(s.hinweisPlatz), isTrue);
      }
    case RohrePuzzle r:
      for (final i in r.weg) {
        while (!r.solved && r.mask[i] != r.loesung[i]) {
          r.tap(i);
        }
      }
    case WaagePuzzle w:
      while (!w.solved) {
        expect(w.answer(w.current.fehlt), isTrue);
      }
    case WasPasstNichtPuzzle w:
      while (!w.solved) {
        expect(w.tippe(w.aufgabe.zielIndex), WpnTipp.richtig);
        w.weiter();
      }
    case SpiegelPuzzle s:
      // Jedes Feld so oft weiterschalten, bis es dem Spiegelbild gleicht
      // (leer → Stern → Mond → leer).
      for (var i = 0; i < s.aufgabe.felder; i++) {
        for (var n = 0; s.feld(i) != s.aufgabe.loesung[i]; n++) {
          expect(n, lessThan(3));
          s.tippe(i);
        }
      }
    case SternbildPuzzle s:
      for (var i = 0; i < s.aufgabe.anzahl; i++) {
        expect(s.tippe(i), isNot(SternTipp.falsch));
      }
    case SchattenPuzzle s:
      while (!s.solved) {
        for (final i in s.aufgabe.richtigeKarten) {
          expect(s.tippe(i), SchattenTipp.richtig);
        }
        s.weiter();
      }
    case MemoryPuzzle m:
      while (!m.solved) {
        final a = m.matched.indexOf(false);
        final b = [
          for (var i = 0; i < m.cards.length; i++)
            if (i != a && m.cards[i] == m.cards[a]) i,
        ].single;
        expect(m.flip(a), MemoryAusgang.aufgedeckt);
        expect(m.flip(b), MemoryAusgang.paar);
      }
  }
}

void main() {
  for (final type in topfMinigames) {
    group(type.label, () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        test('R$rang: $seeds Rätsel fehlerfrei lösbar', () {
          for (var seed = 0; seed < seeds; seed++) {
            final p = createPuzzle(type, rang, Random(seed));
            expect(p.type, type);
            expect(p.rang, rang);
            expect(p.solved, isFalse, reason: 'Seed $seed startet gelöst');
            solvePerfectly(p);
            expect(p.solved, isTrue, reason: 'Seed $seed');
            expect(p.mistakes, 0, reason: 'Seed $seed');
            expect(p.failed, isFalse);
          }
        });

        test('R$rang: Hilfe löst das Rätsel vollständig (D15)', () {
          for (var seed = 0; seed < seeds; seed++) {
            final p = createPuzzle(type, rang, Random(seed));
            expect(p.mitHilfe, isFalse);
            expect(p.canHint, isTrue);
            expect(p.loeseMitHilfe(), isTrue, reason: 'Seed $seed');
            expect(p.solved, isTrue, reason: 'Seed $seed');
            expect(p.failed, isFalse);
            expect(p.mitHilfe, isTrue);
            expect(gueltigeLoesung(p), isTrue, reason: 'Seed $seed ${p.type}');
            // Die Hilfe zählt für den Rang wie ein Fehler.
            expect(p.fehlerFuerRang, p.mistakes + 1, reason: 'Seed $seed');
            expect(p.fehlerFuerRang, greaterThan(0));
            // Ein gelöstes Rätsel braucht keine zweite Hilfe.
            expect(p.canHint, isFalse);
            expect(p.loeseMitHilfe(), isFalse);
          }
        });
      }
    });
  }

  group('Traum-Sudoku', () {
    test('genau eine Lösung, gültig, Größe und Lücken je Rang (8.7.2)', () {
      const lueckenZiel = [5, 7, 9, 12, 16, 20, 22];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < 60; seed++) {
          final s = SudokuPuzzle.generate(rang, Random(seed));
          expect(s.size, rang >= 3 ? 6 : 4);
          expect(
            SudokuPuzzle.isValid([...s.solution], s.size, s.boxW, s.boxH),
            isTrue,
          );
          expect(
            SudokuPuzzle.countSolutions(s.cells, s.size, s.boxW, s.boxH, 2),
            1,
          );
          final holes = s.cells.where((v) => v < 0).length;
          if (rang == 6) {
            expect(holes, inInclusiveRange(20, 22), reason: 'Seed $seed');
          } else {
            expect(holes, lueckenZiel[rang], reason: 'R$rang Seed $seed');
          }
        }
      }
    });

    test('falsches Symbol wird nicht gesetzt und zählt als Fehler', () {
      final s = SudokuPuzzle.generate(0, Random(1));
      final i = s.cells.indexOf(-1);
      final wrong = (s.solution[i] + 1) % s.size;
      expect(s.place(i ~/ s.size, i % s.size, wrong), isFalse);
      expect(s.cells[i], -1);
      expect(s.mistakes, 1);
    });
  });

  group('Logikrätsel', () {
    test('Bewohner, Hinweisarten und Hinweise je Rang (8.7.2)', () {
      const bewohner = [3, 3, 3, 4, 4, 4, 5];
      const nurUngleich = [false, false, true, false, false, true, false];
      // R0 und R3: reichlich Hinweise, sonst minimal viele.
      const minimal = [false, true, true, false, true, true, true];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < 100; seed++) {
          final l = LogikPuzzle.generate(rang, Random(seed));
          expect(l.n, bewohner[rang]);
          expect(LogikPuzzle.countSolutions(l.n, l.clues), 1);
          if (minimal[rang]) {
            for (var k = 0; k < l.clues.length; k++) {
              final fewer = [...l.clues]..removeAt(k);
              expect(
                LogikPuzzle.countSolutions(l.n, fewer),
                greaterThan(1),
                reason: 'R$rang Seed $seed: überflüssiger Hinweis',
              );
            }
          }
          expect(l.clues.length, lessThanOrEqualTo(14));
          if (nurUngleich[rang]) {
            expect(l.clues.every((c) => !c.equal), isTrue);
          }
        }
      }
    });

    test(
      'falsches Feld: Kreuz und Fehler; richtiges kreuzt Reihe und Spalte',
      () {
        final l = LogikPuzzle.generate(0, Random(3));
        final wrongHouse = (l.solution[0] + 1) % l.n;
        expect(l.tap(0, wrongHouse), isFalse);
        expect(l.crossed, contains((0, wrongHouse)));
        expect(l.mistakes, 1);
        expect(l.tap(0, l.solution[0]), isTrue);
        for (var k = 0; k < l.n; k++) {
          if (k != 0) expect(l.crossed, contains((k, l.solution[0])));
        }
      },
    );
  });

  group('Rechenquiz', () {
    test('Zahlenraum, Bilder, Übergang, 4 verschiedene Antworten (8.7.2)', () {
      const raum = [5, 10, 10, 20, 100, 100, 100];
      var mitUebergang = 0, r3Aufgaben = 0;
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < seeds; seed++) {
          final r = RechenPuzzle.generate(rang, Random(seed));
          expect(r.tasks.length, 3);
          for (final t in r.tasks) {
            expect(t.answer, inInclusiveRange(0, raum[rang]));
            expect(t.a, lessThanOrEqualTo(raum[rang]));
            expect(t.options.toSet().length, 4);
            expect(t.options, contains(t.answer));
            if (rang <= 1) expect(t.plus, isTrue, reason: 'R0–R1 nur Plus');
            expect(t.pictures, rang <= 2, reason: 'Bilder nur R0–R2');
            if (rang == 3) {
              // „Mit Übergang“: die meisten Aufgaben (14 + 5 gibt es auch).
              mitUebergang += RechenPuzzle.hatUebergang(t.a, t.b, t.op) ? 1 : 0;
              r3Aufgaben++;
            }
            if (rang == 4) {
              expect(t.op, isNot(Rechenart.mal));
              expect(RechenPuzzle.hatUebergang(t.a, t.b, t.op), isFalse);
            }
          }
        }
      }
      expect(mitUebergang / r3Aufgaben, greaterThan(0.6),
          reason: 'R3: die meisten Aufgaben mit Zehnerübergang');
    });
  });

  group('Wortraten', () {
    test('Kerzen gehen aus, nach 6 Fehlern neues Wort nötig', () {
      final w = WortPuzzle.generate(2, Random(5));
      final wrong = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
          .split('')
          .where((c) => !w.word.contains(c))
          .take(6);
      for (final c in wrong) {
        expect(w.guess(c), isFalse);
      }
      expect(w.candlesLeft, 0);
      expect(w.failed, isTrue);
      expect(w.guess(w.word[0]), isFalse, reason: 'nach Scheitern kein Raten');
    });

    test('Alterskurve: Länge, Bild, 1. Buchstabe, Kerzen (8.7.2)', () {
      const laenge = [(4, 4), (5, 5), (5, 5), (6, 6), (6, 7), (7, 8), (8, 8)];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < seeds; seed++) {
          final w = WortPuzzle.generate(rang, Random(seed));
          expect(
            w.word.length,
            inInclusiveRange(laenge[rang].$1, laenge[rang].$2),
            reason: 'R$rang ${w.word}',
          );
          expect(w.isRevealed(0), rang <= 1, reason: 'R$rang 1. Buchstabe');
          expect(w.candles, rang == 6 ? 5 : 6);
          expect(w.bildErlaubt, rang <= 3);
          if (!w.bildErlaubt) continue;
        }
      }
    });

    test('R0–R2: ein guter Teil der Wörter hat ein Bild (8.7.2)', () {
      // R3 soll laut Spec auch Bilder haben (KISSEN, DRACHE, RAKETE), dafür
      // fehlen noch Sprites: offen für Teil 2, deshalb hier nicht geprüft.
      for (var rang = 0; rang <= 2; rang++) {
        final mit = wortListen[rang].where((e) => wortBild(e.picture) != null);
        expect(mit.length / wortListen[rang].length, greaterThan(0.4),
            reason: 'R$rang');
      }
    });

    test('alle Wörter A–Z und höchstens 8 Buchstaben', () {
      for (final list in wortListen) {
        for (final e in list) {
          expect(e.word.length, lessThanOrEqualTo(WortPuzzle.maxLength));
          expect(RegExp(r'^[A-Z]+$').hasMatch(e.word), isTrue, reason: e.word);
        }
      }
    });
  });

  group('Lichter aus', () {
    test('Hinweis-Menge löst das Feld; Zusatzzüge zählen als Fehler', () {
      final li = LichterPuzzle.generate(1, Random(9));
      final first = li.needed.first;
      li.press(first);
      li.press(first); // hin und zurück = 2 unnötige Züge
      for (final i in [...li.needed]) {
        li.press(i);
      }
      expect(li.solved, isTrue);
      expect(li.mistakes, 2);
    });

    test('Gitter und Züge je Rang (8.7.2)', () {
      const gitter = [3, 3, 4, 4, 5, 5, 5];
      const zuege = [2, 3, 3, 4, 3, 4, 5];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        final li = LichterPuzzle.generate(rang, Random(rang));
        expect(li.n, gitter[rang]);
        expect(li.needed.length, zuege[rang]);
      }
    });
  });

  group('Spieluhr', () {
    test('falscher Ton: Fehler, Runde beginnt von vorn', () {
      final sp = SpieluhrPuzzle.generate(1, Random(2));
      expect(sp.press(sp.sequence[0]), SpieluhrResult.roundComplete);
      expect(sp.round, 2);
      final wrong = (sp.sequence[0] + 1) % 4;
      expect(sp.press(wrong), SpieluhrResult.wrong);
      expect(sp.inputPos, 0);
      expect(sp.round, 2);
      expect(sp.mistakes, 1);
    });

    test('nie dreimal derselbe Ton hintereinander', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < seeds; seed++) {
          final s = SpieluhrPuzzle.generate(rang, Random(seed)).sequence;
          for (var i = 2; i < s.length; i++) {
            expect(s[i] == s[i - 1] && s[i] == s[i - 2], isFalse);
          }
        }
      }
    });

    test('Melodielänge, Tasten (5. Ton ab R5), Vorspiel je Rang (8.7.2)', () {
      const toene = [3, 4, 5, 6, 7, 8, 9];
      const vorspiel = [700, 650, 600, 550, 500, 450, 400];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        final s = SpieluhrPuzzle.generate(rang, Random(rang));
        expect(s.sequence.length, toene[rang]);
        expect(s.pads, rang >= 5 ? 5 : 4);
        expect(s.vorspielMs, vorspiel[rang]);
        expect(s.sequence.every((v) => v < s.pads), isTrue);
      }
    });
  });

  group('Was kommt?', () {
    test('Antworten je Rang, alle Lücken-Antworten dabei (8.7.2)', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < seeds; seed++) {
          final m = MusterPuzzle.generate(rang, Random(seed));
          expect(m.tasks.length, 3);
          for (final t in m.tasks) {
            expect(t.options.toSet().length, MusterPuzzle.antworten[rang]);
            expect(t.options.length, MusterPuzzle.antworten[rang]);
            for (var k = 0; k < t.gaps.length; k++) {
              expect(t.options, contains(t.answerAt(k)));
            }
            expect(t.gaps.length, rang == 6 ? 2 : 1, reason: 'R$rang');
          }
        }
      }
    });
  });

  group('Code-Knacker', () {
    test('Rückmeldung schwarz/weiß korrekt', () {
      final f = CodePuzzle.evaluate([0, 1, 2, 3], [0, 2, 1, 4]);
      expect(f.exact, 1);
      expect(f.near, 2);
    });

    test('Alterskurve: Länge, Farben, nie Doppelte (D16), Versuche (8.7.2)', () {
      const laenge = [3, 3, 4, 4, 4, 4, 5];
      const farben = [3, 4, 4, 5, 6, 6, 6];
      const versuche = [6, 7, 8, 10, 10, 10, 10];
      const richtwert = [3, 4, 5, 6, 6, 7, 7];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < seeds; seed++) {
          final c = CodePuzzle.generate(rang, Random(seed));
          expect(c.length, laenge[rang]);
          expect(c.colors, farben[rang]);
          expect(c.maxRows, versuche[rang]);
          expect(c.richtwert, richtwert[rang]);
          expect(c.code.every((x) => x < c.colors), isTrue);
          expect(c.code.toSet().length, c.length, reason: 'R$rang Seed $seed');
        }
      }
    });

    List<int> falscherVersuch(CodePuzzle c) => [
      for (var i = 0; i < c.length; i++)
        i == 0 ? (c.code[0] + 1) % c.colors : c.code[i],
    ];

    test('nach 10 Versuchen ist Schluss, Historie hat alle 10 mit Rückmeldung',
        () {
      final c = CodePuzzle.generate(3, Random(1));
      expect(c.maxRows, 10);
      final geraten = <List<int>>[];
      for (var r = 0; r < 10; r++) {
        expect(c.failed, isFalse, reason: 'Versuch ${r + 1} noch erlaubt');
        final g = falscherVersuch(c);
        geraten.add(g);
        g.forEach(c.add);
        expect(c.rows.length, r + 1);
        expect(c.triesLeft, 9 - r);
      }
      expect(c.failed, isTrue);
      expect(c.solved, isFalse);
      expect(c.rows, geraten, reason: 'volle Historie');
      expect(c.feedback.length, 10);
      for (var r = 0; r < 10; r++) {
        final erwartet = CodePuzzle.evaluate(c.code, geraten[r]);
        expect(c.feedback[r].exact, erwartet.exact);
        expect(c.feedback[r].near, erwartet.near);
      }
      // Ein 11. Versuch wird nicht mehr angenommen.
      c.add(0);
      expect(c.rows.length, 10);
      expect(c.rows, geraten);
    });

    test('Rang bestimmt die Höchstzahl: R0 6, R1 7, R2 8 Versuche', () {
      for (final (rang, n) in [(0, 6), (1, 7), (2, 8)]) {
        final c = CodePuzzle.generate(rang, Random(2));
        for (var r = 0; r < n; r++) {
          expect(c.failed, isFalse);
          falscherVersuch(c).forEach(c.add);
        }
        expect(c.failed, isTrue, reason: 'R$rang nach $n Versuchen');
        expect(c.rows.length, n);
      }
    });

    test('Fehler für den Rang = max(0, Versuche − Richtwert) (8.8.2)', () {
      for (final extra in [0, 1, 2, 3]) {
        final c = CodePuzzle.generate(3, Random(4)); // Richtwert 6
        for (var r = 0; r < c.richtwert + extra - 1; r++) {
          falscherVersuch(c).forEach(c.add);
        }
        c.code.forEach(c.add);
        expect(c.solved, isTrue);
        expect(c.rows.length, c.richtwert + extra);
        expect(c.mistakes, extra, reason: '$extra über dem Richtwert');
      }
    });

    test('Löschen nimmt nur den letzten Stein der aktuellen Zeile', () {
      final c = CodePuzzle.generate(3, Random(5));
      falscherVersuch(c).forEach(c.add);
      c.add(0);
      c.add(1);
      expect(c.currentFilled, 2);
      c.removeLast();
      expect(c.currentFilled, 1);
      expect(c.rows.length, 1, reason: 'frühere Zeilen bleiben');
    });
  });

  group('Schwierigkeit passt sich an (8.7.5)', () {
    test('fehlerfrei → +1, ≥ 3 Fehler → −1, Grenzen R0 und R6', () {
      final d = DifficultyTracker(
        alter: 7,
        raenge: {MinigameType.sudoku: 4},
      );
      expect(d.rangFor(MinigameType.sudoku), 4);
      d.record(MinigameType.sudoku, mistakes: 0);
      expect(d.rangFor(MinigameType.sudoku), 5);
      d.record(MinigameType.sudoku, mistakes: 0);
      expect(d.rangFor(MinigameType.sudoku), 6);
      d.record(MinigameType.sudoku, mistakes: 0);
      expect(d.rangFor(MinigameType.sudoku), 6, reason: 'max R6');
      d.record(MinigameType.sudoku, mistakes: 1);
      expect(d.rangFor(MinigameType.sudoku), 6, reason: '1 Fehler bleibt');
      d.record(MinigameType.sudoku, mistakes: 3);
      expect(d.rangFor(MinigameType.sudoku), 5);
      d.record(MinigameType.wortraten, mistakes: 0, failed: true);
      expect(d.rangFor(MinigameType.wortraten), 2, reason: 'Start R3 → R2');
      expect(d.rangFor(MinigameType.logik), 3, reason: 'je Spiel getrennt');
    });

    test('zwei Fehlschläge in Folge: −2; schnell fehlerfrei: +2', () {
      final d = DifficultyTracker(alter: 9);
      expect(d.rangFor(MinigameType.rechnen), 5);
      d.record(MinigameType.rechnen, mistakes: 0, failed: true);
      expect(d.rangFor(MinigameType.rechnen), 4);
      d.record(MinigameType.rechnen, mistakes: 0, failed: true);
      expect(d.rangFor(MinigameType.rechnen), 2, reason: 'sofort −2');
      d.record(MinigameType.rechnen, mistakes: 0, schnell: true);
      expect(d.rangFor(MinigameType.rechnen), 4);
      d.record(MinigameType.rechnen, mistakes: 0, failed: true);
      expect(d.rangFor(MinigameType.rechnen), 3);
      d.record(MinigameType.rechnen, mistakes: 1);
      d.record(MinigameType.rechnen, mistakes: 0, failed: true);
      expect(d.rangFor(MinigameType.rechnen), 2,
          reason: 'Erfolg dazwischen setzt die Folge zurück: nur −1');
    });

    test('Startrang aus dem Alter und Level-Bonus (8.7.1)', () {
      expect([for (var a = 4; a <= 9; a++) startRangFuerAlter(a)],
          [0, 1, 2, 3, 4, 5]);
      for (final (level, bonus7, bonus4) in [
        (1, 0, 0),
        (8, 0, 0),
        (9, 1, 1),
        (12, 1, 1),
        (13, 2, 1),
        (16, 2, 1),
      ]) {
        expect(levelBonus(level, 7), bonus7, reason: 'Level $level Alter 7');
        expect(levelBonus(level, 6), bonus7, reason: 'Level $level Alter 6');
        expect(levelBonus(level, 4), bonus4, reason: 'Level $level Alter 4');
        expect(levelBonus(level, 5), bonus4, reason: 'Level $level Alter 5');
      }
      expect(effektiverRang(5, 16, 9), 6, reason: 'höchstens R6');
      expect(effektiverRang(3, 13, 7), 5);
      expect(effektiverRang(0, 13, 4), 1);
    });
  });
}
