// Logik der vier neuen Minigames (UX-Spec (Vault) 8.1), „Lichter aus“ ab 8
// über den Level-Plan (8.1.6) und die Musik-Pause (8.2). Reines Dart.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:flutter_test/flutter_test.dart';

/// 1000 Aufgaben je Rang (8.1.0); das Schiebepuzzle sucht in R3/R4 die
/// kürzeste Lösung und bekommt weniger.
const viele = 1000;

void main() {
  group('Schiebepuzzle', () {
    test('immer lösbar und nie schon gelöst, alle Ränge', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        final n = rang >= 5 ? 200 : viele;
        for (var seed = 0; seed < n; seed++) {
          final p = SchiebePuzzle.generate(rang, Random(seed));
          expect(p.solved, isFalse, reason: 'R$rang Seed $seed');
          expect(
            SchiebePuzzle.loesbar(p.board, p.n),
            isTrue,
            reason: 'R$rang Seed $seed unlösbar (Parität)',
          );
          expect([...p.board]..sort(), List.generate(p.size, (i) => i));
          expect(p.n, 3, reason: 'D16: nie 4×4');
          expect(p.zahlen, rang <= 4, reason: 'Zahlen nur R0–R4');
        }
      }
    });

    test('D16: Tabelle ist 3×3, R0–R4 mit Zahlen, nie 4×4', () {
      expect(SchiebePuzzle.tabelle.length, rangAnzahl);
      expect([for (final c in SchiebePuzzle.tabelle) c.n], everyElement(3));
      expect([for (final c in SchiebePuzzle.tabelle) c.zahlen],
          [true, true, true, true, true, false, false]);
      expect([for (final c in SchiebePuzzle.tabelle) c.mischzuege],
          [4, 6, 10, 14, 20, 0, 0]);
      expect([for (final c in SchiebePuzzle.tabelle) c.mindestLoesung],
          [0, 0, 0, 0, 0, 14, 20]);
    });

    test('Mischung nach Tabelle: Züge bzw. Mindestlösung', () {
      const mischzuege = {0: 4, 1: 6, 2: 10, 3: 14, 4: 20};
      for (var seed = 0; seed < 100; seed++) {
        for (final e in mischzuege.entries) {
          final p = SchiebePuzzle.generate(e.key, Random(seed));
          expect(p.restweg, e.value, reason: 'R${e.key}');
          expect(p.referenz, e.value);
        }
        expect(SchiebePuzzle.generate(5, Random(seed)).referenz,
            greaterThanOrEqualTo(14));
        expect(SchiebePuzzle.generate(6, Random(seed)).referenz,
            greaterThanOrEqualTo(20));
      }
    });

    test('Lösungsweg führt zur Lösung (Rückwärts-Erzeugung geht auf)', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < 50; seed++) {
          final p = SchiebePuzzle.generate(rang, Random(seed));
          var schritte = 0;
          while (!p.solved) {
            expect(p.tap(p.hinweisPlatz), isTrue);
            expect(++schritte, lessThan(300));
          }
        }
      }
    });

    test('Hilfe schiebt alle Teile an ihren Platz, ohne Zug des Kindes', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        final p = SchiebePuzzle.generate(rang, Random(rang + 1));
        p.tap(p.blank == 0 ? 1 : 0);
        final zuege = p.moves;
        expect(p.loeseMitHilfe(), isTrue);
        expect(p.board, List.generate(p.size, (i) => i));
        expect(p.moves, zuege, reason: 'Hilfe ist kein Zug des Kindes');
      }
    });

    test('Tipp: nur Reihe/Spalte der Lücke, Teile rutschen zusammen (1 Zug)',
        () {
      final p = SchiebePuzzle.generate(2, Random(3));
      final luecke = p.blank;
      final n = p.n;
      final daneben = [
        for (var i = 0; i < p.size; i++)
          if (i != luecke && i ~/ n != luecke ~/ n && i % n != luecke % n) i,
      ];
      final vorher = [...p.board];
      expect(p.tap(daneben.first), isFalse);
      expect(p.board, vorher, reason: 'Tipp daneben bewirkt nichts');
      expect(p.moves, 0);
      final inReihe = [
        for (var i = 0; i < p.size; i++)
          if (p.kannSchieben(i)) i,
      ];
      expect(inReihe.length, 2 * (n - 1));
      final fern = inReihe.firstWhere((i) =>
          (i ~/ n - luecke ~/ n).abs() + (i % n - luecke % n).abs() == 2);
      expect(p.tap(fern), isTrue);
      expect(p.moves, 1, reason: 'zwei Teile rutschen, ein Zug');
      expect(p.blank, fern);
    });

    test('Fehler für den Rang: Z ≤ 2·L → 0, ≤ 3·L → 1, ≤ 4·L → 2, sonst 3', () {
      final p = SchiebePuzzle.generate(0, Random(1)); // L = 4
      for (final (z, fehler) in [(8, 0), (9, 1), (12, 1), (13, 2), (16, 2), (17, 3)]) {
        p.moves = z;
        expect(p.mistakes, fehler, reason: '$z Züge');
      }
      p.moves = 8;
      expect(p.mistakes, 0);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.mistakes, 0, reason: 'Züge bleiben, wie sie waren');
      expect(p.fehlerFuerRang, 1, reason: 'die Hilfe zählt wie ein Fehler');
    });
  });

  group('Rohre verbinden', () {
    test('jede Aufgabe hat eine gültige Lösung, ist nicht gelöst', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < viele; seed++) {
          final p = RohrePuzzle.generate(rang, Random(seed));
          expect(p.solved, isFalse, reason: 'R$rang Seed $seed startet gelöst');
          // Lösung einsetzen → Strom erreicht das Glas.
          final probe = [...p.mask];
          for (var i = 0; i < p.mask.length; i++) {
            p.mask[i] = p.loesung[i];
          }
          expect(p.solved, isTrue, reason: 'R$rang Seed $seed: keine Lösung');
          for (var i = 0; i < probe.length; i++) {
            p.mask[i] = probe[i];
          }
        }
      }
    });

    test('Raster, Weglänge, Formen und Mindest-Tipps je Rang (8.7.2)', () {
      const raster = [(3, 3), (4, 4), (4, 5), (5, 5), (5, 6), (6, 6), (6, 7)];
      const weg = [5, 7, 8, 9, 11, 13, 15];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < 200; seed++) {
          final p = RohrePuzzle.generate(rang, Random(seed));
          expect((p.breite, p.hoehe), raster[rang]);
          expect(p.weg.length, weg[rang]);
          expect(p.weg.first ~/ p.breite, p.startReihe);
          expect(p.weg.first % p.breite, 0, reason: 'Weg beginnt links');
          expect(p.weg.last ~/ p.breite, p.zielReihe);
          expect(p.weg.last % p.breite, p.breite - 1, reason: 'endet rechts');
          // Selbstvermeidend: jede Zelle höchstens einmal.
          expect(p.weg.toSet().length, p.weg.length);
          final formen = {for (final m in p.loesung) rohrForm(m)};
          if (rang >= 2) expect(formen, contains(RohrForm.tStueck));
          if (rang >= 5) expect(formen, contains(RohrForm.kreuz));
          if (rang <= 1) {
            expect(formen.contains(RohrForm.kreuz), isFalse);
            expect(formen.contains(RohrForm.tStueck), isFalse);
          }
          // Mindestens die Hälfte der (drehbaren) Wegstücke ist falsch.
          final falsch = p.weg.where((i) => p.mask[i] != p.loesung[i]).length;
          expect(falsch * 2, greaterThanOrEqualTo(p.weg.length - 2 * p.cfg.kreuze),
              reason: 'R$rang Seed $seed');
          expect(p.minTipps, greaterThan(0));
        }
      }
    });

    test('Drehen im Uhrzeigersinn, Strom wird neu berechnet', () {
      expect(rohrDrehen(rohrN), rohrO);
      expect(rohrDrehen(rohrO), rohrS);
      expect(rohrDrehen(rohrS), rohrW);
      expect(rohrDrehen(rohrW), rohrN);
      expect(rohrDrehen(rohrN | rohrO), rohrO | rohrS);
      final p = RohrePuzzle.generate(0, Random(1));
      final i = p.ersterFalscher;
      expect(i, isNonNegative);
      var drehungen = 0;
      while (p.mask[i] != p.loesung[i]) {
        p.tap(i);
        drehungen++;
      }
      expect(drehungen, inInclusiveRange(1, 3));
      expect(p.taps, drehungen);
      final start = p.startReihe * p.breite;
      if (p.mask[start] & rohrW != 0) expect(p.strom, contains(start));
    });

    test('Fehler für den Rang nach Tipps T gegen Mindest-Tipps M (8.1.5)', () {
      final p = RohrePuzzle.generate(1, Random(2));
      final m = p.minTipps;
      for (final (t, fehler) in [
        (m + 3, 0),
        (m + 4, 1),
        ((1.5 * m + 3).floor(), 1),
        ((1.5 * m + 3).floor() + 1, 2),
        (2 * m + 3, 2),
        (2 * m + 4, 3),
      ]) {
        p.taps = t;
        expect(p.mistakes, fehler, reason: 'T=$t, M=$m');
      }
    });

    test('Hilfe dreht alle Rohre richtig, der Strom fließt', () {
      final p = RohrePuzzle.generate(3, Random(4));
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.mask, p.loesung);
      expect(p.ersterFalscher, -1);
      expect(p.solved, isTrue);
      expect(p.taps, 0, reason: 'Hilfe ist kein Tipp des Kindes');
    });
  });

  group('Waage', () {
    test('genau eine richtige Antwort, Gleichung stimmt, alle Ränge', () {
      const raum = [5, 10, 10, 20, 50, 100, 100];
      const links = [(1, 1), (2, 2), (2, 2), (2, 3), (3, 3), (3, 3), (3, 3)];
      const rechts = [(0, 0), (1, 1), (1, 1), (1, 2), (2, 2), (2, 2), (3, 3)];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < viele; seed++) {
          final w = WaagePuzzle.generate(rang, Random(seed));
          expect(w.tasks.length, 3);
          expect({for (final t in w.tasks) t.gleichung}.length, 3);
          for (final t in w.tasks) {
            expect(t.options.where((o) => o == t.fehlt).length, 1,
                reason: 'R$rang Seed $seed: genau eine richtige Antwort');
            expect(t.options.toSet().length, t.options.length,
                reason: 'alle verschieden');
            expect(t.options.length, rang <= 2 ? 3 : 4);
            expect(t.options.every((o) => o > 0), isTrue, reason: 'nie ≤ 0');
            expect(t.links.every((x) => x > 0), isTrue);
            expect(t.rechts.every((x) => x > 0), isTrue);
            expect(t.fehlt, greaterThan(0));
            expect(t.summeLinks, t.summeRechts + t.fehlt);
            expect(t.summeLinks, lessThanOrEqualTo(raum[rang]));
            expect(t.links.length, inInclusiveRange(links[rang].$1, links[rang].$2));
            expect(t.rechts.length, inInclusiveRange(rechts[rang].$1, rechts[rang].$2));
            for (final o in t.options) {
              final abstand = (o - t.fehlt).abs();
              if (o == t.fehlt) continue;
              expect(abstand <= 3 || (rang >= 5 && abstand == 10), isTrue,
                  reason: 'R$rang falsche Antwort $o nahe an ${t.fehlt}');
            }
          }
        }
      }
    });

    test('Zehnerübergang in R6, Punkte statt Zahlen in R0–R1', () {
      for (var seed = 0; seed < 200; seed++) {
        for (final t in WaagePuzzle.generate(6, Random(seed)).tasks) {
          expect(t.summeRechts % 10 + t.fehlt % 10, greaterThanOrEqualTo(10));
        }
      }
      expect(WaagePuzzle.generate(0, Random(1)).punkte, isTrue);
      expect(WaagePuzzle.generate(1, Random(1)).punkte, isTrue);
      expect(WaagePuzzle.generate(2, Random(1)).punkte, isFalse);
      expect(WaagePuzzle.generate(1, Random(1)).gleichungZeigen, isFalse);
      expect(WaagePuzzle.generate(2, Random(1)).gleichungZeigen, isTrue);
    });

    test('falscher Tipp zählt; ausgegraut wird nie die richtige Antwort', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        final w = WaagePuzzle.generate(rang, Random(7));
        final t = w.current;
        final falsche = [for (final o in t.options) if (o != t.fehlt) o];
        expect(w.answer(falsche[0]), isFalse);
        expect(w.mistakes, 1);
        expect(w.answer(falsche[0]), isFalse, reason: 'schon getippt');
        expect(w.mistakes, 1, reason: 'zählt nicht doppelt');
        expect(w.answer(falsche[1]), isFalse);
        expect(w.mistakes, 2);
        // Ab dem 2. Fehler darf ein Knopf wegfallen, aber nie so, dass nur
        // noch die richtige Antwort übrig bleibt (Spec 8.1.3 sähe das bei
        // ≤ 4 Knöpfen vor; die Auswahl bliebe sonst ohne Raten).
        expect(w.sichtbar, contains(t.fehlt));
        expect(w.sichtbar.length, greaterThanOrEqualTo(2));
        expect(w.answer(t.fehlt), isTrue);
        expect(w.index, 1);
        expect(w.wrong, isEmpty);
        expect(w.hidden, isEmpty);
      }
    });

    test('Hilfe wählt für alle Aufgaben die richtige Antwort', () {
      final w = WaagePuzzle.generate(5, Random(8));
      w.answer(w.current.options.firstWhere((o) => o != w.current.fehlt));
      expect(w.mistakes, 1);
      expect(w.loeseMitHilfe(), isTrue);
      expect(w.index, w.tasks.length);
      expect(w.mistakes, 1, reason: 'der Fehler davor bleibt, kein neuer');
      expect(w.fehlerFuerRang, 2);
    });

    test('3 richtige Antworten lösen das Rätsel', () {
      final w = WaagePuzzle.generate(3, Random(9));
      for (var i = 0; i < 3; i++) {
        expect(w.solved, isFalse);
        expect(w.answer(w.current.fehlt), isTrue);
      }
      expect(w.solved, isTrue);
      expect(w.mistakes, 0);
    });
  });

  group('Memory', () {
    test('nur vollständige Paare, Karten passen zum Raster, alle Ränge', () {
      const raster = [(2, 3), (2, 4), (3, 4), (4, 4), (4, 5), (4, 6), (5, 6)];
      const paare = [3, 4, 6, 8, 10, 12, 15];
      for (var rang = 0; rang < rangAnzahl; rang++) {
        for (var seed = 0; seed < viele; seed++) {
          final m = MemoryPuzzle.generate(rang, Random(seed));
          expect(m.paare, paare[rang]);
          expect(m.cards.length, 2 * paare[rang]);
          expect(m.cards.length, raster[rang].$1 * raster[rang].$2);
          final anzahl = <int, int>{};
          for (final c in m.cards) {
            anzahl[c] = (anzahl[c] ?? 0) + 1;
            expect(c, inInclusiveRange(0, memoryMotive.length - 1));
          }
          expect(anzahl.length, paare[rang]);
          expect(anzahl.values.every((n) => n == 2), isTrue,
              reason: 'R$rang Seed $seed: unvollständiges Paar');
          expect(m.solved, isFalse);
          if (rang >= 4) {
            final gruppen = [
              for (final g in memoryAehnlich)
                if (anzahl.containsKey(g.$1) && anzahl.containsKey(g.$2)) g,
            ];
            expect(gruppen.length, greaterThanOrEqualTo(2),
                reason: 'R$rang Seed $seed: ähnliche Motive');
          }
        }
      }
    });

    test('Fehlpaar sperrt Tipps bis zum Umdrehen; Zeit je Rang', () {
      final m = MemoryPuzzle.generate(1, Random(3));
      const a = 0;
      final b = [
        for (var i = 1; i < m.cards.length; i++)
          if (m.cards[i] != m.cards[a]) i,
      ].first;
      expect(m.flip(a), MemoryAusgang.aufgedeckt);
      expect(m.flip(a), MemoryAusgang.ignoriert, reason: 'offene Karte');
      expect(m.flip(b), MemoryAusgang.fehlpaar);
      expect(m.gesperrt, isTrue);
      final c = [
        for (var i = 0; i < m.cards.length; i++)
          if (i != a && i != b) i,
      ].first;
      expect(m.flip(c), MemoryAusgang.ignoriert, reason: 'gesperrt');
      expect(m.fehlpaare, 1);
      m.verdecken();
      expect(m.gesperrt, isFalse);
      expect(m.faceUp.contains(true), isFalse);
      expect(MemoryPuzzle.tabelle[2].fehlpaarMs, 900);
      expect(MemoryPuzzle.tabelle[3].fehlpaarMs, 700);
      expect(MemoryPuzzle.tabelle[6].fehlpaarMs, 700);
    });

    test('Fehler für den Rang: F ≤ P → 0, ≤ 1,5·P → 1, ≤ 2·P → 2, sonst 3', () {
      final m = MemoryPuzzle.generate(3, Random(1)); // P = 8
      for (final (f, fehler) in [(8, 0), (9, 1), (12, 1), (13, 2), (16, 2), (17, 3)]) {
        m.fehlpaare = f;
        expect(m.mistakes, fehler, reason: '$f Fehlpaare');
      }
    });

    test('Hilfe deckt alle Paare auf, auch mitten in einem Fehlpaar', () {
      final m = MemoryPuzzle.generate(2, Random(5));
      final a = m.cards.indexWhere((c) => c == m.cards[0], 1);
      final b = m.cards.indexWhere((c) => c != m.cards[0]);
      m.flip(0);
      m.flip(b);
      expect(m.gesperrt, isTrue, reason: 'Fehlpaar sichtbar');
      expect(a, greaterThan(0));
      expect(m.loeseMitHilfe(), isTrue);
      expect(m.matched.every((x) => x), isTrue);
      expect(m.gesperrt, isFalse);
      expect(m.gefunden, m.paare);
    });
  });

  group('Code-Knacker D16: nie doppelte Farben', () {
    test('alle Ränge × 200 Seeds: Farben in der Lösung paarweise verschieden', () {
      for (var rang = 0; rang < rangAnzahl; rang++) {
        final cfg = CodePuzzle.tabelle[rang];
        for (var seed = 0; seed < 200; seed++) {
          final p = CodePuzzle.generate(rang, Random(seed));
          expect(p.code.length, cfg.laenge);
          expect(p.code.toSet().length, p.code.length,
              reason: 'R$rang Seed $seed: ${p.code}');
          expect(p.code.every((c) => c >= 0 && c < cfg.farben), isTrue);
        }
      }
    });

    test('R5 = Länge 4, 6 Farben, 10 Versuche, Richtwert 7', () {
      final r5 = CodePuzzle.tabelle[5];
      expect((r5.laenge, r5.farben, r5.versuche, r5.richtwert), (4, 6, 10, 7));
    });
  });

  group('Wortraten erst ab 7 (D16)', () {
    test('Alter 4–6: nie, alle 16 Level × mehrere Seeds', () {
      for (var alter = 4; alter <= 6; alter++) {
        expect(wortratenErlaubt(alter), isFalse);
        expect(minigamesFuerAlter(alter), isNot(contains(MinigameType.wortraten)));
        for (var level = 1; level <= 16; level++) {
          for (var seed = 0; seed < 20; seed++) {
            final plan = LevelPlan.generate(level: level, seed: seed, alter: alter);
            expect(plan.puzzleTypes, isNot(contains(MinigameType.wortraten)),
                reason: 'Alter $alter Level $level Seed $seed');
          }
        }
        // Alle übrigen 10 Typen kommen über die 16 Level vor.
        final alle = {
          for (var level = 1; level <= 16; level++)
            ...LevelPlan.typesForLevel(level, 2, alter: alter),
        };
        expect(alle.length, 13,
            reason: 'Alter $alter (10 alte plus Schattenbilder, Spiegelbild und Was passt nicht?)');
      }
    });

    test('Alter 7–9: Wortraten kommt vor; Mindestalter 7; Rang bleibt gespeichert', () {
      expect(wortratenMindestalter, 7);
      for (var alter = 7; alter <= 9; alter++) {
        expect(wortratenErlaubt(alter), isTrue);
        final alle = {
          for (var level = 1; level <= 16; level++)
            ...LevelPlan.typesForLevel(level, 2, alter: alter),
        };
        expect(alle, contains(MinigameType.wortraten), reason: 'Alter $alter');
      }
      for (var alter = 4; alter <= 6; alter++) {
        expect(startRaenge(alter).containsKey(MinigameType.wortraten), isTrue);
      }
    });
  });

  group('„Lichter aus“ erst ab 8 (Level-Plan, 8.1.6)', () {
    test('Alter 4–7: nie, in allen 16 Leveln und vielen Seeds', () {
      for (var alter = 4; alter <= 7; alter++) {
        for (var level = 1; level <= 16; level++) {
          for (var seed = 0; seed < 40; seed++) {
            final plan = LevelPlan.generate(level: level, seed: seed, alter: alter);
            expect(plan.puzzleTypes, isNot(contains(MinigameType.lichterAus)),
                reason: 'Alter $alter Level $level Seed $seed');
            expect(plan.puzzleTypes.toSet().length, plan.puzzleTypes.length);
          }
        }
        // Alle anderen 11 Typen kommen über die 16 Level vor.
        final alle = {
          for (var level = 1; level <= 16; level++)
            ...LevelPlan.typesForLevel(level, 2, alter: alter),
        };
        expect(alle.length, alter >= 7 ? 14 : 13,
            reason: 'Alter $alter (mit Schattenbilder, Spiegelbild und Was passt nicht?)');
      }
    });

    test('Alter 8–9: kommt vor (mindestens in einem Level)', () {
      for (var alter = 8; alter <= 9; alter++) {
        var gesehen = 0;
        for (var level = 1; level <= 16; level++) {
          for (var seed = 0; seed < 5; seed++) {
            final plan = LevelPlan.generate(level: level, seed: seed, alter: alter);
            if (plan.puzzleTypes.contains(MinigameType.lichterAus)) gesehen++;
          }
        }
        expect(gesehen, greaterThan(0), reason: 'Alter $alter');
      }
    });

    test('Startrang: 8 → R0, 9 → R1; für Jüngere gespeichert (R0), nicht genutzt', () {
      expect(startRang(MinigameType.lichterAus, 8), 0);
      expect(startRang(MinigameType.lichterAus, 9), 1);
      for (var alter = 4; alter <= 7; alter++) {
        expect(startRang(MinigameType.lichterAus, alter), 0);
        expect(lichterAusErlaubt(alter), isFalse);
        expect(minigamesFuerAlter(alter).length, alter >= 7 ? 14 : 13);
        expect(startRaenge(alter).length, 16, reason: 'Eintrag bleibt erhalten');
      }
      expect(minigamesFuerAlter(8).length, 15);
    });
  });

  group('Musik in Minigames (8.2)', () {
    late SilentAudio audio;
    setUp(() => Sfx.out = audio = SilentAudio());
    tearDown(() => Sfx.minigame(false));

    test('Minigame auf: Musik pausiert (kein Stopp); zu: dasselbe Stück läuft weiter', () {
      Sfx.music(Music.wiese);
      expect(audio.musikEreignisse, ['music:wiese']);
      Sfx.minigame(true);
      expect(audio.musikPausiert, isTrue);
      expect(audio.current, Music.wiese, reason: 'nicht beendet');
      expect(audio.musikEreignisse, ['music:wiese', 'pause']);
      Sfx.minigame(false);
      expect(audio.musikPausiert, isFalse);
      expect(audio.current, Music.wiese);
      expect(audio.musikEreignisse, ['music:wiese', 'pause', 'resume'],
          reason: 'kein zweites music:… = kein Neustart');
    });

    test('mehrfach auf/zu ist idempotent; jedes Minigame pausiert und setzt fort', () {
      Sfx.music(Music.unterwasser);
      Sfx.minigame(true);
      Sfx.minigame(true);
      Sfx.minigame(false);
      Sfx.minigame(false);
      Sfx.minigame(true);
      Sfx.minigame(false);
      expect(audio.musikEreignisse, [
        'music:unterwasser',
        'pause',
        'resume',
        'pause',
        'resume',
      ]);
    });

    test('Rampe: 300 ms linear', () {
      const aus = MusikRampe(von: 0.4, nach: 0);
      expect(aus.dauer, const Duration(milliseconds: 300));
      expect(aus.wert(Duration.zero), 0.4);
      expect(aus.wert(const Duration(milliseconds: 150)), closeTo(0.2, 1e-9));
      expect(aus.wert(const Duration(milliseconds: 300)), 0);
      expect(aus.wert(const Duration(seconds: 1)), 0);
      const ein = MusikRampe(von: 0, nach: 0.5);
      expect(ein.wert(const Duration(milliseconds: 150)), closeTo(0.25, 1e-9));
    });
  });
}
