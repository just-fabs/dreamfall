import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:flutter_test/flutter_test.dart';

/// Was passt nicht?, Logik (ux-spec 10.4, MG2-0-15, MG2-4-xx).

const _alleRaenge = [0, 1, 2, 3, 4, 5, 6];

// ---------------------------------------------------------------------------
// Eigener Löser, unabhängig vom Generator und von `wpnAlleinAnders`.
// Er sieht nur Bild, Richtung, Anzahl, Größe und Gruppe der Karten als
// Zeichenketten und zählt selbst.
// ---------------------------------------------------------------------------

/// Merkmale als Zeichenketten je Karte. [farbfrei]: das Bild wird durch seine
/// Graustufen-Signatur ersetzt (Graustufen-Probe, MG2-4-05).
Map<String, List<String>> _merkmale(
  List<WpnKarte> karten, {
  bool farbfrei = false,
}) {
  String bild(WpnKarte k) => farbfrei
      ? wpnKartenBild(WpnKarte(k.bild), grau: true).join(',')
      : k.bild.name;
  return {
    'art': [for (final k in karten) bild(k)],
    'richtung': [for (final k in karten) k.richtung.name],
    'anzahl': [for (final k in karten) '${k.anzahl}'],
    'groesse': [for (final k in karten) k.groesse.name],
    'oberbegriff': [for (final k in karten) k.bild.gruppe.name],
  };
}

/// Alle (Merkmal, Karte)-Paare, in denen eine Karte allein anders ist.
Set<(String, int)> _alleinAnders(
  List<WpnKarte> karten, {
  bool farbfrei = false,
}) {
  final aus = <(String, int)>{};
  for (final e in _merkmale(karten, farbfrei: farbfrei).entries) {
    final werte = e.value;
    for (var i = 0; i < werte.length; i++) {
      final gleichWieIch = werte.where((w) => w == werte[i]).length;
      final andereAlleGleich =
          {
            for (var j = 0; j < werte.length; j++)
              if (j != i) werte[j],
          }.length ==
          1;
      if (gleichWieIch == 1 && andereAlleGleich) aus.add((e.key, i));
    }
  }
  return aus;
}

/// Prüft eine Aufgabe nur mit dem eigenen Löser. Leere Liste = in Ordnung.
List<String> _pruefeEigen(WpnAufgabe a) {
  final fehler = <String>[];
  final lone = _alleinAnders(a.karten);
  final karten = {for (final p in lone) p.$2};
  if (karten.length != 1 || !karten.contains(a.zielIndex)) {
    fehler.add('allein anders: $lone, Ziel ${a.zielIndex}');
  }
  if (!lone.contains((a.ziel.name, a.zielIndex))) {
    fehler.add('Ziel-Merkmal ${a.ziel.name} lässt die Zielkarte nicht allein');
  }
  // Graustufen: die Zielkarte unterscheidet sich von jeder Karte, die im
  // Ziel-Merkmal einen anderen Wert hat, in mindestens 6 Pixeln.
  for (var i = 0; i < a.karten.length; i++) {
    final z = a.karten[a.zielIndex], k = a.karten[i];
    if (i == a.zielIndex || z.wert(a.ziel) == k.wert(a.ziel)) continue;
    // Eigene Zählung: Pixel-Listen Eintrag für Eintrag verglichen.
    final x = wpnKartenBild(z, grau: true), y = wpnKartenBild(k, grau: true);
    final xs = {
      for (var p = 0; p < x.length; p += 3) (x[p], x[p + 1]): x[p + 2],
    };
    final ys = {
      for (var p = 0; p < y.length; p += 3) (y[p], y[p + 1]): y[p + 2],
    };
    final alle = {...xs.keys, ...ys.keys};
    final d = alle.where((o) => xs[o] != ys[o]).length;
    if (d < 6) {
      fehler.add('Zielkarte sieht ohne Farbe fast aus wie Karte $i ($d)');
    }
  }
  // Oberbegriff (Regel 4): ein Spielzeug, sonst Tiere, alle verschieden.
  if (a.ziel == WpnMerkmal.oberbegriff) {
    final tiere = [
      for (final k in a.karten)
        if (k.bild.gruppe == WpnGruppe.tiere) k.bild.name,
    ];
    final spiel = [
      for (final k in a.karten)
        if (k.bild.gruppe != WpnGruppe.tiere) k.bild.gruppe.name,
    ];
    if (spiel.length != 1 || spiel.single != 'spielsachen') {
      fehler.add('Oberbegriff: Nicht-Tiere $spiel');
    }
    if (tiere.toSet().length != tiere.length) {
      fehler.add('Tiere doppelt $tiere');
    }
  }
  return fehler;
}

/// 1000 Aufgaben für [rang] (334 Rätsel à 3, danach auf 1000 gekürzt).
List<WpnAufgabe> _tausend(
  int rang,
  int seed, {
  WpnRegeln regeln = WpnRegeln.alle,
}) {
  final rng = Random(seed);
  final aus = <WpnAufgabe>[];
  while (aus.length < 1000) {
    aus.addAll(
      WasPasstNichtPuzzle.generate(rang, rng, regeln: regeln).aufgaben,
    );
  }
  return aus.take(1000).toList();
}

Map<WpnMerkmal, int> _verteilung(List<WpnAufgabe> l) {
  final m = {for (final k in WpnMerkmal.values) k: 0};
  for (final a in l) {
    m[a.ziel] = m[a.ziel]! + 1;
  }
  return m;
}

