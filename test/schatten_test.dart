import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:flutter_test/flutter_test.dart';

/// Schattenbilder, Logik (ux-spec 10.1, MG2-0-15, MG2-1-xx).
void main() {
  group('Umriss-Maske', () {
    test('wird zugeschnitten, „.“ ist leer, alles andere gefüllt', () {
      final m = SchattenMaske.ausReihen(['.....', '..ab.', '..c..', '.....']);
      expect(m.breite, 2);
      expect(m.hoehe, 2);
      expect(m.pixel, 3);
      expect(m.toString(), '##\n#.');
    });

    test('kurze Reihen gelten rechts als leer; leere Maske = 0 × 0', () {
      final m = SchattenMaske.ausReihen(['#', '###']);
      expect((m.breite, m.hoehe, m.pixel), (3, 2, 4));
      final leer = SchattenMaske.ausReihen(['...', '...']);
      expect((leer.breite, leer.hoehe, leer.pixel), (0, 0, 0));
    });

    // Asymmetrisch: oben links ein Pfeil.
    final f = SchattenMaske.ausReihen(['##.', '#..', '#..', '...']);
    test('spiegeln: links ↔ rechts', () {
      expect(f.spiegeln().toString(), '##\n.#\n.#');
    });
    test('drehen 90° (rechts herum), 180°, 270°', () {
      expect(f.drehen90().toString(), '###\n..#');
      expect(f.drehen180().toString(), '.#\n.#\n##');
      expect(f.drehen270().toString(), '#..\n###');
    });
    test('vier Mal 90° = zurück; zwei Mal spiegeln = zurück', () {
      var m = f;
      for (var i = 0; i < 4; i++) {
        m = m.drehen90();
      }
      expect(m.gleich(f), isTrue);
      expect(f.spiegeln().spiegeln().gleich(f), isTrue);
      expect(f.drehen90().drehen90().gleich(f.drehen180()), isTrue);
      expect(f.drehen90().drehen180().gleich(f.drehen270()), isTrue);
    });
    test('acht Lagen eines unsymmetrischen Umrisses sind verschieden', () {
      final l = f.alleLagen;
      expect(l.length, 8);
      for (var i = 0; i < 8; i++) {
        for (var j = i + 1; j < 8; j++) {
          expect(l[i].gleich(l[j]), isFalse, reason: '$i/$j');
        }
      }
      expect(f.gleichInIrgendeinerLage(f.drehen270().spiegeln()), isTrue);
    });
  });

  group('Abstand (20-%-Regel, beste Ausrichtung)', () {
    final a = SchattenMaske.ausReihen(['####', '####']);
    test('deckungsgleich = 0, auch wenn verschoben angegeben', () {
      expect(schattenAbstand(a, a), 0);
      expect(
        schattenAbstand(a, SchattenMaske.ausReihen(['..####', '..####'])),
        0,
      );
    });
    test('ein Pixel weniger von 8: 1/8 = 12,5 %', () {
      final b = SchattenMaske.ausReihen(['####', '###.']);
      expect(schattenAbstand(a, b), closeTo(1 / 8, 1e-12));
    });
    test('nichts gemeinsam in der Form: Abstand groß', () {
      final dot = SchattenMaske.ausReihen(['#']);
      // beste Ausrichtung: 1 gemeinsames Pixel von 8 → 1 − 1/8
      expect(schattenAbstand(a, dot), closeTo(7 / 8, 1e-12));
    });
    test('leere Maske: Abstand 1', () {
      expect(schattenAbstand(a, SchattenMaske.ausReihen(['..'])), 1);
    });
  });

  group('Zwei Umrisse übereinander (R6)', () {
    test('unten bündig, Versatz der linken Kante', () {
      final a = SchattenMaske.ausReihen(['##', '##']);
      final b = SchattenMaske.ausReihen(['#']);
      expect(SchattenMaske.uebereinander(a, b, 1).toString(), '##\n##');
      expect(SchattenMaske.uebereinander(a, b, 3).toString(), '##..\n##.#');
      expect(SchattenMaske.uebereinander(b, a, -2).toString(), '##.\n###');
    });
  });

  group('Motive und Gruppen (ux-spec 10.1)', () {
    test('19 Bilder in 5 Gruppen: 3 / 5 / 4 / 3 / 4', () {
      expect(SchattenMotiv.values.length, 19);
      expect(SchattenGruppe.values.length, 5);
      expect(
        [
          for (final g in SchattenGruppe.values)
            SchattenMotiv.derGruppe(g).length,
        ],
        [3, 5, 4, 3, 4],
      );
    });

    test('Gruppen wie in der Spec', () {
      List<String> namen(SchattenGruppe g) => [
        for (final m in SchattenMotiv.derGruppe(g)) m.label,
      ];
      expect(namen(SchattenGruppe.figur), ['Teddy', 'Hund', 'Roboter']);
      expect(namen(SchattenGruppe.breit), [
        'Schaf', 'Igel', 'Schnecke', 'Maus', 'Zug', //
      ]);
      expect(namen(SchattenGruppe.rund), ['Ball', 'Wolke', 'Herz', 'Mond']);
      expect(namen(SchattenGruppe.hoch), ['Kerze', 'Hase', 'Eule']);
      expect(namen(SchattenGruppe.kleinZackig), [
        'Stern-Kumpel', 'Kreisel', 'Ente', 'Pilz', //
      ]);
    });

    test(
      'Nachbargruppen: Figur↔hoch, breit↔klein-zackig, rund↔klein-zackig',
      () {
        expect(SchattenGruppe.figur.nachbarn, [SchattenGruppe.hoch]);
        expect(SchattenGruppe.hoch.nachbarn, [SchattenGruppe.figur]);
        expect(SchattenGruppe.breit.nachbarn, [SchattenGruppe.kleinZackig]);
        expect(SchattenGruppe.rund.nachbarn, [SchattenGruppe.kleinZackig]);
        expect(SchattenGruppe.kleinZackig.nachbarn, [
          SchattenGruppe.breit,
          SchattenGruppe.rund,
        ]);
      },
    );

    test(
      'Maske = gezeichnete Pixel: jedes Zeichen außer „.“ steht in der Palette',
      () {
        for (final m in SchattenMotiv.values) {
          final s = m.sprite;
          var gezeichnet = 0;
          for (final r in s.rows) {
            for (var c = 0; c < r.length; c++) {
              if (r[c] == '.') continue;
              expect(
                s.pal.containsKey(r[c]),
                isTrue,
                reason: '${m.name} „${r[c]}“',
              );
              gezeichnet++;
            }
          }
          expect(m.maske.pixel, gezeichnet, reason: m.name);
          expect(m.maske.pixel, greaterThan(30), reason: m.name);
        }
      },
    );

    test(
      'Masken: größtes Bild 16 × 16, ungedreht höchstens 18 hoch (Kerze)',
      () {
        for (final m in SchattenMotiv.values) {
          expect(m.maske.breite, lessThanOrEqualTo(16), reason: m.name);
          expect(m.maske.hoehe, lessThanOrEqualTo(18), reason: m.name);
        }
        expect(SchattenMotiv.kerze.maske.hoehe, 18);
      },
    );

    test(
      'keine zwei Bilder haben denselben Umriss (auch gedreht/gespiegelt)',
      () {
        final alle = SchattenMotiv.values;
        for (var i = 0; i < alle.length; i++) {
          for (var j = i + 1; j < alle.length; j++) {
            expect(
              alle[i].maske.gleichInIrgendeinerLage(alle[j].maske),
              isFalse,
              reason: '${alle[i].name}/${alle[j].name}',
            );
          }
        }
      },
    );
  });

  group('Generator je Rang (Tabelle ux-spec 10.5)', () {
    // R0 … R6 haben 3, 4, 4, 5, 5, 5, 5 Karten.
    const kartenJeRang = [3, 4, 4, 5, 5, 5, 5];

    test(
      'R0–R6: Kartenzahl, ein Ziel (R6: in 1 von 3 zwei), Ziele verschieden',
      () {
        for (var r = 0; r < 7; r++) {
          for (final p in _raetsel(r)) {
            expect(p.aufgaben.length, 3);
            final ziele = [for (final a in p.aufgaben) ...a.ziele];
            expect(
              ziele.toSet().length,
              ziele.length,
              reason: 'R$r Ziele verschieden',
            );
            final doppelt = p.aufgaben.where((a) => a.doppel).length;
            expect(doppelt, r == 6 ? 1 : 0, reason: 'R$r doppelte Aufgaben');
            for (final a in p.aufgaben) {
              expect(a.karten.length, kartenJeRang[r], reason: 'R$r');
              expect(
                a.karten.toSet().length,
                a.karten.length,
                reason: 'R$r Karten verschieden',
              );
              expect(a.richtigeKarten.length, a.doppel ? 2 : 1);
              expect(a.ablenker.length, a.karten.length - a.ziele.length);
            }
          }
        }
      },
    );

    test('MG2-1-02 R0: drei Karten aus drei verschiedenen Gruppen', () {
      for (final p in _raetsel(0)) {
        for (final a in p.aufgaben) {
          expect(a.karten.map((k) => k.gruppe).toSet().length, 3);
        }
      }
    });

    test('R1: vier Karten aus vier verschiedenen Gruppen', () {
      for (final p in _raetsel(1)) {
        for (final a in p.aufgaben) {
          expect(a.karten.map((k) => k.gruppe).toSet().length, 4);
        }
      }
    });

    test(
      'R2: 1 Ablenker aus der Gruppe des Ziels, 2 aus zwei anderen Gruppen',
      () {
        for (final p in _raetsel(2)) {
          for (final a in p.aufgaben) {
            final g = a.ziele[0].gruppe;
            expect(a.ablenker.where((k) => k.gruppe == g).length, 1);
            final andere = a.ablenker.where((k) => k.gruppe != g);
            expect(andere.map((k) => k.gruppe).toSet().length, 2);
            expect(a.aufgefuellt, isFalse);
          }
        }
      },
    );

    test('R3: 2 Ablenker aus der Gruppe des Ziels, 2 aus zwei anderen', () {
      for (final p in _raetsel(3)) {
        for (final a in p.aufgaben) {
          final g = a.ziele[0].gruppe;
          expect(a.ablenker.where((k) => k.gruppe == g).length, 2);
          final andere = a.ablenker.where((k) => k.gruppe != g);
          expect(andere.map((k) => k.gruppe).toSet().length, 2);
        }
      }
    });

    test('R4: 3 ähnliche (Nachbargruppe nur zum Auffüllen) und 1 andere', () {
      for (final p in _raetsel(4)) {
        for (final a in p.aufgaben) {
          final g = a.ziele[0].gruppe;
          final eigene = SchattenMotiv.derGruppe(g).length - 1;
          final inGruppe = a.ablenker.where((k) => k.gruppe == g).length;
          // Eigene Gruppe zuerst; fehlt dort etwas (nur 3 Bilder oder die
          // 20-%-Regel schließt eines aus), kommt es aus der Nachbargruppe.
          expect(inGruppe, lessThanOrEqualTo(min(3, eigene)));
          expect(a.aufgefuellt, inGruppe < 3, reason: 'Auffüllen ${g.label}');
          expect(a.ablenker.length - inGruppe, 4 - inGruppe);
          final nachbarn = a.ablenker.where(
            (k) => k.gruppe != g && g.nachbarn.contains(k.gruppe),
          );
          expect(nachbarn.length, greaterThanOrEqualTo(3 - inGruppe));
        }
      }
    });

    test('R5 und R6: alle Ablenker aus den Gruppen der Ziele oder deren Nachbarn', () {
      for (final r in [5, 6]) {
        for (final p in _raetsel(r)) {
          for (final a in p.aufgaben) {
            final erlaubt = {
              for (final z in a.ziele) ...[z.gruppe, ...z.gruppe.nachbarn],
            };
            for (final d in a.ablenker) {
              expect(erlaubt, contains(d.gruppe), reason: 'R$r ${d.name}');
            }
            // Die eigene Gruppe geht vor: Nachbarn nur, wenn sie nicht reicht.
            final eigene = {for (final z in a.ziele) z.gruppe};
            final ausNachbar = a.ablenker.where(
              (d) => !eigene.contains(d.gruppe),
            );
            if (!a.doppel) {
              expect(ausNachbar.isEmpty, !a.aufgefuellt, reason: 'R$r');
            } else if (ausNachbar.isNotEmpty) {
              expect(a.aufgefuellt, isTrue);
            }
          }
        }
      }
    });

    test('MG2-1-06 Lage: R0–R3 gerade; R4 jede zweite gespiegelt', () {
      for (var r = 0; r < 4; r++) {
        for (final p in _raetsel(r)) {
          for (final a in p.aufgaben) {
            expect(a.lage, SchattenLage.gerade);
          }
        }
      }
      for (final p in _raetsel(4)) {
        expect(p.aufgaben.map((a) => a.lage).toList(), [
          SchattenLage.gerade,
          SchattenLage.gespiegelt,
          SchattenLage.gerade,
        ]);
      }
    });

    test('MG2-1-06 R5 und R6: gerade, gespiegelt und gedreht kommen vor', () {
      for (final r in [5, 6]) {
        final lagen = {
          for (final p in _raetsel(r))
            for (final a in p.aufgaben) a.lage,
        };
        expect(lagen, SchattenLage.values.toSet(), reason: 'R$r');
      }
    });

    test(
      'Schatten = Ziel in dieser Lage; die Karten zeigen die Dinge ungedreht',
      () {
        for (var r = 0; r < 7; r++) {
          for (final p in _raetsel(r).take(200)) {
            for (final a in p.aufgaben) {
              final z = a.ziele[0].maske;
              final teil = switch (a.lage) {
                SchattenLage.gerade => z,
                SchattenLage.gespiegelt => z.spiegeln(),
                SchattenLage.gedreht => z.drehen90(),
              };
              if (!a.doppel) {
                expect(a.schatten.gleich(teil), isTrue);
              }
              // Die Karte der Ziele hat genau die ungedrehte Maske des Bildes.
              for (final i in a.richtigeKarten) {
                expect(a.karten[i].maske.gleich(a.karten[i].maske), isTrue);
                expect(
                  SchattenMaske.ausReihen(a.karten[i].sprite.rows)
                      .gleich(a.karten[i].maske),
                  isTrue,
                );
              }
            }
          }
        }
      },
    );

    test('MG2-1-07 R6: zwei Dinge in 1 von 3 Aufgaben, 5 Karten, Versatz 10 bis 16 px', () {
      for (final p in _raetsel(6)) {
        final d = p.aufgaben.singleWhere((a) => a.doppel);
        expect(d.ziele.length, 2);
        expect(d.karten.length, 5);
        expect(d.richtigeKarten.length, 2);
        expect(d.ablenker.length, 3);
        final px = d.versatz.abs() * 3; // Schatten ist 3 × 3
        expect(px, inInclusiveRange(10, 16));
        final teile = [
          for (final z in d.ziele)
            switch (d.lage) {
              SchattenLage.gerade => z.maske,
              SchattenLage.gespiegelt => z.maske.spiegeln(),
              SchattenLage.gedreht => z.maske.drehen90(),
            },
        ];
        final breiter = max(teile[0].breite, teile[1].breite);
        expect(d.schatten.breite, inInclusiveRange(breiter, breiter + 5));
        expect(d.schatten.hoehe, max(teile[0].hoehe, teile[1].hoehe));
        for (final a in p.aufgaben.where((a) => !a.doppel)) {
          expect(a.versatz, 0);
        }
      }
    });

    test('gleicher Zufallsstart → gleiche Aufgabe', () {
      for (var r = 0; r < 7; r++) {
        for (var seed = 0; seed < 25; seed++) {
          final a = SchattenPuzzle.generate(r, Random(seed));
          final b = SchattenPuzzle.generate(r, Random(seed));
          expect(_beschreibe(a), _beschreibe(b), reason: 'R$r seed $seed');
        }
        expect(
          {
            for (var s = 0; s < 25; s++)
              _beschreibe(SchattenPuzzle.generate(r, Random(s))),
          }.length,
          greaterThan(20),
          reason: 'andere Startwerte → andere Rätsel',
        );
      }
    });

    test(
      'createPuzzle(schatten) liefert ein SchattenPuzzle für jeden Rang',
      () {
        for (var r = 0; r < 7; r++) {
          final p = createPuzzle(MinigameType.schatten, r, Random(r));
          expect(p, isA<SchattenPuzzle>());
          expect(p.type, MinigameType.schatten);
          expect(p.rang, r);
        }
      },
    );
  });

  group('Regeln (ux-spec 10.1 „Lösbarkeit und Eindeutigkeit“), MG2-0-15, MG2-1-09', () {
    test('1000 Rätsel (3000 Aufgaben) je Rang: alle Regeln erfüllt, kleinster Abstand ≥ 20 %', () {
      final zeilen = <String>[];
      for (var r = 0; r < 7; r++) {
        var kleinster = 1.0;
        var aufgaben = 0;
        for (final p in _raetsel(r)) {
          for (final a in p.aufgaben) {
            aufgaben++;
            final probleme = schattenAufgabeProbleme(a);
            expect(probleme, isEmpty, reason: 'R$r ${_beschreibe(p)}');
            kleinster = min(kleinster, schattenKleinsterAbstand(a));
          }
        }
        expect(kleinster, greaterThanOrEqualTo(0.2), reason: 'R$r');
        zeilen.add(
          'R$r: $aufgaben Aufgaben, kleinster Abstand '
          '${(kleinster * 100).toStringAsFixed(2)} %',
        );
      }
      // ignore: avoid_print
      print(zeilen.join('\n'));
    });

    test('genau eine Lösung: ein Bild mit dem Umriss des Ziels (R6: genau ein Paar)', () {
      for (var r = 0; r < 7; r++) {
        for (final p in _raetsel(r)) {
          for (final a in p.aufgaben) {
            final z = a.ziele[0];
            // Karten, die das Ziel sein könnten: gleicher Umriss in irgendeiner Lage.
            final passend = [
              for (var i = 0; i < a.karten.length; i++)
                if (a.karten[i].maske.gleichInIrgendeinerLage(z.maske) ||
                    (a.doppel && a.karten[i] == a.ziele[1]))
                  i,
            ];
            expect(passend.length, a.ziele.length, reason: 'R$r');
            expect(passend, a.richtigeKarten);
            if (a.doppel) {
              // Genau ein Paar ergibt den Doppelschatten (alle anderen Paare
              // weichen ab; Gegenprobe mit der langsamen Rechnung unten).
              var gleichePaare = 0;
              for (var i = 0; i < 5; i++) {
                for (var j = i + 1; j < 5; j++) {
                  for (final v in schattenVersaetze) {
                    final u = SchattenMaske.uebereinander(
                      a.lage.anwenden(a.karten[i].maske),
                      a.lage.anwenden(a.karten[j].maske),
                      v,
                    );
                    if (schattenAbstand(u, a.schatten) == 0) {
                      gleichePaare++;
                      expect(
                        {a.karten[i], a.karten[j]},
                        a.ziele.toSet(),
                        reason: 'R$r anderes Paar gleicht dem Schatten',
                      );
                      break;
                    }
                  }
                }
              }
              expect(gleichePaare, 1, reason: 'R$r');
            }
          }
        }
      }
    });

    test(
      'unabhängige Nachrechnung (langsam, ohne die Maske aus dem Code) stimmt',
      () {
        for (var r = 0; r < 7; r++) {
          for (final p in _raetsel(r).take(12)) {
            for (final a in p.aufgaben) {
              final schatten = a.doppel
                  ? _langsamDoppel(a.ziele[0], a.ziele[1], a.lage, a.versatz)
                  : _langsamLage(_langsamRaster(a.ziele[0]), a.lage);
              for (final d in a.ablenker) {
                for (final z in a.ziele) {
                  // Regel 1: auch gespiegelt/gedreht nie gleich.
                  for (final lage in _langsamAlle(_langsamRaster(d))) {
                    expect(
                      _gleich(lage, _langsamRaster(z)),
                      isFalse,
                      reason: 'R$r ${d.name}/${z.name}',
                    );
                  }
                  // Regel 2: 20 % vom Schatten(-Teil).
                  final teil = _langsamLage(_langsamRaster(z), a.lage);
                  expect(
                    1 - _langsamUeberdeckung(_langsamRaster(d), teil),
                    greaterThanOrEqualTo(0.2 - 1e-9),
                    reason: 'R$r ${d.name} gegen ${z.name}',
                  );
                  // gleicher Wert wie im Code
                  expect(
                    1 - _langsamUeberdeckung(_langsamRaster(d), teil),
                    closeTo(
                      schattenAbstand(d.maske, a.lage.anwenden(z.maske)),
                      1e-9,
                    ),
                  );
                }
              }
              if (a.doppel) {
                for (var i = 0; i < 5; i++) {
                  for (var j = i + 1; j < 5; j++) {
                    if (a.ziele.contains(a.karten[i]) &&
                        a.ziele.contains(a.karten[j])) {
                      continue;
                    }
                    for (final v in schattenVersaetze) {
                      final u = _langsamDoppel(
                        a.karten[i],
                        a.karten[j],
                        a.lage,
                        v,
                      );
                      expect(
                        1 - _langsamUeberdeckung(u, schatten),
                        greaterThanOrEqualTo(0.2 - 1e-9),
                        reason:
                            'R6 Paar ${a.karten[i].name}+${a.karten[j].name}',
                      );
                    }
                  }
                }
              }
            }
          }
        }
      },
    );

    test('Reichen die 19 Bilder? Auffüllen und Versuche je Rang', () {
      final zeilen = <String>[
        'Rang | Aufgaben | aufgefüllt | verworfene Versuche | meiste Versuche | keine gefunden',
      ];
      for (var r = 0; r < 7; r++) {
        _raetsel(r);
        final st = _statistik[r]!;
        zeilen.add(
          'R$r | ${st.aufgaben} | ${st.aufgefuellt} '
          '(${(100 * st.aufgefuellt / st.aufgaben).toStringAsFixed(1)} %) | '
          '${st.verworfen} | ${st.meisteVersuche} | ${st.keineGefunden}',
        );
        expect(st.aufgaben, 3000, reason: 'R$r');
        expect(st.keineGefunden, 0, reason: 'R$r: nie ohne gültige Aufgabe');
        expect(
          st.meisteVersuche,
          lessThan(schattenMaxVersuche ~/ 4),
          reason: 'R$r: weit weg von der Grenze',
        );
      }
      // ignore: avoid_print
      print(zeilen.join('\n'));
    });

    // --- Gegenversuche: Regel aus → die vollen Regeln finden Verstöße. ---
    test('Gegenversuch 20-%-Regel: ohne sie gibt es Aufgaben mit zu kleinem Abstand', () {
      var verstoesse = 0;
      for (var r = 2; r < 6; r++) {
        for (var seed = 0; seed < 300; seed++) {
          final p = SchattenPuzzle.generate(
            r,
            Random(seed),
            regeln: const SchattenRegeln(mindestAbstand: 0),
          );
          for (final a in p.aufgaben) {
            if (schattenAufgabeProbleme(a).isNotEmpty) verstoesse++;
          }
        }
      }
      expect(verstoesse, greaterThan(0));
    });

    test('Gegenversuch Paar-Regel (R6): ohne sie gibt es Doppelaufgaben mit gleichem Doppelschatten', () {
      var verstoesse = 0;
      for (var seed = 0; seed < 300; seed++) {
        final p = SchattenPuzzle.generate(
          6,
          Random(seed),
          regeln: const SchattenRegeln(paareEindeutig: false),
        );
        for (final a in p.aufgaben.where((a) => a.doppel)) {
          final probleme = schattenAufgabeProbleme(a);
          if (probleme.any((m) => m.contains('Paar'))) verstoesse++;
        }
      }
      expect(verstoesse, greaterThan(0));
    });

    // --- NM1-02: jedes Ziel trägt zum Doppelschatten bei. ---
    // Drei Seeds aus der Testrunde: dort deckte ein Ziel das andere ganz.
    const nm102Seeds = {480109270: 2, 1878556313: 1, 87247514: 2};

    /// Zählt Doppelaufgaben, in denen der Doppelschatten gleich dem Schatten
    /// eines der beiden Ziele allein ist (eigene Messung mit
    /// [schattenAbstand], nicht über [schattenAufgabeProbleme]).
    int deckungen(SchattenAufgabe a) => !a.doppel
        ? 0
        : [
            for (final z in a.ziele)
              if (schattenAbstand(a.schatten, a.lage.anwenden(z.maske)) == 0) z,
          ].length;

    test(
      'NM1-02: die drei Seeds der Testrunde (R6) haben keine Deckung mehr',
      () {
        for (final e in nm102Seeds.entries) {
          final p = SchattenPuzzle.generate(6, Random(e.key));
          for (final a in p.aufgaben) {
            expect(deckungen(a), 0, reason: 'Seed ${e.key}');
            expect(
              schattenAufgabeProbleme(a),
              isEmpty,
              reason: 'Seed ${e.key}',
            );
          }
          // Die Doppelaufgabe steht an der Stelle aus der Testrunde.
          expect(p.aufgaben[e.value].doppel, isTrue, reason: 'Seed ${e.key}');
        }
      },
    );

    test(
      'NM1-02: 2500 weitere R6-Rätsel ohne Deckung, Versuche unter der Grenze',
      () {
        final st = SchattenStatistik();
        var doppel = 0;
        for (var seed = 1; seed <= 2500; seed++) {
          final p = SchattenPuzzle.generate(
            6,
            Random(seed * 7919),
            statistik: st,
          );
          for (final a in p.aufgaben.where((a) => a.doppel)) {
            doppel++;
            expect(a.ziele.length, 2);
            expect(deckungen(a), 0, reason: 'Seed ${seed * 7919}');
            expect(schattenAufgabeProbleme(a), isEmpty);
          }
        }
        // ignore: avoid_print
        print(
          'NM1-02 Doppelaufgaben=$doppel meisteVersuche=${st.meisteVersuche} '
          'Grenze=$schattenMaxVersuche keineGefunden=${st.keineGefunden}',
        );
        expect(doppel, 2500);
        expect(st.keineGefunden, 0);
        expect(st.meisteVersuche, lessThan(schattenMaxVersuche));
      },
    );

    // --- RN1-07 / NM2-03: das zweite Ziel trägt mindestens 10 % bei. ---
    /// Kleinster Beitrag eines Ziels zum Doppelschatten (eigene Messung mit
    /// [schattenAbstand]): Abstand des Doppelschattens zum Schatten eines
    /// Ziels allein, kleinerer der beiden Werte.
    double kleinsterBeitrag(SchattenAufgabe a) => [
      for (final z in a.ziele)
        schattenAbstand(a.schatten, a.lage.anwenden(z.maske)),
    ].reduce(min);

    test('RN1-07: die Grenze ist 10 %', () {
      expect(schattenMindestBeitrag, 0.10);
      expect(SchattenRegeln.alle.mindestBeitrag, schattenMindestBeitrag);
    });

    test(
      'RN1-07: 1000 R6-Rätsel, jede Doppelaufgabe trägt je Ziel ≥ 10 % bei',
      () {
        var doppel = 0;
        var kleinster = 1.0;
        for (final p in _raetsel(6)) {
          for (final a in p.aufgaben.where((a) => a.doppel)) {
            doppel++;
            kleinster = min(kleinster, kleinsterBeitrag(a));
            expect(
              kleinsterBeitrag(a),
              greaterThanOrEqualTo(schattenMindestBeitrag),
              reason:
                  '${a.ziele.map((z) => z.name)} ${a.lage.name} ${a.versatz}',
            );
            expect(schattenAufgabeProbleme(a), isEmpty);
          }
        }
        expect(doppel, 1000);
        // ignore: avoid_print
        print(
          'RN1-07 R6: $doppel Doppelaufgaben, kleinster Beitrag '
          '${(kleinster * 100).toStringAsFixed(2)} %',
        );
      },
    );

    test('Gegenversuch RN1-07: ohne die Grenze gibt es R6-Doppelaufgaben '
        'unter 10 %, und die Prüfung meldet sie', () {
      const ohne = SchattenRegeln(mindestBeitrag: 0);
      var darunter = 0;
      for (var seed = 0; seed < 400; seed++) {
        final p = SchattenPuzzle.generate(6, Random(seed), regeln: ohne);
        for (final a in p.aufgaben.where((a) => a.doppel)) {
          if (kleinsterBeitrag(a) < schattenMindestBeitrag) {
            darunter++;
            expect(
              schattenAufgabeProbleme(a).any((m) => m.contains('zu wenig')),
              isTrue,
            );
            // Ohne die Grenze (nur „nicht ganz gedeckt“) ist sie gültig.
            expect(schattenAufgabeProbleme(a, regeln: ohne), isEmpty);
          }
        }
      }
      expect(darunter, greaterThan(0));
    });

    test('RN1-07: R0 bis R5 erzeugen dieselben Aufgaben wie vor der Grenze '
        '(Fingerabdruck über 300 Seeds je Rang)', () {
      // FNV-1a über die Beschreibungen, vor der Änderung gemessen.
      const erwartet = [
        833479795,
        1200643597,
        4242222460,
        3031093523,
        2424106334,
        520513857,
      ];
      for (var r = 0; r < 6; r++) {
        var h = 0x811c9dc5;
        final text = [
          for (var seed = 0; seed < 300; seed++)
            _beschreibe(SchattenPuzzle.generate(r, Random(seed))),
        ].join('\n');
        for (final c in text.codeUnits) {
          h = ((h ^ c) * 0x01000193) & 0xffffffff;
        }
        expect(h, erwartet[r], reason: 'R$r');
      }
    });

    test('Gegenversuch NM1-02: ohne die Regel kommen die drei Seeds und weitere mit Deckung vor', () {
      const aus = SchattenRegeln(jedesZielTraegtBei: false);
      final gesehen = <int>{};
      for (final seed in nm102Seeds.keys) {
        final p = SchattenPuzzle.generate(6, Random(seed), regeln: aus);
        for (final a in p.aufgaben) {
          if (deckungen(a) > 0) {
            gesehen.add(seed);
            // Die Prüf-Funktion mit allen Regeln meldet es.
            expect(
              schattenAufgabeProbleme(a).any((m) => m.contains('deckt')),
              isTrue,
            );
          }
        }
      }
      expect(gesehen, nm102Seeds.keys.toSet());
    });

    test('Regel „kein gleicher Umriss“: die Prüfung erkennt gedrehte und gespiegelte Gleiche', () {
      // Mit den 19 Bildern kommt kein gleicher Umriss vor (siehe „keine zwei
      // Bilder …“); die Regel hängt an dieser Funktion.
      final z = SchattenMotiv.teddy.maske;
      for (final lage in z.alleLagen) {
        expect(lage.gleichInIrgendeinerLage(z), isTrue);
      }
      expect(SchattenMotiv.hund.maske.gleichInIrgendeinerLage(z), isFalse);
      final f = SchattenMaske.ausReihen(['##', '#.', '#.']);
      expect(f.drehen270().gleichInIrgendeinerLage(f), isTrue);
      expect(f.spiegeln().drehen90().gleichInIrgendeinerLage(f), isTrue);
    });
  });

  group('Spielzustand', () {
    SchattenPuzzle neu(int r, [int seed = 3]) =>
        SchattenPuzzle.generate(r, Random(seed));

    int falsche(SchattenPuzzle p) =>
        [for (var i = 0; i < p.aufgabe.karten.length; i++) i]
            .firstWhere((i) => !p.aufgabe.istRichtig(i));

    test(
      'Start: Fortschritt 0, nichts gelöst, alle Karten offen und tippbar',
      () {
        final p = neu(3);
        expect(p.fortschritt, 0);
        expect(p.aufgabeNr, 0);
        expect(p.solved, isFalse);
        expect(p.mistakes, 0);
        expect(p.aufgabeGeloest, isFalse);
        for (var i = 0; i < 5; i++) {
          expect(p.karte(i), SchattenKarte.offen);
          expect(p.kannTippen(i), isTrue);
        }
        expect(p.type, MinigameType.schatten);
      },
    );

    test('falsche Karte: wird weggelegt, zählt einen Fehler, ist nicht mehr tippbar', () {
      final p = neu(3);
      final f = falsche(p);
      expect(p.tippe(f), SchattenTipp.falsch);
      expect(p.karte(f), SchattenKarte.weggelegt);
      expect(p.kannTippen(f), isFalse);
      expect(p.mistakes, 1);
      expect(p.fehlerInAufgabe, 1);
      // Nochmal darauf: nichts, kein zweiter Fehler.
      expect(p.tippe(f), SchattenTipp.nichts);
      expect(p.mistakes, 1);
      // Die Aufgabe ist weiter lösbar.
      expect(p.tippe(p.aufgabe.richtigeKarten.single), SchattenTipp.richtig);
      expect(p.aufgabeGeloest, isTrue);
      expect(p.fortschritt, 1);
      expect(p.mistakes, 1);
    });

    test(
      'richtige Karte: Aufgabe gelöst, bleibt gezeigt, bis weiter() kommt',
      () {
        final p = neu(2);
        final r = p.aufgabe.richtigeKarten.single;
        expect(p.tippe(r), SchattenTipp.richtig);
        expect(p.karte(r), SchattenKarte.richtig);
        expect(p.aufgabeGeloest, isTrue);
        expect(p.aufgabeNr, 0);
        expect(p.fortschritt, 1);
        expect(p.solved, isFalse);
        // Tipp auf eine andere Karte, solange das Bild gezeigt wird: nichts.
        final f = falsche(p);
        expect(p.tippe(f), SchattenTipp.nichts);
        expect(p.mistakes, 0);
        expect(p.karte(f), SchattenKarte.offen);
        expect(p.weiter(), isTrue);
        expect(p.aufgabeNr, 1);
        expect(p.aufgabeGeloest, isFalse);
        expect(p.fortschritt, 1);
        for (var i = 0; i < p.aufgabe.karten.length; i++) {
          expect(
            p.karte(i),
            SchattenKarte.offen,
            reason: 'neue Aufgabe, alle offen',
          );
        }
        expect(p.weiter(), isFalse, reason: 'noch nicht gelöst');
      },
    );

    test('dritte Aufgabe → Rätsel gelöst; danach ändert kein Tipp etwas', () {
      final p = neu(1);
      for (var k = 0; k < 3; k++) {
        expect(p.solved, isFalse);
        expect(p.tippe(p.aufgabe.richtigeKarten.single), SchattenTipp.richtig);
        expect(p.fortschritt, k + 1);
        if (k < 2) expect(p.weiter(), isTrue);
      }
      expect(p.solved, isTrue);
      expect(p.aufgabeGeloest, isTrue);
      expect(p.aufgabeNr, 2);
      expect(p.weiter(), isFalse);
      final vorher = (p.fortschritt, p.mistakes, p.aufgabeNr);
      for (var i = 0; i < p.aufgabe.karten.length; i++) {
        expect(p.kannTippen(i), isFalse);
        expect(p.tippe(i), SchattenTipp.nichts);
      }
      expect((p.fortschritt, p.mistakes, p.aufgabeNr), vorher);
      expect(p.stelleLoesungHer(), isFalse);
      expect(p.loeseMitHilfe(), isFalse);
      expect(p.mitHilfe, isFalse);
    });

    test('Fehlerzähler = falsche Tipps über alle 3 Aufgaben', () {
      final p = neu(4);
      for (var k = 0; k < 3; k++) {
        final falscheKarten = [
          for (var i = 0; i < p.aufgabe.karten.length; i++)
            if (!p.aufgabe.istRichtig(i)) i,
        ];
        p.tippe(falscheKarten[0]);
        p.tippe(falscheKarten[1]);
        expect(p.fehlerInAufgabe, 2);
        p.tippe(p.aufgabe.richtigeKarten.single);
        if (k < 2) p.weiter();
        expect(p.fehlerInAufgabe, k < 2 ? 0 : 2);
      }
      expect(p.solved, isTrue);
      expect(p.mistakes, 6);
      expect(p.fehlerFuerRang, 6);
    });

    test(
      'alle falschen Karten weggelegt: die richtige bleibt (Ausprobieren geht)',
      () {
        for (var r = 0; r < 7; r++) {
          final p = neu(r, 11 + r);
          for (var i = 0; i < p.aufgabe.karten.length; i++) {
            if (!p.aufgabe.istRichtig(i)) p.tippe(i);
          }
          expect(p.solved, isFalse);
          for (final i in p.aufgabe.richtigeKarten) {
            expect(p.kannTippen(i), isTrue, reason: 'R$r');
          }
          expect(p.mistakes, p.aufgabe.ablenker.length);
        }
      },
    );

    test('R6 Doppelaufgabe: erst nach der zweiten richtigen Karte gelöst', () {
      for (var seed = 0; seed < 20; seed++) {
        final p = neu(6, seed);
        // bis zur Doppelaufgabe lösen
        while (!p.aufgabe.doppel) {
          expect(
            p.tippe(p.aufgabe.richtigeKarten.single),
            SchattenTipp.richtig,
          );
          expect(p.weiter(), isTrue);
        }
        final stand = p.fortschritt;
        final rk = p.aufgabe.richtigeKarten;
        expect(rk.length, 2);
        expect(p.tippe(rk[0]), SchattenTipp.richtig);
        expect(p.karte(rk[0]), SchattenKarte.richtig);
        expect(p.aufgabeGeloest, isFalse, reason: 'erst eine von zwei');
        expect(p.fortschritt, stand);
        expect(p.gefunden, 1);
        expect(p.weiter(), isFalse);
        // Dieselbe Karte nochmal zählt nicht als zweite.
        expect(p.tippe(rk[0]), SchattenTipp.nichts);
        expect(p.aufgabeGeloest, isFalse);
        // Falsche Karte dazwischen: Fehler, Aufgabe läuft weiter.
        expect(p.tippe(falsche(p)), SchattenTipp.falsch);
        expect(p.aufgabeGeloest, isFalse);
        expect(p.tippe(rk[1]), SchattenTipp.richtig);
        expect(p.aufgabeGeloest, isTrue);
        expect(p.fortschritt, stand + 1);
        expect(p.mistakes, 1);
      }
    });

    test('Hilfe löst das GANZE Rätsel, zählt 1 Fehler; die Aufgabe bleibt als gelöst gezeigt', () {
      final p = neu(2);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(p.fortschritt, 3);
      expect(p.aufgabeNr, 0, reason: 'die laufende Aufgabe wird gezeigt');
      expect(p.aufgabeGeloest, isTrue);
      for (final i in p.aufgabe.richtigeKarten) {
        expect(p.karte(i), SchattenKarte.richtig);
      }
      expect(p.mistakes, 0);
      expect(p.fehlerFuerRang, 1);
      expect(p.weiter(), isFalse);
      expect(p.tippe(0), SchattenTipp.nichts);
      expect(p.canHint, isFalse);
    });

    test('Hilfe in R6 mitten in der Doppelaufgabe: beide Karten richtig', () {
      final p = neu(6, 2);
      while (!p.aufgabe.doppel) {
        p.tippe(p.aufgabe.richtigeKarten.single);
        p.weiter();
      }
      p.tippe(p.aufgabe.richtigeKarten[0]);
      p.tippe(falsche(p));
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.solved, isTrue);
      for (final i in p.aufgabe.richtigeKarten) {
        expect(p.karte(i), SchattenKarte.richtig);
      }
      expect(p.fehlerFuerRang, p.mistakes + 1);
      expect(p.mistakes, 1);
    });

    test('Hilfe nach einer falschen Karte und nach einer gelösten Aufgabe', () {
      final p = neu(5, 9);
      p.tippe(falsche(p));
      p.tippe(p.aufgabe.richtigeKarten.single);
      p.weiter();
      expect(p.fortschritt, 1);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.aufgabeNr, 1);
      expect(p.fortschritt, 3);
      expect(p.fehlerFuerRang, 2);
    });

    test('Tipp außerhalb der Karten: nichts', () {
      final p = neu(0);
      expect(p.tippe(-1), SchattenTipp.nichts);
      expect(p.tippe(3), SchattenTipp.nichts);
      expect(p.mistakes, 0);
    });
  });

  group('schatten_aha (ux-spec 10.8, MG2-1-11)', () {
    test('Zähler zählt bei „Los!“ vor dem Rätsel: Rätsel 1, 2, 3 ja, Rätsel 4 nein', () {
      // Wie im Spiel: Erklärung → „Los!“ (Zähler +1) → Rätsel → gelöst.
      var erklaerungen = 0;
      final zeigen = <bool>[];
      for (var raetsel = 1; raetsel <= 5; raetsel++) {
        erklaerungen++; // DreamfallGame.erklaerungGestartet
        final p = SchattenPuzzle.generate(1, Random(raetsel));
        while (!p.solved) {
          p.tippe(p.aufgabe.richtigeKarten.single);
          p.weiter();
        }
        zeigen.add(schattenAhaZeigen(erklaerungen)); // beim Lösen
      }
      expect(zeigen, [true, true, true, false, false]);
    });

    test('Grenzen: 1, 2, 3 ja; 4 und mehr nein', () {
      expect([1, 2, 3, 4, 5, 100].map(schattenAhaZeigen).toList(), [
        true, true, true, false, false, false, //
      ]);
    });
  });
}

