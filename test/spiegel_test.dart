import 'dart:math';

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Spiegelbild, Logik (ux-spec 10.2, 10.5; MG2-0-15, MG2-2-01 bis -11).
///
/// Die Prüfungen am fertigen Rätsel rechnen die Regeln hier unabhängig vom
/// Code nach (eigene Zählung), damit ein Fehler in `spiegelAufgabeProbleme`
/// nicht beide Seiten gleich verfälscht.

SpiegelAufgabe _auf(List<String> reihen, {int farben = 1}) {
  const m = {
    '.': SpiegelFeld.leer,
    '*': SpiegelFeld.stern,
    'm': SpiegelFeld.mond,
  };
  return SpiegelAufgabe(
    spalten: reihen.first.length,
    reihen: reihen.length,
    farben: farben,
    vorlage: [
      for (final r in reihen)
        for (final ch in r.split('')) m[ch]!,
    ],
  );
}

String _bild(List<SpiegelFeld> f, int spalten) {
  final b = StringBuffer();
  for (var i = 0; i < f.length; i++) {
    if (i > 0 && i % spalten == 0) b.write('\n');
    b.write(switch (f[i]) {
      SpiegelFeld.leer => '.',
      SpiegelFeld.stern => '*',
      SpiegelFeld.mond => 'm',
    });
  }
  return b.toString();
}

/// Löst den Teich mit der kleinsten Zahl an Tipps (Stern 1, Mond 2).
void _loese(SpiegelPuzzle p) {
  final soll = p.aufgabe.loesung;
  for (var i = 0; i < soll.length; i++) {
    for (var k = 0; k < spiegelFeldTipps(soll[i]); k++) {
      p.tippe(i);
    }
  }
}