void main() {
  group('Bilder und Bild-Listen (10.4)', () {
    test('17 Bilder, Gruppen wie in der Spec, nie Teddy oder Roboter', () {
      expect(WpnBild.values.length, 17);
      expect(
        {for (final b in WpnBild.derGruppe(WpnGruppe.tiere)) b.label},
        {
          'Schaf',
          'Hund',
          'Ente',
          'Igel',
          'Hase',
          'Eule',
          'Schnecke',
          'Maus',
          'Fisch',
        },
      );
      expect(
        {for (final b in WpnBild.derGruppe(WpnGruppe.spielsachen)) b.label},
        {'Ball', 'Kreisel', 'Zug', 'Flugzeug'},
      );
      expect(
        {for (final b in WpnBild.derGruppe(WpnGruppe.himmel)) b.label},
        {'Mond', 'Wolke', 'Stern-Kumpel'},
      );
      expect(WpnBild.derGruppe(WpnGruppe.symbole), [WpnBild.herz]);
      for (final b in WpnBild.values) {
        final t = '${b.name} ${b.label}'.toLowerCase();
        expect(t.contains('teddy') || t.contains('roboter'), isFalse);
        expect(b.breite, greaterThan(0));
        expect(b.hoehe, greaterThan(0));
      }
    });

    test('Farbe ist kein Merkmal, die Karte hat keine Farbe', () {
      for (final m in WpnMerkmal.values) {
        expect(m.name.toLowerCase().contains('farb'), isFalse);
      }
      expect(WpnMerkmal.values.map((m) => m.name).toSet(), {
        'art',
        'richtung',
        'anzahl',
        'groesse',
        'oberbegriff',
      });
      // Eine Karte ist durch Bild, Richtung, Anzahl, Größe festgelegt.
      expect(const WpnKarte(WpnBild.ente), const WpnKarte(WpnBild.ente));
      expect(
        const WpnKarte(WpnBild.ente) == const WpnKarte(WpnBild.ente, anzahl: 2),
        isFalse,
      );
    });

    test('Anzahl-Bilder: auf der Spec-Liste UND bis 11 × 10 Pixel', () {
      final liste = {
        WpnBild.ente, WpnBild.ball, WpnBild.mond, WpnBild.herz, //
        WpnBild.hase, WpnBild.eule, WpnBild.wolke, WpnBild.kreisel,
        WpnBild.sternKumpel,
      };
      for (final b in WpnBild.values) {
        if (b.anzahlBild) {
          expect(b.breite, lessThanOrEqualTo(11), reason: b.name);
          expect(b.hoehe, lessThanOrEqualTo(10), reason: b.name);
          expect(liste, contains(b), reason: b.name);
        }
      }
      // Abweichung von der Spec: Die Eule steht auf der Liste, ist aber
      // 10 × 12 und passt nicht in 3 im Dreieck.
      expect((WpnBild.eule.breite, WpnBild.eule.hoehe), (10, 12));
      expect(WpnBild.eule.anzahlBild, isFalse);
      expect(
        WpnBild.values.where((b) => b.anzahlBild).toSet(),
        liste.difference({WpnBild.eule}),
      );
    });

    test(
      'Richtung-Bilder sehen gespiegelt anders aus, nie Ball, Herz, Kreisel',
      () {
        for (final b in WpnBild.values.where((b) => b.richtungBild)) {
          expect(
            wpnSpiegelUnterschied(b),
            greaterThanOrEqualTo(6),
            reason: '${b.name} sieht gespiegelt fast gleich aus',
          );
        }
        for (final b in [WpnBild.ball, WpnBild.herz, WpnBild.kreisel]) {
          expect(b.richtungBild, isFalse);
        }
        // Abweichung von der Spec: Der Hase ist Pixel für Pixel symmetrisch.
        expect(wpnSpiegelUnterschied(WpnBild.hase), 0);
        expect(WpnBild.hase.richtungBild, isFalse);
        expect(WpnBild.values.where((b) => b.richtungBild).toSet(), {
          WpnBild.ente, WpnBild.eule, WpnBild.mond, //
          WpnBild.maus, WpnBild.schnecke, WpnBild.igel,
        });
        // Gespiegelt sieht wirklich anders aus (in Farbe und in Graustufen).
        for (final b in WpnBild.values.where((b) => b.richtungBild)) {
          for (final grau in [false, true]) {
            expect(
              wpnSehenGleichAus(
                WpnKarte(b),
                WpnKarte(b, richtung: WpnRichtung.gespiegelt),
                grau: grau,
              ),
              isFalse,
              reason: '${b.name} grau=$grau',
            );
          }
        }
      },
    );

    test(
      'Graustufen: alle 17 Bilder sehen auch ohne Farbe verschieden aus',
      () {
        for (final a in WpnBild.values) {
          for (final b in WpnBild.values) {
            if (a == b) continue;
            expect(
              wpnSehenGleichAus(WpnKarte(a), WpnKarte(b), grau: true),
              isFalse,
              reason: '${a.name} / ${b.name}',
            );
          }
        }
      },
    );
  });

  group('Platz auf der Karte', () {
    test(
      'jedes Bild 2-fach einzeln, jedes Anzahl-Bild 2-fach ×2 und ×3 passt',
      () {
        for (final b in WpnBild.values) {
          for (final g in WpnGroesse.values) {
            expect(
              wpnPasstInKarte(WpnKarte(b, groesse: g)),
              isTrue,
              reason: b.name,
            );
            if (b.anzahlBild) {
              for (final n in [2, 3]) {
                expect(
                  wpnPasstInKarte(WpnKarte(b, anzahl: n, groesse: g)),
                  isTrue,
                  reason: '${b.name} ×$n ${g.name}',
                );
              }
            }
          }
        }
        // Die Eule (10 × 12) würde im Dreieck nicht passen.
        expect(
          wpnPasstInKarte(const WpnKarte(WpnBild.eule, anzahl: 3)),
          isFalse,
        );
      },
    );

    test('Plätze liegen in der Karte und überlappen nicht', () {
      for (final b in WpnBild.values.where((b) => b.anzahlBild)) {
        for (final n in [1, 2, 3]) {
          for (final f in [1, 2]) {
            final p = wpnPlaetze(
              bildBreite: b.breite,
              bildHoehe: b.hoehe,
              anzahl: n,
              faktor: f,
            );
            expect(p.length, n);
            final w = b.breite * f, h = b.hoehe * f;
            for (final (x, y) in p) {
              expect(x, greaterThanOrEqualTo(1));
              expect(y, greaterThanOrEqualTo(1));
              expect(x + w, lessThanOrEqualTo(wpnKartenBreite - 1));
              expect(y + h, lessThanOrEqualTo(wpnKartenHoeheMin - 1));
            }
            for (var i = 0; i < n; i++) {
              for (var j = i + 1; j < n; j++) {
                final (x1, y1) = p[i];
                final (x2, y2) = p[j];
                final getrennt =
                    x1 + w <= x2 ||
                    x2 + w <= x1 ||
                    y1 + h <= y2 ||
                    y2 + h <= y1;
                expect(getrennt, isTrue, reason: '${b.name} ×$n 1-fach/$f');
              }
            }
          }
        }
      }
    });

    test('3 sind ein Dreieck: eins oben mittig, zwei darunter', () {
      final p = wpnPlaetze(bildBreite: 10, bildHoehe: 9, anzahl: 3, faktor: 2);
      expect(p[0].$2, lessThan(p[1].$2));
      expect(p[1].$2, p[2].$2);
      // Mitte oben = Mitte der zwei darunter (auf 1 Pixel genau).
      expect((2 * p[0].$1 - p[1].$1 - p[2].$1).abs(), lessThanOrEqualTo(1));
    });
  });

  group('TalkBack-Beschreibung', () {
    test('Beispiele aus der Spec', () {
      expect(
        wpnKartenBeschreibung(const WpnKarte(WpnBild.ente, anzahl: 2)),
        'zwei große Enten, schauen nach rechts',
      );
      expect(
        wpnKartenBeschreibung(const WpnKarte(WpnBild.ball)),
        'ein großer Ball',
      );
      expect(
        wpnKartenBeschreibung(
          const WpnKarte(WpnBild.ente, richtung: WpnRichtung.gespiegelt),
        ),
        'eine große Ente, schaut nach links',
      );
      expect(
        wpnKartenBeschreibung(
          const WpnKarte(WpnBild.maus, groesse: WpnGroesse.klein),
        ),
        'eine kleine Maus, schaut nach links',
      );
      expect(
        wpnKartenBeschreibung(
          const WpnKarte(
            WpnBild.maus,
            richtung: WpnRichtung.gespiegelt,
            anzahl: 3,
            groesse: WpnGroesse.klein,
          ),
        ),
        'drei kleine Mäuse, schauen nach rechts',
      );
      expect(
        wpnKartenBeschreibung(
          const WpnKarte(WpnBild.schaf, groesse: WpnGroesse.klein),
        ),
        'ein kleines Schaf',
      );
    });

    test('nennt alle Merkmale: Zahl, Größe, Art und Richtung', () {
      final alle = <String>{};
      for (final b in WpnBild.values) {
        for (final r in WpnRichtung.values) {
          for (final n in [1, 2, 3]) {
            for (final g in WpnGroesse.values) {
              final k = WpnKarte(b, richtung: r, anzahl: n, groesse: g);
              final t = wpnKartenBeschreibung(k);
              alle.add(t);
              expect(
                t,
                contains(n == 1 ? b.label : b.mehrzahl),
                reason: '$k: Art',
              );
              expect(
                t,
                contains(g == WpnGroesse.gross ? 'groß' : 'klein'),
                reason: '$k: Größe',
              );
              expect(
                t.startsWith(['ein', 'zwei', 'drei'][n - 1]),
                isTrue,
                reason: '$k: Anzahl',
              );
              if (b.blick != null) {
                expect(t, contains('nach'), reason: '$k: Richtung');
              }
            }
          }
        }
      }
      // Zwei Karten, die sich in einem sichtbaren Merkmal unterscheiden,
      // klingen verschieden (Richtung nur bei Richtung-Bildern sichtbar).
      for (final b in WpnBild.values.where((b) => b.richtungBild)) {
        expect(
          wpnKartenBeschreibung(WpnKarte(b)),
          isNot(
            wpnKartenBeschreibung(
              WpnKarte(b, richtung: WpnRichtung.gespiegelt),
            ),
          ),
          reason: b.name,
        );
      }
    });
  });

  group('Rang-Tabelle 10.5', () {
    test('Kartenzahl, Ziel-Merkmale, Ablenkung je Rang', () {
      const karten = [4, 4, 5, 5, 6, 6, 6];
      const ablenkung = [0, 0, 0, 0, 1, 1, 2];
      for (final r in _alleRaenge) {
        final cfg = wpnRaenge[r];
        expect(cfg.karten, karten[r], reason: 'R$r');
        expect(cfg.ablenkung, ablenkung[r], reason: 'R$r');
      }
      expect(wpnRaenge[0].ziele, [WpnMerkmal.art]);
      expect(wpnRaenge[1].ziele, [WpnMerkmal.art, WpnMerkmal.anzahl]);
      expect(wpnRaenge[1].anzahlWerte, [1, 2]);
      expect(wpnRaenge[2].ziele, [
        WpnMerkmal.art,
        WpnMerkmal.richtung,
        WpnMerkmal.anzahl,
      ]);
      expect(wpnRaenge[3].ziele, wpnRaenge[4].ziele);
      expect(wpnRaenge[3].ziele, [
        WpnMerkmal.art,
        WpnMerkmal.richtung,
        WpnMerkmal.anzahl,
        WpnMerkmal.groesse,
      ]);
      expect(wpnRaenge[5].ziele, [
        ...wpnRaenge[3].ziele,
        WpnMerkmal.oberbegriff,
      ]);
      expect(wpnRaenge[6].ziele, wpnRaenge[5].ziele);
      // Art: R0–R1 andere Gruppe, ab R2 gleiche Gruppe.
      expect(
        [for (final c in wpnRaenge) c.gleicheGruppe],
        [
          false, false, true, true, true, true, true, //
        ],
      );
    });
  });

  group('MG2-0-15 Generator: genau eine Karte ist allein anders', () {
    for (final r in _alleRaenge) {
      test('R$r: 1000 Aufgaben, eigener Löser findet nur die Zielkarte', () {
        final statistik = WpnStatistik();
        final rng = Random(100 + r);
        final aufgaben = <WpnAufgabe>[];
        while (aufgaben.length < 1000) {
          aufgaben.addAll(
            WasPasstNichtPuzzle.generate(r, rng, statistik: statistik).aufgaben,
          );
        }
        final l = aufgaben.take(1000).toList();
        for (final a in l) {
          expect(a.karten.length, wpnRaenge[r].karten);
          expect(wpnRaenge[r].ziele, contains(a.ziel));
          expect(a.ablenkung.length, wpnRaenge[r].ablenkung);
          expect(_pruefeEigen(a), isEmpty, reason: '${a.karten}');
          // Die Bibliothek sieht es genauso.
          expect(wpnAufgabeProbleme(a), isEmpty);
        }
        expect(statistik.keineGefunden, 0);
        expect(
          statistik.ziele.values.reduce((x, y) => x + y),
          statistik.aufgaben,
        );
        // Zuverlässig: Im Mittel reichen wenige Versuche je Aufgabe.
        final proAufgabe = statistik.versuche / statistik.aufgaben;
        // ignore: avoid_print
        print(
          'R$r Versuche je Aufgabe: ${proAufgabe.toStringAsFixed(2)} '
          '(verworfen ${statistik.verworfen}, meiste ${statistik.meisteVersuche})',
        );
        expect(proAufgabe, lessThan(25));
        expect(statistik.meisteVersuche, lessThan(wpnMaxVersuche));
      });
    }

    test('gleicher Zufallsstart → gleiche Aufgabe, anderer → meist andere', () {
      for (final r in _alleRaenge) {
        final a = WasPasstNichtPuzzle.generate(r, Random(7));
        final b = WasPasstNichtPuzzle.generate(r, Random(7));
        for (var i = 0; i < wpnAufgabenJeRaetsel; i++) {
          expect(a.aufgaben[i].karten, b.aufgaben[i].karten, reason: 'R$r/$i');
          expect(a.aufgaben[i].zielIndex, b.aufgaben[i].zielIndex);
          expect(a.aufgaben[i].ziel, b.aufgaben[i].ziel);
        }
        var anders = 0;
        for (var s = 8; s < 18; s++) {
          final c = WasPasstNichtPuzzle.generate(r, Random(s));
          if (c.aufgaben[0].karten.toString() !=
              a.aufgaben[0].karten.toString()) {
            anders++;
          }
        }
        expect(anders, greaterThan(5), reason: 'R$r');
      }
    });

    test(
      'drei Aufgaben: Ziel-Merkmale möglichst verschieden, Art nicht doppelt',
      () {
        for (final r in _alleRaenge) {
          final rng = Random(500 + r);
          for (var i = 0; i < 200; i++) {
            final p = WasPasstNichtPuzzle.generate(r, rng);
            expect(p.aufgaben.length, 3);
            final ziele = {for (final a in p.aufgaben) a.ziel};
            expect(
              ziele.length,
              min(wpnRaenge[r].ziele.length, 3),
              reason: 'R$r',
            );
            final kerne = [for (final a in p.aufgaben) wpnKernBild(a)]
                .whereType<WpnBild>()
                .toList();
            expect(kerne.toSet().length, kerne.length, reason: 'R$r $kerne');
          }
        }
      },
    );

    test('Zielkarte steht an jeder Stelle', () {
      for (final r in _alleRaenge) {
        final plaetze = <int>{};
        for (final a in _tausend(r, 600 + r)) {
          plaetze.add(a.zielIndex);
        }
        expect(plaetze, {for (var i = 0; i < wpnRaenge[r].karten; i++) i});
      }
    });
  });

  group('Ziel-Merkmale und erste Zeile der Spec je Rang', () {
    test('R0: drei gleiche Dinge und eins aus einer anderen Gruppe', () {
      for (final a in _tausend(0, 1)) {
        expect(a.ziel, WpnMerkmal.art);
        final c = a.gemeinsam as WpnBild, o = a.abweichend as WpnBild;
        expect(c.gruppe, isNot(o.gruppe));
        for (var i = 0; i < 4; i++) {
          expect(a.karten[i], WpnKarte(i == a.zielIndex ? o : c));
        }
      }
    });

    test('R1: Anzahl nur 1 oder 2, Art aus anderer Gruppe', () {
      var anzahl = 0, art = 0;
      for (final a in _tausend(1, 2)) {
        if (a.ziel == WpnMerkmal.anzahl) {
          anzahl++;
          expect(<int>[a.gemeinsam as int, a.abweichend as int]..sort(), [
            1,
            2,
          ]);
          for (final k in a.karten) {
            expect(k.anzahl, anyOf(1, 2));
          }
        } else {
          art++;
          expect(a.ziel, WpnMerkmal.art);
          expect(
            (a.gemeinsam as WpnBild).gruppe,
            isNot((a.abweichend as WpnBild).gruppe),
          );
        }
      }
      expect(anzahl, greaterThan(100));
      expect(art, greaterThan(100));
    });

    test('ab R2: Art aus derselben Gruppe', () {
      for (final r in [2, 3, 4, 5, 6]) {
        var n = 0;
        for (final a in _tausend(r, 3 + r)) {
          if (a.ziel != WpnMerkmal.art) continue;
          n++;
          final c = a.gemeinsam as WpnBild, o = a.abweichend as WpnBild;
          expect(c.gruppe, o.gruppe, reason: 'R$r');
          expect(c, isNot(o));
        }
        expect(n, greaterThan(50), reason: 'R$r');
      }
    });

    test(
      'Richtung nur auf Richtung-Bildern, Anzahl nur auf Anzahl-Bildern',
      () {
        for (final r in _alleRaenge) {
          for (final a in _tausend(r, 40 + r)) {
            for (final k in a.karten) {
              if (k.richtung == WpnRichtung.gespiegelt) {
                expect(k.bild.richtungBild, isTrue, reason: '$k');
              }
              if (k.anzahl > 1) {
                expect(k.bild.anzahlBild, isTrue, reason: '$k');
              }
              expect(wpnPasstInKarte(k), isTrue);
            }
          }
        }
      },
    );
  });

  group('MG2-4-05 ohne Farbe', () {
    test(
      'Graustufen-Probe: dieselbe Lösung wie in Farbe, kein Ziel ist Farbe',
      () {
        for (final r in _alleRaenge) {
          for (final a in _tausend(r, 800 + r)) {
            final farbe = _alleinAnders(a.karten);
            final grau = _alleinAnders(a.karten, farbfrei: true);
            expect({for (final p in farbe) p.$2}, {a.zielIndex}, reason: 'R$r');
            expect(
              {for (final p in grau) p.$2},
              {a.zielIndex},
              reason: 'R$r grau',
            );
            // Die Zielkarte sieht auch ohne Farbe anders aus als jede andere.
            for (var i = 0; i < a.karten.length; i++) {
              if (i == a.zielIndex) continue;
              expect(
                wpnSehenGleichAus(
                  a.karten[a.zielIndex],
                  a.karten[i],
                  grau: true,
                ),
                isFalse,
              );
            }
            expect(a.ziel.name.contains('farb'), isFalse);
          }
        }
      },
    );
  });

  group('MG2-4-06 Ablenkung (R4 bis R6)', () {
    for (final r in [4, 5, 6]) {
      test(
        'R$r: ${r == 6 ? 'zwei' : 'ein'} Merkmal(e) wechseln, jeder Wert auf '
        'mindestens zwei Karten, keine andere Karte allein anders',
        () {
          var mitAblenkung = 0;
          for (final a in _tausend(r, 900 + r)) {
            expect(a.ablenkung.length, r == 6 ? 2 : 1);
            expect(a.ablenkung.toSet().length, a.ablenkung.length);
            expect(a.ablenkung, isNot(contains(a.ziel)));
            expect(a.ablenkung, isNot(contains(WpnMerkmal.oberbegriff)));
            mitAblenkung++;
            for (final m in a.ablenkung) {
              final z = <Object, int>{};
              for (final k in a.karten) {
                z.update(k.wert(m), (c) => c + 1, ifAbsent: () => 1);
              }
              expect(
                z.length,
                greaterThanOrEqualTo(2),
                reason: '${m.name} wechselt',
              );
              for (final e in z.entries) {
                expect(
                  e.value,
                  greaterThanOrEqualTo(2),
                  reason: '${m.name} ${e.key}',
                );
              }
            }
            // Was nicht wechseln soll, wechselt nicht.
            final wechselt = {a.ziel, ...a.ablenkung};
            final m = _merkmale(a.karten);
            for (final name in ['art', 'richtung', 'anzahl', 'groesse']) {
              final soll =
                  wechselt.any((x) => x.name == name) ||
                  (name == 'art' && a.ziel == WpnMerkmal.oberbegriff);
              expect(
                m[name]!.toSet().length > 1,
                soll,
                reason: '$name ${a.ziel}',
              );
            }
          }
          expect(mitAblenkung, 1000);
        },
      );
    }

    test('R0 bis R3: keine Ablenkung, nur das Ziel-Merkmal wechselt', () {
      for (final r in [0, 1, 2, 3]) {
        for (final a in _tausend(r, 950 + r)) {
          expect(a.ablenkung, isEmpty);
          final m = _merkmale(a.karten);
          for (final name in ['art', 'richtung', 'anzahl', 'groesse']) {
            expect(
              m[name]!.toSet().length > 1,
              name == a.ziel.name,
              reason: 'R$r $name',
            );
          }
        }
      }
    });

    test('alle Ablenk-Merkmale kommen vor', () {
      for (final r in [4, 5, 6]) {
        final gesehen = <WpnMerkmal>{};
        for (final a in _tausend(r, 970 + r)) {
          gesehen.addAll(a.ablenkung);
        }
        expect(gesehen.contains(WpnMerkmal.richtung), isTrue, reason: 'R$r');
        expect(gesehen.contains(WpnMerkmal.anzahl), isTrue, reason: 'R$r');
        expect(gesehen.contains(WpnMerkmal.groesse), isTrue, reason: 'R$r');
        expect(gesehen.contains(WpnMerkmal.art), isTrue, reason: 'R$r');
      }
    });
  });

  group('MG2-4-09 Oberbegriff (R5, R6)', () {
    test('nie Teddy oder Roboter; Spielzeug einziges Nicht-Tier; Tiere alle verschieden', () {
      for (final r in [5, 6]) {
        var n = 0;
        for (final a in _tausend(r, 1100 + r)) {
          for (final k in a.karten) {
            expect(k.bild.name, isNot(anyOf('teddy', 'roboter')));
          }
          if (a.ziel != WpnMerkmal.oberbegriff) continue;
          n++;
          final nichtTiere = [
            for (final k in a.karten)
              if (k.bild.gruppe != WpnGruppe.tiere) k,
          ];
          expect(nichtTiere.length, 1);
          expect(nichtTiere.single.bild.gruppe, WpnGruppe.spielsachen);
          expect(nichtTiere.single, a.zielKarte);
          final tiere = [
            for (final k in a.karten)
              if (k.bild.gruppe == WpnGruppe.tiere) k.bild,
          ];
          expect(tiere.length, 5);
          expect(tiere.toSet().length, 5);
        }
        expect(n, greaterThan(100), reason: 'R$r');
      }
    });

    test('vor R5 gibt es keinen Oberbegriff als Ziel', () {
      for (final r in [0, 1, 2, 3, 4]) {
        for (final a in _tausend(r, 1200 + r)) {
          expect(a.ziel, isNot(WpnMerkmal.oberbegriff));
        }
      }
    });
  });

  group('Verteilung der Ziel-Merkmale (je Rang, 1000 Aufgaben)', () {
    test('jedes erlaubte Merkmal kommt vor, kein anderes', () {
      final zeilen = <String>[];
      for (final r in _alleRaenge) {
        final v = _verteilung(_tausend(r, 1300 + r));
        expect(v.values.reduce((a, b) => a + b), 1000);
        for (final m in WpnMerkmal.values) {
          if (wpnRaenge[r].ziele.contains(m)) {
            expect(v[m], greaterThan(50), reason: 'R$r ${m.name}');
          } else {
            expect(v[m], 0, reason: 'R$r ${m.name}');
          }
        }
        zeilen.add(
          'R$r | ${[for (final m in WpnMerkmal.values) '${m.name} ${v[m]}'].join(' | ')}',
        );
      }
      // ignore: avoid_print
      print(zeilen.join('\n'));
    });
  });

  group('Gegenversuche: Regel aus → Test rot', () {
    int rote(WpnRegeln regeln, List<int> raenge) {
      var rot = 0;
      for (final r in raenge) {
        for (final a in _tausend(r, 2000 + r, regeln: regeln)) {
          if (_pruefeEigen(a).isNotEmpty) rot++;
        }
      }
      return rot;
    }

    int roteLib(WpnRegeln regeln, List<int> raenge) {
      var rot = 0;
      for (final r in raenge) {
        for (final a in _tausend(r, 2100 + r, regeln: regeln)) {
          if (wpnAufgabeProbleme(a).isNotEmpty) rot++;
        }
      }
      return rot;
    }

    test('alle Regeln an: null rote (Grundlinie)', () {
      expect(rote(WpnRegeln.alle, _alleRaenge), 0);
      expect(roteLib(WpnRegeln.alle, _alleRaenge), 0);
    });

    test('Regel 1 aus (zwei Karten anders im Ziel-Merkmal): MG2-0-15 rot', () {
      // Beim Oberbegriff ist „ein einziges Nicht-Tier“ dieselbe Aussage wie
      // Regel 4; dort sind beide Regeln aus.
      for (final r in _alleRaenge) {
        final regeln = WpnRegeln(
          zielEinheitlich: false,
          oberbegriffRein: r < 5,
        );
        final n = rote(regeln, [r]);
        // ignore: avoid_print
        print('Gegenversuch Regel 1 aus, R$r: $n von 1000 rot');
        expect(n, 1000, reason: 'R$r');
        expect(roteLib(regeln, [r]), 1000, reason: 'R$r (Bibliothek)');
      }
    });

    test('Regel 2 aus (Ablenk-Wert auch auf nur einer Karte): rot ab R4', () {
      const regeln = WpnRegeln(ablenkungMindestensZwei: false);
      for (final r in [4, 5, 6]) {
        final n = rote(regeln, [r]);
        // ignore: avoid_print
        print('Gegenversuch Regel 2 aus, R$r: $n von 1000 rot');
        expect(n, greaterThan(50), reason: 'R$r');
      }
      // Vor R4 gibt es keine Ablenkung, die Regel hat nichts zu tun.
      expect(rote(regeln, [0, 1, 2, 3]), 0);
      expect(roteLib(regeln, [4, 5, 6]), greaterThan(100));
    });

    test('Regel 3 aus (Richtung/Anzahl auch auf Bildern ohne sichtbaren Unterschied): rot', () {
      const regeln = WpnRegeln(sichtbarOhneFarbe: false);
      for (final r in [2, 3, 4, 5, 6]) {
        final n = rote(regeln, [r]);
        // ignore: avoid_print
        print('Gegenversuch Regel 3 aus, R$r: $n von 1000 rot');
        expect(n, greaterThan(5), reason: 'R$r');
      }
      expect(roteLib(regeln, [2, 3, 4, 5, 6]), greaterThan(100));
    });

    test('Regel 4 aus (doppelte Tiere): rot in R5, R6', () {
      const regeln = WpnRegeln(oberbegriffRein: false);
      for (final r in [5, 6]) {
        final n = rote(regeln, [r]);
        // ignore: avoid_print
        print('Gegenversuch Regel 4 aus, R$r: $n von 1000 rot');
        expect(n, greaterThan(50), reason: 'R$r');
      }
      expect(rote(regeln, [0, 1, 2, 3, 4]), 0);
      expect(roteLib(regeln, [5, 6]), greaterThan(100));
    });
  });

  group('wpnAufgabeProbleme erkennt Fehler von Hand gebauter Aufgaben', () {
    WpnAufgabe bau(
      List<WpnKarte> k,
      int ziel,
      WpnMerkmal m, [
      List<WpnMerkmal> ablenkung = const [],
    ]) => WpnAufgabe(
      karten: k,
      zielIndex: ziel,
      ziel: m,
      ablenkung: ablenkung,
      gemeinsam: 0,
      abweichend: 1,
    );
    const schaf = WpnKarte(WpnBild.schaf);
    const ball = WpnKarte(WpnBild.ball);

    test('gültig: drei Schafe, ein Ball', () {
      expect(
        wpnAufgabeProbleme(bau([schaf, schaf, ball, schaf], 2, WpnMerkmal.art)),
        isEmpty,
      );
    });

    test('Regel 1: zwei Bälle', () {
      expect(
        wpnAufgabeProbleme(bau([schaf, ball, ball, schaf], 1, WpnMerkmal.art)),
        isNotEmpty,
      );
    });

    test('falsche Zielkarte', () {
      expect(
        wpnAufgabeProbleme(bau([schaf, schaf, ball, schaf], 0, WpnMerkmal.art)),
        isNotEmpty,
      );
    });

    test('Regel 2: Ablenk-Wert nur einmal', () {
      const klein = WpnKarte(WpnBild.schaf, groesse: WpnGroesse.klein);
      final a = bau(
        [schaf, schaf, schaf, schaf, ball, klein],
        4,
        WpnMerkmal.art,
        [WpnMerkmal.groesse],
      );
      expect(wpnAufgabeProbleme(a), isNotEmpty);
      expect(
        wpnAufgabeProbleme(
          a,
          regeln: const WpnRegeln(ablenkungMindestensZwei: false),
        ),
        isEmpty,
      );
    });

    test('Regel 3: gespiegelter Ball sieht aus wie ein Ball', () {
      const spiegelBall = WpnKarte(
        WpnBild.ball,
        richtung: WpnRichtung.gespiegelt,
      );
      final a = bau([ball, ball, spiegelBall, ball], 2, WpnMerkmal.richtung);
      expect(wpnAufgabeProbleme(a), isNotEmpty);
      expect(
        wpnAufgabeProbleme(
          a,
          regeln: const WpnRegeln(sichtbarOhneFarbe: false),
        ),
        isEmpty,
      );
    });

    test('Regel 4: zwei Spielzeuge oder doppeltes Tier', () {
      const hase = WpnKarte(WpnBild.hase);
      const eule = WpnKarte(WpnBild.eule);
      const igel = WpnKarte(WpnBild.igel);
      const maus = WpnKarte(WpnBild.maus);
      const ente = WpnKarte(WpnBild.ente);
      const zug = WpnKarte(WpnBild.zug);
      expect(
        wpnAufgabeProbleme(
          bau([hase, eule, igel, maus, ente, ball], 5, WpnMerkmal.oberbegriff),
        ),
        isEmpty,
      );
      expect(
        wpnAufgabeProbleme(
          bau([hase, eule, igel, maus, zug, ball], 5, WpnMerkmal.oberbegriff),
        ),
        isNotEmpty,
      );
      expect(
        wpnAufgabeProbleme(
          bau([hase, hase, igel, maus, ente, ball], 5, WpnMerkmal.oberbegriff),
        ),
        isNotEmpty,
      );
    });
  });

  group('Spielzustand', () {
    WasPasstNichtPuzzle neu([int rang = 3, int seed = 1]) =>
        WasPasstNichtPuzzle.generate(rang, Random(seed));

    int falsche(WasPasstNichtPuzzle p) => [
      for (var i = 0; i < p.aufgabe.karten.length; i++)
        if (!p.aufgabe.istRichtig(i)) i,
    ].first;

    test('Anfang: Aufgabe 1 von 3, nichts getippt, nicht gelöst', () {
      final p = neu();
      expect(p.type, MinigameType.wasPasstNicht);
      expect(p.rang, 3);
      expect(p.aufgaben.length, 3);
      expect(p.aufgabeNr, 0);
      expect(p.fortschritt, 0);
      expect(p.mistakes, 0);
      expect(p.solved, isFalse);
      expect(p.aufgabeGeloest, isFalse);
      expect(p.canHint, isTrue);
      for (var i = 0; i < p.aufgabe.karten.length; i++) {
        expect(p.karte(i), WpnKartenZustand.offen);
        expect(p.kannTippen(i), isTrue);
      }
    });

    test('falsche Karte: Fehler, weggelegt, nicht mehr tippbar', () {
      final p = neu();
      final f = falsche(p);
      expect(p.tippe(f), WpnTipp.falsch);
      expect(p.karte(f), WpnKartenZustand.weggelegt);
      expect(p.kannTippen(f), isFalse);
      expect(p.mistakes, 1);
      expect(p.fehlerInAufgabe, 1);
      expect(p.tippe(f), WpnTipp.nichts);
      expect(p.mistakes, 1);
      expect(p.fortschritt, 0);
      expect(p.aufgabeGeloest, isFalse);
    });

    test(
      'richtige Karte: Aufgabe gelöst, Fortschritt 1, Rest nicht tippbar',
      () {
        final p = neu();
        final z = p.aufgabe.zielIndex;
        expect(p.tippe(z), WpnTipp.richtig);
        expect(p.karte(z), WpnKartenZustand.richtig);
        expect(p.aufgabeGeloest, isTrue);
        expect(p.fortschritt, 1);
        expect(p.mistakes, 0);
        expect(p.solved, isFalse);
        for (var i = 0; i < p.aufgabe.karten.length; i++) {
          expect(p.kannTippen(i), isFalse);
          if (i != z) expect(p.tippe(i), WpnTipp.nichts);
        }
        expect(p.mistakes, 0);
        expect(p.tippe(z), WpnTipp.nichts);
        expect(p.fortschritt, 1);
      },
    );

    test(
      'weiter: nächste Aufgabe, Karten wieder offen, Fehlerzähler bleibt',
      () {
        final p = neu();
        expect(p.weiter(), isFalse, reason: 'ungelöst');
        p.tippe(falsche(p));
        p.tippe(p.aufgabe.zielIndex);
        expect(p.weiter(), isTrue);
        expect(p.aufgabeNr, 1);
        expect(p.aufgabeGeloest, isFalse);
        expect(p.fehlerInAufgabe, 0);
        expect(p.mistakes, 1, reason: 'über alle 3 Aufgaben');
        for (var i = 0; i < p.aufgabe.karten.length; i++) {
          expect(p.karte(i), WpnKartenZustand.offen);
        }
        p.tippe(falsche(p));
        expect(p.mistakes, 2);
      },
    );

    test(
      'dritte Aufgabe gelöst → solved, Fortschritt 3, weiter tut nichts',
      () {
        final p = neu();
        for (var i = 0; i < 3; i++) {
          expect(p.solved, isFalse);
          expect(p.tippe(p.aufgabe.zielIndex), WpnTipp.richtig);
          expect(p.fortschritt, i + 1);
          if (i < 2) expect(p.weiter(), isTrue);
        }
        expect(p.solved, isTrue);
        expect(p.fortschritt, 3);
        expect(p.weiter(), isFalse);
        expect(p.aufgabeNr, 2);
        expect(p.mistakes, 0);
        expect(p.fehlerFuerRang, 0);
        expect(p.canHint, isFalse);
        expect(p.tippe(0), WpnTipp.nichts);
      },
    );

    test('alle Karten falsch antippbar bis auf die richtige', () {
      final p = neu(6);
      final z = p.aufgabe.zielIndex;
      var falschOk = 0;
      for (var i = 0; i < p.aufgabe.karten.length; i++) {
        if (i == z) continue;
        expect(p.tippe(i), WpnTipp.falsch);
        falschOk++;
      }
      expect(falschOk, 5);
      expect(p.mistakes, 5);
      expect(p.kannTippen(z), isTrue);
      expect(p.tippe(z), WpnTipp.richtig);
      expect(p.tippe(-1), WpnTipp.nichts);
      expect(p.tippe(99), WpnTipp.nichts);
    });

    test('Hilfe: löst das GANZE Rätsel, zählt 1 Fehler für den Rang', () {
      final p = neu();
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.solved, isTrue);
      expect(p.fortschritt, 3);
      expect(p.mitHilfe, isTrue);
      expect(p.mistakes, 0, reason: 'die Hilfe zählt nicht in mistakes …');
      expect(p.fehlerFuerRang, 1, reason: '… sondern 1 Fehler für den Rang');
      expect(p.aufgabeGeloest, isTrue);
      expect(p.karte(p.aufgabe.zielIndex), WpnKartenZustand.richtig);
      expect(p.canHint, isFalse);
      expect(p.loeseMitHilfe(), isFalse);
      expect(p.fehlerFuerRang, 1);
    });

    test('Hilfe in der 2. Aufgabe: zeigt deren Zielkarte, Rest entfällt', () {
      final p = neu();
      p.tippe(p.aufgabe.zielIndex);
      p.weiter();
      final f = falsche(p);
      p.tippe(f);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.aufgabeNr, 1);
      expect(p.karte(p.aufgabe.zielIndex), WpnKartenZustand.richtig);
      expect(p.karte(f), WpnKartenZustand.weggelegt);
      expect(p.solved, isTrue);
      expect(p.fortschritt, 3);
      expect(p.mistakes, 1);
      expect(p.fehlerFuerRang, 2);
      expect(p.weiter(), isFalse);
      expect(p.tippe(0), WpnTipp.nichts);
    });

    test('Hilfe nach gelöster Aufgabe (vor weiter) löst den Rest', () {
      final p = neu();
      p.tippe(p.aufgabe.zielIndex);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.fortschritt, 3);
      expect(p.solved, isTrue);
    });

    test('createPuzzle liefert Was passt nicht? für jeden Rang', () {
      for (var r = 0; r < 7; r++) {
        final p = createPuzzle(MinigameType.wasPasstNicht, r, Random(r));
        expect(p, isA<WasPasstNichtPuzzle>());
        expect(p.type, MinigameType.wasPasstNicht);
        expect(p.rang, r);
      }
      expect(
        createPuzzle(MinigameType.wasPasstNicht, 99, Random(1)).rang,
        6,
        reason: 'Rang wird begrenzt',
      );
    });
  });
}