/// 1000 Rätsel (3000 Aufgaben) je Rang, einmal erzeugt; Seeds 0 … 999.
final _zwischen = <int, List<SchattenPuzzle>>{};
final _statistik = <int, SchattenStatistik>{};

List<SchattenPuzzle> _raetsel(int rang) {
  return _zwischen.putIfAbsent(rang, () {
    final st = _statistik[rang] = SchattenStatistik();
    return [
      for (var seed = 0; seed < 1000; seed++)
        SchattenPuzzle.generate(rang, Random(seed), statistik: st),
    ];
  });
}

String _beschreibe(SchattenPuzzle p) => [
  for (final a in p.aufgaben)
    '${a.ziele.map((z) => z.name)}|${a.lage.name}|${a.versatz}|${a.karten.map((k) => k.name)}',
].join(';');

// --- Langsame, unabhängige Nachrechnung (nur für den Test) -----------------

typedef _Raster = List<List<bool>>;

_Raster _langsamRaster(SchattenMotiv m) {
  final rows = m.sprite.rows;
  var minX = 99, maxX = -1, minY = 99, maxY = -1;
  for (var y = 0; y < rows.length; y++) {
    for (var x = 0; x < rows[y].length; x++) {
      if (rows[y][x] != '.') {
        minX = min(minX, x);
        maxX = max(maxX, x);
        minY = min(minY, y);
        maxY = max(maxY, y);
      }
    }
  }
  return [
    for (var y = minY; y <= maxY; y++)
      [
        for (var x = minX; x <= maxX; x++)
          x < rows[y].length && rows[y][x] != '.',
      ],
  ];
}