void main() {
  group('Rang-Tabelle (ux-spec 10.5)', () {
    test('Raster, Felder an und Farben je Rang', () {
      const erwartet = [
        (3, 3, 2, 1),
        (3, 3, 3, 1),
        (4, 3, 4, 1),
        (4, 4, 5, 1),
        (4, 4, 5, 2),
        (5, 4, 6, 2),
        (5, 4, 8, 2),
      ];
      expect(spiegelRaenge.length, 7);
      for (var r = 0; r < 7; r++) {
        final c = spiegelRaenge[r];
        expect(
          (c.spalten, c.reihen, c.felderAn, c.farben),
          erwartet[r],
          reason: 'R$r',
        );
        final a = spiegelAufgabe(r, Random(r));
        expect((a.spalten, a.reihen, a.felderAn, a.farben), erwartet[r]);
      }
    });

    test(
      'größtes Raster 5 × 4 (D28 Nachtrag 4), nie ein Raster ohne Platz',
      () {
        for (final c in spiegelRaenge) {
          expect(c.spalten, lessThanOrEqualTo(5));
          expect(c.reihen, lessThanOrEqualTo(4));
          expect(c.felderAn, lessThan(c.spalten * c.reihen));
        }
      },
    );

    test(
      'Startrang je Alter 4–9 = R0–R5 (MG2-0-04), Rätsel hat dessen Raster',
      () {
        const raster = {
          4: (3, 3),
          5: (3, 3),
          6: (4, 3),
          7: (4, 4),
          8: (4, 4),
          9: (5, 4),
        };
        for (var alter = 4; alter <= 9; alter++) {
          final r = startRang(MinigameType.spiegel, alter);
          expect(r, alter - 4, reason: 'Alter $alter');
          final p = createPuzzle(MinigameType.spiegel, r, Random(alter));
          expect(p, isA<SpiegelPuzzle>());
          final a = (p as SpiegelPuzzle).aufgabe;
          expect((a.spalten, a.reihen), raster[alter], reason: 'Alter $alter');
        }
      },
    );

    test('Rang außerhalb 0–6 wird begrenzt', () {
      expect(SpiegelPuzzle.generate(-3, Random(1)).rang, 0);
      expect(SpiegelPuzzle.generate(99, Random(1)).rang, 6);
    });

    test('Zähler: spiegelFeldTipps und Zyklus', () {
      expect(SpiegelFeld.values.map(spiegelFeldTipps), [0, 1, 2]);
      expect(spiegelNaechstesFeld(SpiegelFeld.leer, 1), SpiegelFeld.stern);
      expect(spiegelNaechstesFeld(SpiegelFeld.stern, 1), SpiegelFeld.leer);
      expect(spiegelNaechstesFeld(SpiegelFeld.stern, 2), SpiegelFeld.mond);
      expect(spiegelNaechstesFeld(SpiegelFeld.mond, 2), SpiegelFeld.leer);
    });
  });

  group('Spiegelbild (Reihe r → Reihe R−1−r)', () {
    test('Reihen kehren sich um, Spalten bleiben', () {
      final a = _auf(['*..', '.m.', '..*'], farben: 2);
      expect(_bild(a.loesung, 3), '..*\n.m.\n*..');
      final b = _auf(['*.', 'm.', '..', '.*'], farben: 2);
      expect(_bild(b.loesung, 2), '.*\n..\nm.\n*.');
    });

    test('zweimal spiegeln = zurück; Lösung ist immer genau eine (Zustände '
        'durchgezählt: 3 × 3, 4 × 3)', () {
      for (final (s, r) in const [(3, 3), (4, 3)]) {
        final n = s * r;
        var gleich = 0;
        for (var mask = 0; mask < (1 << n); mask++) {
          final x = [
            for (var i = 0; i < n; i++)
              (mask >> i) & 1 == 1 ? SpiegelFeld.stern : SpiegelFeld.leer,
          ];
          final y = spiegelBild(x, s, r);
          expect(spiegelBild(y, s, r), x);
          if (_bild(y, s) == _bild(x, s)) gleich++;
        }
        // spiegelgleiche Vorlagen: mittlere Reihe frei, äußere Reihen gleich.
        expect(
          gleich,
          (1 << (s * (r ~/ 2))) * (1 << (r.isOdd ? s : 0)),
          reason: '$s × $r',
        );
      }
    });
  });

  group('Regeln (10.2 „Lösbarkeit und Eindeutigkeit“), MG2-0-15, MG2-2-09', () {
    // Eigene Zählung, unabhängig vom Code unter Test.
    List<String> pruefe(SpiegelAufgabe a, int rang) {
      final p = <String>[];
      final v = _bild(a.vorlage, a.spalten).split('\n');
      final spiegel = v.reversed.toList();
      var anders = 0;
      for (var r = 0; r < v.length; r++) {
        for (var c = 0; c < a.spalten; c++) {
          if (v[r][c] != spiegel[r][c]) anders++;
        }
      }
      if (anders == 0) p.add('Regel 1');
      if (rang >= 2 && anders < 2) p.add('Regel 2 ($anders)');
      if (v.where((z) => z.split('').every((ch) => ch == '.')).length > 1) {
        p.add('Regel 3');
      }
      if (rang >= 4) {
        final s = v.join().split('').where((ch) => ch == '*').length;
        final m = v.join().split('').where((ch) => ch == 'm').length;
        if (s < 2 || m < 2) p.add('Regel 4 (Stern $s, Mond $m)');
      }
      return p;
    }

    for (var rang = 0; rang < 7; rang++) {
      test('R$rang: 1000 Aufgaben, alle regelgerecht, Raster und Felderzahl '
          'stimmen', () {
        final cfg = spiegelRaenge[rang];
        final st = SpiegelStatistik();
        for (var seed = 0; seed < 1000; seed++) {
          final p = createPuzzle(
            MinigameType.spiegel,
            rang,
            Random(seed),
          ) as SpiegelPuzzle;
          final a = p.aufgabe;
          expect(pruefe(a, rang), isEmpty, reason: 'R$rang seed $seed\n$a');
          expect(spiegelAufgabeProbleme(a, rang), isEmpty);
          expect(a.felderAn, cfg.felderAn);
          if (cfg.farben == 1) {
            expect(a.anzahl(SpiegelFeld.mond), 0, reason: 'kein Mond vor R4');
          }
          spiegelAufgabe(rang, Random(seed), statistik: st);
        }
        expect(st.aufgaben, 1000);
        expect(st.meisteVersuche, lessThan(spiegelMaxVersuche));
      });
    }

    test('Regel 1: nie spiegelgleich (R0 bis R6, 1000 Seeds je Rang)', () {
      for (var rang = 0; rang < 7; rang++) {
        for (var seed = 0; seed < 1000; seed++) {
          final a = spiegelAufgabe(rang, Random(seed));
          expect(a.spiegelgleich, isFalse, reason: 'R$rang seed $seed');
          expect(
            _bild(a.loesung, a.spalten),
            isNot(_bild(a.vorlage, a.spalten)),
          );
        }
      }
    });

    test('Regel 2: ab R2 mindestens 2 Felder anders als beim Abschreiben', () {
      for (var rang = 2; rang < 7; rang++) {
        for (var seed = 0; seed < 1000; seed++) {
          final a = spiegelAufgabe(rang, Random(seed));
          expect(
            a.abweichungenVomAbschreiben,
            greaterThanOrEqualTo(2),
            reason: 'R$rang seed $seed',
          );
          expect(a.abweichungenVomAbschreiben.isEven, isTrue);
        }
      }
    });

    test('Regel 3: höchstens eine ganz leere Reihe', () {
      for (var rang = 0; rang < 7; rang++) {
        for (var seed = 0; seed < 1000; seed++) {
          expect(
            spiegelAufgabe(rang, Random(seed)).leereReihen,
            lessThanOrEqualTo(1),
            reason: 'R$rang seed $seed',
          );
        }
      }
    });

    test('Regel 4: R4–R6 jede Farbe mindestens zweimal', () {
      for (var rang = 4; rang < 7; rang++) {
        for (var seed = 0; seed < 1000; seed++) {
          final a = spiegelAufgabe(rang, Random(seed));
          expect(
            a.anzahl(SpiegelFeld.stern),
            greaterThanOrEqualTo(2),
            reason: 'R$rang seed $seed',
          );
          expect(
            a.anzahl(SpiegelFeld.mond),
            greaterThanOrEqualTo(2),
            reason: 'R$rang seed $seed',
          );
        }
      }
    });

    test('Der Prüfer erkennt Verstöße (von Hand gebaute Aufgaben)', () {
      // Regel 1 und 2: spiegelgleich.
      var p = spiegelAufgabeProbleme(_auf(['*..', '...', '*..']), 1);
      expect(p.any((s) => s.contains('Regel 1')), isTrue);
      p = spiegelAufgabeProbleme(_auf(['*..', '.*.', '*..', '...']), 3);
      expect(p.any((s) => s.contains('Regel 1')), isFalse);
      // Regel 3: zwei leere Reihen.
      p = spiegelAufgabeProbleme(_auf(['**.', '...', '...']), 0);
      expect(p.any((s) => s.contains('Regel 3')), isTrue);
      // Regel 4: Mond nur einmal.
      p = spiegelAufgabeProbleme(
        _auf(['*..*', '.*m.', '*...', '....'], farben: 2),
        4,
      );
      expect(p.any((s) => s.contains('Regel 4')), isTrue);
      // Raster/Felderzahl falsch.
      p = spiegelAufgabeProbleme(_auf(['*..', '.*.', '..*']), 0);
      expect(p.any((s) => s.contains('Felder an')), isTrue);
      // Mond ohne zweite Farbe.
      p = spiegelAufgabeProbleme(_auf(['m..', '.*.', '...']), 0);
      expect(p.any((s) => s.contains('Mond-Feld')), isTrue);
    });

    test('Regeln aus: die Regel wird wirklich verletzt (Prüfstein für die '
        'Gegenversuche)', () {
      // Ohne Regel 1 und 3 kommen verbotene Vorlagen vor; mit Regeln nie.
      var verletzt1 = 0, verletzt3 = 0, verletzt4 = 0;
      const aus = SpiegelRegeln(
        nichtSpiegelgleich: false,
        ab2MindestensZweiAnders: false,
        hoechstensEineLeereReihe: false,
        farbenMindestensZweimal: false,
      );
      for (var seed = 0; seed < 1000; seed++) {
        if (spiegelAufgabe(0, Random(seed), regeln: aus).spiegelgleich) {
          verletzt1++;
        }
        if (spiegelAufgabe(0, Random(seed), regeln: aus).leereReihen > 1) {
          verletzt3++;
        }
        final a = spiegelAufgabe(4, Random(seed), regeln: aus);
        if (a.anzahl(SpiegelFeld.stern) < 2 || a.anzahl(SpiegelFeld.mond) < 2) {
          verletzt4++;
        }
      }
      expect(verletzt1, greaterThan(0));
      expect(verletzt3, greaterThan(0));
      expect(verletzt4, greaterThan(0));
    });
  });

  group('Lösbar, seed-fest', () {
    test('jedes Alter und jeder Rang: 200 Seeds, Lösen mit den Tipps der '
        'Lösung gelingt', () {
      for (var alter = 4; alter <= 9; alter++) {
        final r0 = startRang(MinigameType.spiegel, alter);
        for (var rang = 0; rang < rangAnzahl; rang++) {
          for (var seed = 0; seed < 200; seed++) {
            final p = createPuzzle(
              MinigameType.spiegel,
              rang,
              Random(alter * 1000 + seed),
            );
            expect(p.type, MinigameType.spiegel);
            expect(p.solved, isFalse, reason: 'Teich beginnt leer');
            _loese(p as SpiegelPuzzle);
            expect(
              p.solved,
              isTrue,
              reason: 'Alter $alter (R$r0) Rang $rang seed $seed',
            );
            expect(p.tipps, p.mindestTipps);
            expect(p.mistakes, 0);
            expect(p.failed, isFalse);
          }
        }
      }
    });

    test('gleicher Zufallsstart → gleiche Aufgabe; andere Seeds → '
        'verschiedene', () {
      for (var rang = 0; rang < 7; rang++) {
        final a = spiegelAufgabe(rang, Random(42));
        final b = spiegelAufgabe(rang, Random(42));
        expect(a.toString(), b.toString());
        final alle = {
          for (var s = 0; s < 100; s++)
            spiegelAufgabe(rang, Random(s)).toString(),
        };
        expect(alle.length, greaterThan(5), reason: 'R$rang');
      }
    });
  });

  group('Spielzustand', () {
    test('MG2-2-01: R0 = 3 × 3, 2 Stern-Felder, Teich leer', () {
      final p = SpiegelPuzzle.generate(0, Random(3));
      expect((p.aufgabe.spalten, p.aufgabe.reihen), (3, 3));
      expect(p.aufgabe.anzahl(SpiegelFeld.stern), 2);
      expect(p.aufgabe.anzahl(SpiegelFeld.mond), 0);
      expect(p.teich, everyElement(SpiegelFeld.leer));
      expect(p.teich.length, 9);
      expect(p.solved, isFalse);
      expect(p.tipps, 0);
      expect(p.type, MinigameType.spiegel);
      expect(p.rang, 0);
    });

    test('MG2-2-02: R0–R3 leer → Stern → leer', () {
      for (final rang in [0, 1, 2, 3]) {
        final p = SpiegelPuzzle.generate(rang, Random(rang));
        // Ein Feld, das nicht zur Lösung gehört, damit es nicht löst.
        final i = p.aufgabe.loesung.indexOf(SpiegelFeld.leer);
        expect(p.tippe(i), SpiegelTipp.geaendert);
        expect(p.feld(i), SpiegelFeld.stern);
        expect(p.tippe(i), SpiegelTipp.geaendert);
        expect(p.feld(i), SpiegelFeld.leer);
        expect(p.tippe(i), SpiegelTipp.geaendert);
        expect(p.feld(i), SpiegelFeld.stern);
        expect(p.tipps, 3);
      }
    });

    test('MG2-2-03: R4–R6 leer → Stern → Mond → leer', () {
      for (final rang in [4, 5, 6]) {
        final p = SpiegelPuzzle.generate(rang, Random(rang));
        final i = p.aufgabe.loesung.indexOf(SpiegelFeld.leer);
        final seq = <SpiegelFeld>[];
        for (var k = 0; k < 6; k++) {
          p.tippe(i);
          seq.add(p.feld(i));
        }
        expect(seq, [
          SpiegelFeld.stern,
          SpiegelFeld.mond,
          SpiegelFeld.leer,
          SpiegelFeld.stern,
          SpiegelFeld.mond,
          SpiegelFeld.leer,
        ], reason: 'R$rang');
      }
    });

    test('MG2-2-04: genau das Spiegelbild löst, Abschreiben nicht', () {
      final a = _auf(['*..', '.*.', '...']);
      // Spiegelbild: Teich-Reihe 0 = Vorlage-Reihe 2, usw.
      expect(_bild(a.loesung, 3), '...\n.*.\n*..');
      final abschreiben = SpiegelPuzzle.ausAufgabe(0, a);
      expect(abschreiben.tippe(0), SpiegelTipp.geaendert);
      expect(abschreiben.tippe(4), SpiegelTipp.geaendert);
      expect(abschreiben.solved, isFalse, reason: 'Abschreiben ≠ Spiegeln');
      final p = SpiegelPuzzle.ausAufgabe(0, a);
      expect(p.tippe(4), SpiegelTipp.geaendert);
      expect(p.solved, isFalse);
      expect(p.tippe(6), SpiegelTipp.geloest);
      expect(p.solved, isTrue);
      expect(p.mistakes, 0);
    });

    test(
      'MG2-2-04: nach dem Lösen tut kein Tipp mehr etwas (gelöst zählt)',
      () {
        final p = SpiegelPuzzle.generate(2, Random(5));
        _loese(p);
        expect(p.solved, isTrue);
        final vorher = p.teich;
        final t = p.tipps;
        for (var i = 0; i < p.teich.length; i++) {
          expect(p.kannTippen(i), isFalse);
          expect(p.tippe(i), SpiegelTipp.nichts);
        }
        expect(p.teich, vorher);
        expect(p.tipps, t);
        expect(p.solved, isTrue);
        expect(p.mistakes, 0);
      },
    );

    test('Tipp außerhalb des Teichs (Vorlage gehört nicht dazu, MG2-2-06): '
        'nichts, Vorlage bleibt', () {
      final p = SpiegelPuzzle.generate(1, Random(9));
      final v = p.aufgabe.vorlage.toList();
      expect(p.tippe(-1), SpiegelTipp.nichts);
      expect(p.tippe(p.teich.length), SpiegelTipp.nichts);
      expect(p.tipps, 0);
      expect(p.teich, everyElement(SpiegelFeld.leer));
      for (var i = 0; i < 9; i++) {
        p.tippe(i);
      }
      expect(p.aufgabe.vorlage, v);
      expect(
        () => p.aufgabe.vorlage[0] = SpiegelFeld.mond,
        throwsUnsupportedError,
      );
    });

    test('MG2-2-05: voll, aber falsch → die falschen Felder wackeln; erst '
        'nach dem nächsten Tipp wieder', () {
      // R0: Stern oben links und Mitte; Lösung: Stern Mitte und unten links.
      final a = _auf(['*..', '.*.', '...']);
      final p = SpiegelPuzzle.ausAufgabe(0, a);
      expect(p.tippe(0), SpiegelTipp.geaendert);
      expect(
        p.wackelFelder,
        isEmpty,
        reason: '1 von 2 Feldern: noch nicht voll',
      );
      expect(p.tippe(4), SpiegelTipp.geaendert);
      // 2 Felder an wie in der Vorlage, Bild stimmt nicht: Feld 0 ist zu
      // viel, Feld 6 fehlt.
      expect(p.wackelFelder, [0, 6]);
      expect(p.solved, isFalse);
      // Nächster Tipp: Feld 0 aus → nicht mehr voll → kein Wackeln.
      p.tippe(0);
      expect(p.wackelFelder, isEmpty);
      // Wieder voll, aber falsch (Feld 1 statt 6): wackelt erneut.
      p.tippe(1);
      expect(p.wackelFelder, [1, 6]);
      // Richtig gelöst: nichts wackelt.
      p.tippe(1);
      expect(p.wackelFelder, isEmpty);
      expect(p.tippe(6), SpiegelTipp.geloest);
      expect(p.wackelFelder, isEmpty);
    });

    test('MG2-2-05: auch eine falsche Farbe wackelt (zwei Farben)', () {
      final a = _auf(['m.', '..', '.*', '..'], farben: 2);
      // Lösung: Reihe 0 '..', 1 '.*', 2 '..', 3 'm.'
      final p = SpiegelPuzzle.ausAufgabe(4, a);
      p.tippe(6); // Stern unten links, soll Mond sein
      p.tippe(3); // richtig: Stern
      expect(p.felderAnImTeich, 2);
      expect(p.wackelFelder, [6]);
      p.tippe(6); // jetzt Mond
      expect(p.solved, isTrue);
    });

    test('Fehler für den Rang (10.5): T ≤ M+2 → 0, ≤ 2M+2 → 1, ≤ 3M+2 → 2, '
        'sonst 3 (Grenzen, ein Stern-Rätsel mit M = 2)', () {
      final a = _auf(['*..', '.*.', '...']); // M = 2
      expect(a.mindestTipps, 2);
      SpiegelPuzzle mitTipps(int t) {
        final p = SpiegelPuzzle.ausAufgabe(0, a);
        // Überzählige Tipps in Paaren auf Feld 2 (an, aus), dann die Lösung.
        for (var rest = t - 2; rest >= 2; rest -= 2) {
          p.tippe(2);
          p.tippe(2);
        }
        _loese(p);
        expect(p.solved, isTrue);
        expect(p.tipps, t);
        return p;
      }

      // T: 2, 4 → 0 (≤ 4); 6 → 1 (≤ 6); 8 → 2 (≤ 8); 10, 20 → 3.
      expect([2, 4, 6, 8, 10, 20].map((t) => mitTipps(t).mistakes), [
        0,
        0,
        1,
        2,
        3,
        3,
      ]);
    });

    test('Fehler für den Rang: ungerade Tipp-Zahlen (Mond-Feld, M = 3, drei '
        'Tipps auf ein leeres Feld führen zurück auf leer)', () {
      final a = _auf(['m.', '..', '.*', '..'], farben: 2);
      expect(a.mindestTipps, 3);
      SpiegelPuzzle mitTipps(int k) {
        final p = SpiegelPuzzle.ausAufgabe(4, a);
        for (var i = 0; i < k; i++) {
          p.tippe(0); // Feld 0 ist im Teich leer-Soll: 3 Tipps = wieder leer
          p.tippe(0);
          p.tippe(0);
        }
        _loese(p);
        return p;
      }

      // T = 3 + 3k: 3 → 0 (≤ 5), 6 → 1 (≤ 8), 9 → 2 (≤ 11), 12 → 3.
      expect([0, 1, 2, 3].map((k) => mitTipps(k).mistakes), [0, 1, 2, 3]);
      expect([0, 1, 2, 3].map((k) => mitTipps(k).tipps), [3, 6, 9, 12]);
    });

    test('Fehler für den Rang: Mond zählt als zwei Tipps (M)', () {
      final a = _auf(['m.', '..', '.*', '..'], farben: 2); // M = 2 + 1
      expect(a.mindestTipps, 3);
      final p = SpiegelPuzzle.ausAufgabe(4, a);
      _loese(p);
      expect(p.tipps, 3);
      expect(p.mistakes, 0);
    });

    test('MG2-2-11: nie ein Fehler-Zustand, egal wie oft getippt wird', () {
      // Es gibt weder ein „falsch“ im Ergebnis noch ein Scheitern.
      expect(SpiegelTipp.values.map((e) => e.name), [
        'geaendert',
        'geloest',
        'nichts',
      ]);
      for (var rang = 0; rang < 7; rang++) {
        final rng = Random(rang);
        final p = SpiegelPuzzle.generate(rang, rng);
        for (var k = 0; k < 3000 && !p.solved; k++) {
          final i = rng.nextInt(p.teich.length);
          final t = p.tippe(i);
          expect(t, isNot(SpiegelTipp.nichts));
          expect(p.failed, isFalse);
        }
        // Ausprobieren führt irgendwann ans Ziel oder bleibt spielbar.
        expect(p.failed, isFalse);
        if (!p.solved) {
          expect(p.canHint, isTrue);
          _hilfeLoest(p);
        }
        expect(p.solved, isTrue, reason: 'R$rang');
      }
    });
  });

  group('Hilfe löst das ganze Rätsel (10.2 „Hilfe“, D15, MG2-2-07)', () {
    test('leerer Teich: nichts auszuschalten, die Felder gehen von der '
        'Wasserkante weg an', () {
      final a = _auf(['*..', '.*.', '..*']); // Lösung: Felder 2, 4, 6
      final p = SpiegelPuzzle.ausAufgabe(0, a);
      final plan = p.hilfePlan();
      expect(plan.ausschalten, isEmpty);
      expect(plan.anschalten, [2, 4, 6]);
      expect(plan.anschalten, orderedEquals([...plan.anschalten]..sort()));
      expect(p.canHint, isTrue);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(p.teich, a.loesung);
      expect(p.canHint, isFalse);
      expect(p.fehlerFuerRang, p.mistakes + 1);
    });

    test('falsche Felder gehen erst aus, fehlende dann an (R4: auch eine '
        'falsche Farbe)', () {
      final a = _auf(['m...', '.*..', '....', '...*'], farben: 2);
      // Lösung: '*...' / '....' / '.*..' / '...m'
      expect(_bild(a.loesung, 4), '...*\n....\n.*..\nm...');
      final p = SpiegelPuzzle.ausAufgabe(4, a);
      p.tippe(0); // falsch: Stern oben links
      p.tippe(3); // richtig: Stern oben rechts
      p.tippe(15);
      p.tippe(15); // Mond, falsch (Soll leer)
      final plan = p.hilfePlan();
      expect(plan.ausschalten, [0, 15]);
      expect(plan.anschalten, [9, 12]);
      expect(p.stelleLoesungHer(), isTrue);
      expect(p.solved, isTrue);
      expect(p.teich, a.loesung);
    });

    test('Hilfe zählt keine Tipps dazu und gilt als 1 Fehler für den Rang', () {
      final p = SpiegelPuzzle.generate(3, Random(8));
      final t = p.tipps;
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.tipps, t);
      expect(p.mistakes, 0);
      expect(p.fehlerFuerRang, 1);
    });

    test('alle Ränge, 200 Seeds: Hilfe aus jedem Zwischenstand löst', () {
      for (var rang = 0; rang < 7; rang++) {
        for (var seed = 0; seed < 200; seed++) {
          final rng = Random(seed);
          final p = SpiegelPuzzle.generate(rang, rng);
          final n = rng.nextInt(12);
          for (var k = 0; k < n && !p.solved; k++) {
            p.tippe(rng.nextInt(p.teich.length));
          }
          if (p.solved) continue;
          _hilfeLoest(p);
          expect(p.solved, isTrue, reason: 'R$rang seed $seed');
          expect(p.teichStimmt, isTrue);
          expect(p.falscheFelder, isEmpty);
          expect(p.wackelFelder, isEmpty);
        }
      }
    });

    test('Hilfe bei gelöstem Rätsel: nichts zu tun', () {
      final p = SpiegelPuzzle.generate(0, Random(1));
      _loese(p);
      expect(p.canHint, isFalse);
      expect(p.loeseMitHilfe(), isFalse);
      expect(p.stelleLoesungHer(), isFalse);
      expect(p.mitHilfe, isFalse);
    });
  });
}

void _hilfeLoest(SpiegelPuzzle p) {
  final plan = p.hilfePlan();
  for (final i in plan.ausschalten) {
    expect(p.feld(i), isNot(SpiegelFeld.leer));
  }
  expect(p.loeseMitHilfe(), isTrue);
}