_Raster _spiegeln(_Raster g) => [for (final r in g) r.reversed.toList()];

/// 90° im Uhrzeigersinn: Zeilen und Spalten tauschen, dann jede Zeile umdrehen.
_Raster _dreh(_Raster g) => [
  for (var x = 0; x < g[0].length; x++)
    [for (var y = g.length - 1; y >= 0; y--) g[y][x]],
];

_Raster _langsamLage(_Raster g, SchattenLage l) => switch (l) {
  SchattenLage.gerade => g,
  SchattenLage.gespiegelt => _spiegeln(g),
  SchattenLage.gedreht => _dreh(g),
};

List<_Raster> _langsamAlle(_Raster g) {
  final out = <_Raster>[];
  for (var s = 0; s < 2; s++) {
    var h = s == 0 ? g : _spiegeln(g);
    for (var i = 0; i < 4; i++) {
      out.add(h);
      h = _dreh(h);
    }
  }
  return out;
}

bool _gleich(_Raster a, _Raster b) {
  if (a.length != b.length || a[0].length != b[0].length) return false;
  for (var y = 0; y < a.length; y++) {
    for (var x = 0; x < a[0].length; x++) {
      if (a[y][x] != b[y][x]) return false;
    }
  }
  return true;
}

/// Doppelschatten auf einer festen Fläche: beide unten bündig, linke Kante
/// von [y] um [v] gegenüber [x] verschoben.
_Raster _langsamDoppel(
  SchattenMotiv x,
  SchattenMotiv y,
  SchattenLage l,
  int v,
) {
  final a = _langsamLage(_langsamRaster(x), l);
  final b = _langsamLage(_langsamRaster(y), l);
  final links = v < 0 ? -v : 0, rechts = v < 0 ? 0 : v;
  final w = max(links + a[0].length, rechts + b[0].length);
  final h = max(a.length, b.length);
  final g = [for (var i = 0; i < h; i++) List.filled(w, false)];
  for (var i = 0; i < a.length; i++) {
    for (var j = 0; j < a[0].length; j++) {
      if (a[i][j]) g[i + h - a.length][j + links] = true;
    }
  }
  for (var i = 0; i < b.length; i++) {
    for (var j = 0; j < b[0].length; j++) {
      if (b[i][j]) g[i + h - b.length][j + rechts] = true;
    }
  }
  return g;
}

int _zaehle(_Raster g) => g.fold(0, (s, r) => s + r.where((p) => p).length);

/// Größte „gemeinsam / Vereinigung“ über alle Verschiebungen, Pixel für Pixel.
double _langsamUeberdeckung(_Raster a, _Raster b) {
  final pa = _zaehle(a), pb = _zaehle(b);
  var best = 0.0;
  for (var dy = -b.length + 1; dy < a.length; dy++) {
    for (var dx = -b[0].length + 1; dx < a[0].length; dx++) {
      var gem = 0;
      for (var y = 0; y < a.length; y++) {
        final by = y - dy;
        if (by < 0 || by >= b.length) continue;
        for (var x = 0; x < a[0].length; x++) {
          final bx = x - dx;
          if (bx < 0 || bx >= b[0].length) continue;
          if (a[y][x] && b[by][bx]) gem++;
        }
      }
      if (gem > 0) best = max(best, gem / (pa + pb - gem));
    }
  }
  return best;
}
