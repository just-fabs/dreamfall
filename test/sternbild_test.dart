import 'dart:math';

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/ui/minigames/sternbild_zeichnen.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sternbild, Logik (ux-spec 10.3, 10.5; MG2-0-15, MG2-3-01 bis -10).
///
/// Die Prüfungen am fertigen Rätsel rechnen die Regeln hier unabhängig vom
/// Code nach (eigene Zählung, Linien durch Abtasten statt durch Schnitt),
/// damit ein Fehler in `sternbildAufgabeProbleme` nicht beide Seiten gleich
/// verfälscht.
///
/// Nicht ohne Oberfläche prüfbar (für Schritt 4): MG2-3-05 (Bild, Schilder
/// blenden aus, `solved`-Ton), MG2-3-12 (Zeichenreihenfolge Schild über
/// Linie), MG2-3-13 („Animationen entfernen“), MG2-3-11 (Gerät). Die
/// Logik-Hälfte dieser Punkte steht hier.

const _namen = [
  'kreisel',
  'drachen',
  'fisch',
  'haus',
  'partyhut',
  'mond',
  'pilz',
  'ente',
  'schaf',
  'schafGross',
  'sternKumpel',
  'hase',
];
const _punktzahl = [4, 4, 4, 5, 5, 6, 6, 8, 8, 10, 10, 10];

/// Ein Rätsel in der Reihenfolge der Lösung durchtippen.
void _loese(SternbildPuzzle p) {
  for (var i = 0; i < p.aufgabe.anzahl; i++) {
    p.tippe(i);
  }
}

SternbildAufgabe _bau({
  SternbildVorlage v = SternbildVorlage.kreisel,
  SternbildRegel regel = SternbildRegel.wuerfel,
  List<int>? zahlen,
  bool spiegeln = false,
  int dx = 0,
  int dy = 0,
  bool ring = true,
}) => SternbildAufgabe(
  vorlage: v,
  gespiegelt: spiegeln,
  dx: dx,
  dy: dy,
  regel: regel,
  beschriftungen: zahlen ?? [for (var i = 1; i <= v.sterne; i++) i],
  startRing: ring,
);

/// Eigene Rechnung, unabhängig vom Code unter Test.
List<String> _pruefe(SternbildAufgabe a, int rang) {
  final p = <String>[];
  final n = a.anzahl;
  const sollSterne = [4, 5, 6, 8, 10, 8, 10];
  if (n != sollSterne[rang]) p.add('Sterne $n');
  // Regel 1
  if (a.beschriftungen.toSet().length != n) p.add('Regel 1');
  // Regel 2: jeder Schritt wie die Rangregel
  final z = a.beschriftungen;
  final ok = switch (rang) {
    0 ||
    1 ||
    2 ||
    3 ||
    4 => [for (var i = 0; i < n; i++) z[i] == i + 1].every((b) => b),
    5 => [for (var i = 0; i < n; i++) z[i] == 2 * (i + 1)].every((b) => b),
    _ =>
      [for (var i = 0; i < n; i++) z[i] == n - i].every((b) => b) ||
          (List.generate(n - 1, (i) => z[i + 1] > z[i]).every((b) => b) &&
              z.last <= 20 &&
              z.first >= 1 &&
              z.last - z.first > n - 1),
  };
  if (!ok) p.add('Regel 2 $z');
  // Abstand und Rand
  for (var i = 0; i < n; i++) {
    final s = a.sterne[i];
    if (s.x < 12 + 10 || s.x > 116 - 10 || s.y < 56 + 10 || s.y > 214 - 10) {
      p.add('Rand $i');
    }
    for (var j = i + 1; j < n; j++) {
      final t = a.sterne[j];
      if (sqrt(pow(s.x - t.x, 2) + pow(s.y - t.y, 2)) < 24) {
        p.add('Abstand $i-$j');
      }
    }
  }
  // Regel 3: Linien abtasten (Trefferfläche = x ± 11, y −6 … +20 um jeden
  // Stern, außer den beiden Enden der Linie).
  final linien = [
    for (var i = 0; i + 1 < n; i++) (i, i + 1),
    if (a.vorlage.geschlossen) (n - 1, 0),
  ];
  for (final (i, j) in linien) {
    for (var m = 0; m < n; m++) {
      if (m == i || m == j) continue;
      final c = a.sterne[m];
      for (var k = 0; k <= 2000; k++) {
        final t = k / 2000;
        final x = a.sterne[i].x + (a.sterne[j].x - a.sterne[i].x) * t;
        final y = a.sterne[i].y + (a.sterne[j].y - a.sterne[i].y) * t;
        if ((x - c.x).abs() <= 11 && y >= c.y - 6 && y <= c.y + 20) {
          p.add('Regel 3: Linie $i-$j durch $m');
          break;
        }
      }
    }
  }
  // Regel 4: Schilder (eigene Maße: Würfel 12 × 12, Zahl 9 × 9 / 13 × 9,
  // 2 px unter dem Stern, ganz im Himmel 12–116 × 56–214).
  List<double> schild(int i) {
    final w = a.beschriftungen[i];
    final breit = rang <= 1 ? 12.0 : (w >= 10 ? 13.0 : 9.0);
    final hoch = rang <= 1 ? 12.0 : 9.0;
    final x = a.sterne[i].x.toDouble();
    final y = a.sterne[i].y + 6.0 + 2.0;
    return [x - breit / 2, y, x + breit / 2, y + hoch];
  }

  bool ueber(List<double> r, List<double> s) =>
      r[0] < s[2] && s[0] < r[2] && r[1] < s[3] && s[1] < r[3];
  for (var i = 0; i < n; i++) {
    final r = schild(i);
    if (r[0] < 12 || r[2] > 116 || r[1] < 56 || r[3] > 214) {
      p.add('Regel 4: Schild $i außerhalb');
    }
    for (var m = 0; m < n; m++) {
      final c = a.sterne[m];
      if (ueber(r, [c.x - 6.0, c.y - 6.0, c.x + 6.0, c.y + 6.0])) {
        p.add('Regel 4: Schild $i × Stern $m');
      }
      if (m > i && ueber(r, schild(m))) p.add('Regel 4: Schild $i × Schild $m');
    }
  }
  return p;
}

/// Kleinster Abstand (Bühnen-Pixel) zwischen der Mitte einer Verbindungslinie
/// und einem deckenden Pixel des gezeichneten Lösungsbildes: Jedes deckende
/// Pixel des Sprites (ganzzahlig vergrößert, bei Spiegelung wie
/// `zeichneSternbild` gedreht) ist ein Quadrat; 0 heißt: Die Linie läuft
/// durch das Bild. Eigene Rechnung (Strecke gegen Rechteck), unabhängig von
/// `SternRechteck`. (S1: Das Bild darf keine Linie überdecken, RN2-07.)
double _bildLinienAbstand(SternbildAufgabe a) {
  final (ex, ey) = sternbildBildEcke(a);
  final sp = a.bild.sprite;
  final f = a.bildFaktor.toDouble();
  var kleinster = double.infinity;
  for (var y = 0; y < sp.rows.length; y++) {
    for (var x = 0; x < sp.rows[y].length; x++) {
      if (!sp.pal.containsKey(sp.rows[y][x])) continue;
      final sx = a.gespiegelt ? sp.width - 1 - x : x;
      final l = ex + sx * f, o = ey + y * f;
      for (final (i, j) in a.linien) {
        final p = a.sterne[i], q = a.sterne[j];
        kleinster = min(
          kleinster,
          _streckeZuRechteck(
            p.x + 0.0,
            p.y + 0.0,
            q.x + 0.0,
            q.y + 0.0,
            l,
            o,
            l + f,
            o + f,
          ),
        );
      }
    }
  }
  return kleinster;
}

/// Kleinster Abstand (Bühnen-Pixel, Lücke zwischen den Rechtecken) zwischen
/// einem deckenden Pixel des gezeichneten Lösungsbildes und der Fläche eines
/// Sterns (12 × 12 um die Sternmitte). 0 heißt: berührt oder überdeckt.
double _bildSternAbstand(SternbildAufgabe a) {
  final (ex, ey) = sternbildBildEcke(a);
  final sp = a.bild.sprite;
  final f = a.bildFaktor.toDouble();
  var kleinster = double.infinity;
  for (var y = 0; y < sp.rows.length; y++) {
    for (var x = 0; x < sp.rows[y].length; x++) {
      if (!sp.pal.containsKey(sp.rows[y][x])) continue;
      final sx = a.gespiegelt ? sp.width - 1 - x : x;
      final l = ex + sx * f, o = ey + y * f;
      for (final s in a.sterne) {
        final lx = max(max(s.x - 6 - (l + f), l - (s.x + 6)), 0.0);
        final ly = max(max(s.y - 6 - (o + f), o - (s.y + 6)), 0.0);
        kleinster = min(kleinster, sqrt(lx * lx + ly * ly));
      }
    }
  }
  return kleinster;
}

/// Abstand der Strecke (ax,ay)–(bx,by) vom Rechteck; 0, wenn sie sich
/// berühren oder schneiden.
double _streckeZuRechteck(
  double ax,
  double ay,
  double bx,
  double by,
  double l,
  double o,
  double r,
  double u,
) {
  // Schneidet die Strecke das Rechteck? (Liang-Barsky)
  var t0 = 0.0, t1 = 1.0, schneidet = true;
  final dx = bx - ax, dy = by - ay;
  final p = [-dx, dx, -dy, dy];
  final q = [ax - l, r - ax, ay - o, u - ay];
  for (var i = 0; i < 4 && schneidet; i++) {
    if (p[i] == 0) {
      if (q[i] < 0) schneidet = false;
    } else {
      final t = q[i] / p[i];
      if (p[i] < 0) {
        if (t > t1) schneidet = false;
        t0 = max(t0, t);
      } else {
        if (t < t0) schneidet = false;
        t1 = min(t1, t);
      }
    }
  }
  if (schneidet && t0 <= t1) return 0;
  double zumRechteck(double px, double py) {
    final ddx = max(max(l - px, px - r), 0.0);
    final ddy = max(max(o - py, py - u), 0.0);
    return sqrt(ddx * ddx + ddy * ddy);
  }

  double zurStrecke(double px, double py) {
    final len = dx * dx + dy * dy;
    final t = len == 0
        ? 0.0
        : (((px - ax) * dx + (py - ay) * dy) / len).clamp(0.0, 1.0);
    return sqrt(pow(ax + dx * t - px, 2) + pow(ay + dy * t - py, 2));
  }

  return [
    zumRechteck(ax, ay),
    zumRechteck(bx, by),
    zurStrecke(l, o),
    zurStrecke(r, o),
    zurStrecke(l, u),
    zurStrecke(r, u),
  ].reduce(min);
}

void main() {
  group('Lösungsbild und Linien (S1, RN2-07)', () {
    // Alle 12 Vorlagen ohne Ausnahme: Das Lösungsbild liegt über den Linien
    // und darf keine überdecken. Gemessen wird der Abstand von der
    // Linienmitte zum nächsten deckenden Bildpixel (nicht nur, ob eine Linie
    // berührt wird), gefordert ist [sternbildBildMindestabstand].
    for (final v in SternbildVorlage.values) {
      test('${v.name}: Lösungsbild hält ≥ $sternbildBildMindestabstand px '
          'Abstand zu jeder Linie, auch gespiegelt', () {
        for (final gespiegelt in [false, true]) {
          final a = _bau(
            v: v,
            spiegeln: gespiegelt,
            regel: SternbildRegel.aufsteigend,
          );
          expect(
            _bildLinienAbstand(a),
            greaterThanOrEqualTo(sternbildBildMindestabstand),
            reason: '${v.name} gespiegelt=$gespiegelt',
          );
        }
      });
    }

    // Alle 12 Vorlagen ohne Ausnahme: Das Lösungsbild hält Abstand zu jedem
    // Stern (Sternfläche 12 × 12), sonst stößt es an einen Stern (S2).
    for (final v in SternbildVorlage.values) {
      test('${v.name}: Lösungsbild hält ≥ $sternbildBildSternAbstand px '
          'Abstand zu jedem Stern, auch gespiegelt', () {
        for (final gespiegelt in [false, true]) {
          final a = _bau(
            v: v,
            spiegeln: gespiegelt,
            regel: SternbildRegel.aufsteigend,
          );
          expect(
            _bildSternAbstand(a),
            greaterThanOrEqualTo(sternbildBildSternAbstand),
            reason: '${v.name} gespiegelt=$gespiegelt',
          );
        }
      });
    }

    test('Kreisel ist die Raute aus dem freigegebenen Mockup', () {
      expect(SternbildVorlage.kreisel.punkte, [
        (0, -44),
        (32, 0),
        (0, 44),
        (-32, 0),
      ]);
    });
  });

  group('12 Vorlagen (ux-spec 10.3 „Bilder“, MG2-3-10)', () {
    test('genau 12, Namen und Punktzahlen wie in der Spec', () {
      expect(SternbildVorlage.values.map((v) => v.name), _namen);
      expect(SternbildVorlage.values.map((v) => v.punkte.length), _punktzahl);
      expect(SternbildVorlage.values.map((v) => v.sterne), _punktzahl);
    });

    for (final v in SternbildVorlage.values) {
      test('${v.name}: Punkte gültig (keine doppelten, ≥ 24 px, im Raster '
          'samt Spiegeln und ±6 px)', () {
        final pts = v.punkte;
        expect(pts.toSet().length, pts.length, reason: 'doppelte Punkte');
        for (var i = 0; i < pts.length; i++) {
          for (var j = i + 1; j < pts.length; j++) {
            final d = sqrt(
              pow(pts[i].$1 - pts[j].$1, 2) + pow(pts[i].$2 - pts[j].$2, 2),
            );
            expect(d, greaterThanOrEqualTo(24), reason: 'Punkt $i und $j');
          }
        }
        // Im Raster: in jeder Lage (gespiegelt oder nicht, bis ±6 px) liegt
        // jeder Stern ≥ 10 px vom Himmelsrand, Schild und Würfel darunter
        // ganz im Himmel (Rand 2 px, Schild bis y + 20).
        for (final (px, py) in pts) {
          for (final sx in [px, -px]) {
            for (final s in [-6, 6]) {
              final x = 64 + sx + s;
              final y = 135 + py + s;
              expect(x, inInclusiveRange(12 + 10, 116 - 10), reason: '$px,$py');
              expect(y, inInclusiveRange(56 + 10, 214 - 10), reason: '$px,$py');
              // Würfelschild (≤ 5 Sterne) 12 hoch, Zahlenschild 9 hoch.
              final schildUnten = y + 8 + (v.sterne <= 5 ? 12 : 9);
              expect(
                schildUnten,
                lessThanOrEqualTo(214 - 2),
                reason: '$px,$py',
              );
            }
          }
        }
      });
    }

    test(
      'nur der Mond ist offen (10.3 „Gewinnen“), alle anderen geschlossen',
      () {
        for (final v in SternbildVorlage.values) {
          expect(v.geschlossen, v != SternbildVorlage.mond, reason: v.name);
        }
      },
    );

    test('Bilder: Standardfaktor 4 oder 5, passen damit in den Himmel; Schaf und Schaf groß '
        'zeigen dasselbe Bild', () {
      expect(SternbildBild.values.length, 11);
      for (final b in SternbildBild.values) {
        expect(b.faktor, anyOf(4, 5), reason: b.name);
        expect(b.breiteBeiFaktor, lessThanOrEqualTo(100), reason: b.name);
        expect(b.hoeheBeiFaktor, lessThanOrEqualTo(150), reason: b.name);
      }
      expect(SternbildVorlage.schaf.bild, SternbildVorlage.schafGross.bild);
      expect(SternbildBild.schaf.label, 'Schaf');
    });

    test('Lösungsbild je Vorlage: Faktor 2 bis 5, '
        'Versatz x höchstens 9, y höchstens 14 px', () {
      for (final v in SternbildVorlage.values) {
        final f = v.bildFaktor ?? v.bild.faktor;
        expect(f, anyOf(2, 3, 4, 5), reason: v.name);
        expect(v.bildVersatz.$1.abs(), lessThanOrEqualTo(9), reason: v.name);
        expect(v.bildVersatz.$2.abs(), lessThanOrEqualTo(14), reason: v.name);
      }
    });
  });

  group('Rang-Tabelle (ux-spec 10.5)', () {
    test('Sterne, Start-Ring und Vorlagen je Rang', () {
      expect(sternbildRaenge.length, 7);
      expect(
        [for (final c in sternbildRaenge) c.sterne],
        [4, 5, 6, 8, 10, 8, 10],
      );
      expect(
        [for (final c in sternbildRaenge) c.startRing],
        [true, true, true, true, true, false, false],
      );
      expect(
        [
          for (final c in sternbildRaenge) [for (final v in c.vorlagen) v.name],
        ],
        [
          ['kreisel', 'drachen', 'fisch'],
          ['haus', 'partyhut'],
          ['mond', 'pilz'],
          ['ente', 'schaf'],
          ['schafGross', 'sternKumpel', 'hase'],
          ['ente', 'schaf'],
          ['schafGross', 'sternKumpel', 'hase'],
        ],
      );
      // Jede Vorlage hat so viele Punkte wie ihr Rang Sterne.
      for (final c in sternbildRaenge) {
        for (final v in c.vorlagen) {
          expect(v.sterne, c.sterne, reason: v.name);
        }
      }
      // Alle 12 Vorlagen kommen irgendwo vor.
      expect({for (final c in sternbildRaenge) ...c.vorlagen}.length, 12);
    });

    test(
      'Startrang je Alter 4–9 = R0–R5 (MG2-0-04), Rätsel hat dessen Sterne',
      () {
        const sterne = {4: 4, 5: 5, 6: 6, 7: 8, 8: 10, 9: 8};
        for (var alter = 4; alter <= 9; alter++) {
          final r = startRang(MinigameType.sternbild, alter);
          expect(r, alter - 4, reason: 'Alter $alter');
          final p = createPuzzle(MinigameType.sternbild, r, Random(alter));
          expect(p, isA<SternbildPuzzle>());
          expect((p as SternbildPuzzle).aufgabe.anzahl, sterne[alter]);
        }
      },
    );

    test('Rang außerhalb 0–6 wird begrenzt', () {
      expect(SternbildPuzzle.generate(-3, Random(1)).rang, 0);
      expect(SternbildPuzzle.generate(99, Random(1)).rang, 6);
    });

    test('MG2-3-01: R0 = 4 Sterne, Würfelschilder 1–4, Start-Ring', () {
      for (var seed = 0; seed < 50; seed++) {
        final a = SternbildPuzzle.generate(0, Random(seed)).aufgabe;
        expect(a.anzahl, 4);
        expect(a.schildArt, SchildArt.wuerfel);
        expect(a.beschriftungen, [1, 2, 3, 4]);
        expect(a.startRing, isTrue);
      }
    });

    test('R1: Würfelschilder 1–5; die Würfelbilder gibt es nur bis 5', () {
      for (var seed = 0; seed < 50; seed++) {
        final a = SternbildPuzzle.generate(1, Random(seed)).aufgabe;
        expect(a.schildArt, SchildArt.wuerfel);
        expect(a.beschriftungen, [1, 2, 3, 4, 5]);
      }
      for (var r = 2; r < 7; r++) {
        final a = SternbildPuzzle.generate(r, Random(r)).aufgabe;
        expect(a.schildArt, SchildArt.zahl, reason: 'R$r');
      }
    });

    test('MG2-3-06: R2 = Zahlen 1–6 statt Punkten, Ring', () {
      final a = SternbildPuzzle.generate(2, Random(3)).aufgabe;
      expect(a.schildArt, SchildArt.zahl);
      expect(a.beschriftungen, [1, 2, 3, 4, 5, 6]);
      expect(a.startRing, isTrue);
    });

    test('R3 und R4: Zahlen 1–8 und 1–10, Ring', () {
      expect(SternbildPuzzle.generate(3, Random(1)).aufgabe.beschriftungen, [
        1, 2, 3, 4, 5, 6, 7, 8, //
      ]);
      final a = SternbildPuzzle.generate(4, Random(1)).aufgabe;
      expect(a.beschriftungen, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      expect(a.startRing, isTrue);
    });

    test('MG2-3-07: R5 = 8 Sterne mit 2, 4, …, 16, ohne Start-Ring', () {
      for (var seed = 0; seed < 50; seed++) {
        final a = SternbildPuzzle.generate(5, Random(seed)).aufgabe;
        expect(a.anzahl, 8);
        expect(a.beschriftungen, [2, 4, 6, 8, 10, 12, 14, 16]);
        expect(a.startRing, isFalse);
      }
    });

    test('MG2-3-08: R6 = 10 Sterne, rückwärts 10 … 1 oder aufsteigend mit '
        'Lücken bis 20; beides kommt vor, kein Start-Ring', () {
      var rueck = 0;
      var luecke = 0;
      for (var seed = 0; seed < 300; seed++) {
        final a = SternbildPuzzle.generate(6, Random(seed)).aufgabe;
        expect(a.anzahl, 10);
        expect(a.startRing, isFalse);
        final z = a.beschriftungen;
        if (a.regel == SternbildRegel.rueckwaerts) {
          expect(z, [10, 9, 8, 7, 6, 5, 4, 3, 2, 1]);
          rueck++;
        } else {
          expect(a.regel, SternbildRegel.luecken);
          for (var i = 1; i < z.length; i++) {
            expect(z[i], greaterThan(z[i - 1]));
          }
          expect(z.first, greaterThanOrEqualTo(1));
          expect(z.last, lessThanOrEqualTo(20));
          expect(
            z.last - z.first,
            greaterThan(9),
            reason:
                'mindestens eine '
                'Lücke: $z',
          );
          luecke++;
        }
      }
      expect(rueck, greaterThan(50));
      expect(luecke, greaterThan(50));
    });

    test('Lücken: eine Ziehung ohne Lücke (1 … 10) wird verworfen und neu '
        'gezogen', () {
      // Zufall, der beim ersten Mischen nichts ändert (also 1 … 10 zieht) und
      // danach echt würfelt.
      final rng = _ErsteZiehungOhneMischen(Random(5));
      final z = sternbildBeschriftung(SternbildRegel.luecken, 10, rng);
      expect(
        rng.aufrufe,
        greaterThan(19),
        reason:
            'die erste Ziehung 1–10 '
            'hätte verworfen werden müssen',
      );
      expect(z.last - z.first, greaterThan(9), reason: '$z');
      expect(sternbildReihenfolgeStimmt(SternbildRegel.luecken, z), isTrue);
    });

    test('Beschriftung: Zählregeln einzeln', () {
      final rng = Random(1);
      expect(sternbildBeschriftung(SternbildRegel.wuerfel, 5, rng), [
        1, 2, 3, 4, 5, //
      ]);
      expect(sternbildBeschriftung(SternbildRegel.zweierschritte, 4, rng), [
        2, 4, 6, 8, //
      ]);
      expect(sternbildBeschriftung(SternbildRegel.rueckwaerts, 3, rng), [
        3, 2, 1, //
      ]);
      expect(
        sternbildReihenfolgeStimmt(SternbildRegel.luecken, [1, 2, 3]),
        isFalse,
        reason: 'ohne Lücke',
      );
      expect(
        sternbildReihenfolgeStimmt(SternbildRegel.luecken, [1, 3, 4]),
        isTrue,
      );
      expect(
        sternbildReihenfolgeStimmt(SternbildRegel.luecken, [1, 3, 21]),
        isFalse,
        reason: 'über 20',
      );
    });
  });

  group('Regeln (10.3 „Lösbarkeit und Eindeutigkeit“), MG2-0-15, MG2-3-10', () {
    for (var rang = 0; rang < 7; rang++) {
      test('R$rang: 1000 Aufgaben, alle regelgerecht (Regeln 1–4, Abstand, '
          'Rand), keine verworfen', () {
        final st = SternbildStatistik();
        for (var seed = 0; seed < 1000; seed++) {
          final p = createPuzzle(
            MinigameType.sternbild,
            rang,
            Random(seed),
          ) as SternbildPuzzle;
          final a = p.aufgabe;
          expect(_pruefe(a, rang), isEmpty, reason: 'R$rang seed $seed\n$a');
          expect(sternbildAufgabeProbleme(a, rang), isEmpty);
          SternbildPuzzle.generate(rang, Random(seed), statistik: st);
        }
        // Alle Vorlagen passen in jede Lage: es wird nie etwas verworfen.
        expect(st.verworfen, 0);
        expect(st.meisteVersuche, 1);
      });
    }

    test('alle Vorlagen kommen vor, gespiegelt wie ungespiegelt, die '
        'Verschiebung geht von −6 bis +6', () {
      final gesehen = <String>{};
      var spiegel = 0;
      var minDx = 0;
      var maxDx = 0;
      var minDy = 0;
      var maxDy = 0;
      for (var rang = 0; rang < 7; rang++) {
        for (var seed = 0; seed < 400; seed++) {
          final a = SternbildPuzzle.generate(rang, Random(seed)).aufgabe;
          gesehen.add(a.vorlage.name);
          if (a.gespiegelt) spiegel++;
          minDx = min(minDx, a.dx);
          maxDx = max(maxDx, a.dx);
          minDy = min(minDy, a.dy);
          maxDy = max(maxDy, a.dy);
        }
      }
      expect(gesehen, _namen.toSet());
      expect(spiegel, inInclusiveRange(1200, 1600)); // etwa die Hälfte von 2800
      expect([minDx, maxDx, minDy, maxDy], [-6, 6, -6, 6]);
    });

    test('Spiegeln macht links ↔ rechts, Verschiebung addiert sich zur '
        'Himmelsmitte (64, 135)', () {
      final a = _bau(dx: 3, dy: -2);
      final b = _bau(spiegeln: true, dx: 3, dy: -2);
      for (var i = 0; i < 4; i++) {
        final (px, py) = SternbildVorlage.kreisel.punkte[i];
        expect((a.sterne[i].x, a.sterne[i].y), (64 + px + 3, 135 + py - 2));
        expect((b.sterne[i].x, b.sterne[i].y), (64 - px + 3, 135 + py - 2));
      }
    });

    test('Der Prüfer erkennt Verstöße (von Hand gebaute Aufgaben)', () {
      // Eine gute Aufgabe zuerst.
      expect(sternbildAufgabeProbleme(_bau(), 0), isEmpty);
      // Regel 1: gleiche Zahl zweimal.
      expect(
        sternbildAufgabeProbleme(_bau(zahlen: [1, 2, 2, 4]), 0),
        contains(startsWith('Regel 1')),
      );
      // Regel 2: Reihenfolge verdreht.
      expect(
        sternbildAufgabeProbleme(_bau(zahlen: [1, 3, 2, 4]), 0),
        contains(startsWith('Regel 2')),
      );
      expect(
        sternbildAufgabeProbleme(
          _bau(
            v: SternbildVorlage.ente,
            regel: SternbildRegel.rueckwaerts,
            zahlen: [1, 2, 3, 4, 5, 6, 7, 8],
          ),
          6,
        ),
        contains(startsWith('Regel 2')),
      );
      // Regel 3: ein Stern mitten auf der Linie eines anderen Paares: die
      // Linie 0→1 des Haus-Dreiecks läuft durch die Trefferfläche, wenn
      // ein dritter Stern darauf liegt. Von Hand: Vorlage mit Punkt auf der
      // Linie gibt es nicht, also Aufgabe mit verschobenen Sternen.
      final eng = _SternbildTestAufgabe.mitSternen([
        const SternPunkt(40, 100),
        const SternPunkt(90, 100),
        const SternPunkt(65, 104),
        const SternPunkt(65, 150),
      ]);
      expect(sternbildAufgabeProbleme(eng, 0), contains(startsWith('Regel 3')));
      // Regel 4: Schild eines Sterns überlappt den Stern darunter.
      final dicht = _SternbildTestAufgabe.mitSternen([
        const SternPunkt(40, 90),
        const SternPunkt(40, 112),
        const SternPunkt(90, 90),
        const SternPunkt(90, 150),
      ]);
      expect(
        sternbildAufgabeProbleme(dicht, 0),
        contains(startsWith('Regel 4')),
      );
      // Regel 4: Schild ragt aus dem Himmel (Stern unten, Schild darunter).
      final unten = _SternbildTestAufgabe.mitSternen([
        const SternPunkt(40, 90),
        const SternPunkt(90, 90),
        const SternPunkt(40, 140),
        const SternPunkt(90, 204),
      ]);
      expect(
        sternbildAufgabeProbleme(unten, 0),
        contains('Regel 4: Schild 3 liegt nicht ganz im Himmel'),
      );
      // Abstand und Rand.
      final nah = _SternbildTestAufgabe.mitSternen([
        const SternPunkt(40, 90),
        const SternPunkt(60, 90),
        const SternPunkt(90, 90),
        const SternPunkt(90, 150),
      ]);
      expect(
        sternbildAufgabeProbleme(nah, 0),
        contains(startsWith('Sterne 0 und 1 nur')),
      );
      final rand = _SternbildTestAufgabe.mitSternen([
        const SternPunkt(15, 90),
        const SternPunkt(90, 90),
        const SternPunkt(40, 140),
        const SternPunkt(90, 150),
      ]);
      expect(
        sternbildAufgabeProbleme(rand, 0),
        contains('Stern 0 liegt zu nah am Rand'),
      );
      // Rang-Tabelle: falsche Sternzahl, falsche Vorlage.
      expect(
        sternbildAufgabeProbleme(_bau(), 1),
        contains(startsWith('Sterne 4, erwartet 5')),
      );
      expect(
        sternbildAufgabeProbleme(_bau(v: SternbildVorlage.haus), 0),
        contains(startsWith('Vorlage haus')),
      );
    });

    test('Regeln aus: der Prüfer meldet die Regel nicht mehr (Prüfstein für '
        'die Gegenversuche)', () {
      final doppelt = _bau(zahlen: [1, 2, 2, 4]);
      expect(
        sternbildAufgabeProbleme(
          doppelt,
          0,
          regeln: const SternbildRegeln(verschiedeneBeschriftungen: false),
        ).where((s) => s.startsWith('Regel 1')),
        isEmpty,
      );
      final verdreht = _bau(zahlen: [1, 3, 2, 4]);
      expect(
        sternbildAufgabeProbleme(
          verdreht,
          0,
          regeln: const SternbildRegeln(reihenfolgeEindeutig: false),
        ).where((s) => s.startsWith('Regel 2')),
        isEmpty,
      );
    });

    test('MG2-3-12 (Logik-Hälfte): eine Linie darf unter dem Schild ihres '
        'eigenen Sterns durchlaufen, der Prüfer meldet das nicht', () {
      // Kreisel (-12, 24) → (12, 24): die Linie läuft waagerecht durch die
      // Sternmitte, das Schild liegt darunter. Beim Haus läuft die Linie
      // Dach → Ecke durch das Schild der Ecke: erlaubt, solange sie nicht
      // durch einen anderen Stern geht.
      var unterSchild = 0;
      for (var seed = 0; seed < 200; seed++) {
        final a = SternbildPuzzle.generate(1, Random(seed)).aufgabe;
        for (final (i, j) in a.linien) {
          for (final e in [i, j]) {
            if (a
                .schildFlaeche(e)
                .schneidetStrecke(
                  a.sterne[i].x.toDouble(),
                  a.sterne[i].y.toDouble(),
                  a.sterne[j].x.toDouble(),
                  a.sterne[j].y.toDouble(),
                )) {
              unterSchild++;
            }
          }
        }
        expect(sternbildAufgabeProbleme(a, 1), isEmpty);
      }
      expect(unterSchild, greaterThan(0));
    });

    test('Schildmaße: Würfel 12 × 12, Zahl 9 × 9 oder 13 × 9, 2 px unter dem '
        'Stern, mittig', () {
      final w = _bau();
      final r = w.schildFlaeche(0);
      final s = w.sterne[0];
      expect([r.rechts - r.links, r.unten - r.oben], [12, 12]);
      expect(r.oben, s.y + 6 + 2);
      expect((r.links + r.rechts) / 2, s.x);
      final z = _bau(
        v: SternbildVorlage.schafGross,
        regel: SternbildRegel.aufsteigend,
      );
      final eins = z.schildFlaeche(0);
      final zehn = z.schildFlaeche(9);
      expect([eins.rechts - eins.links, eins.unten - eins.oben], [9, 9]);
      expect([zehn.rechts - zehn.links, zehn.unten - zehn.oben], [13, 9]);
    });

    test('Trefferfläche 22 × 26 um Stern und Schild', () {
      final t = _bau().trefferFlaeche(0);
      final s = _bau().sterne[0];
      expect([t.rechts - t.links, t.unten - t.oben], [22, 26]);
      expect(t.links, s.x - 11);
      expect(t.oben, s.y - 6);
      expect(t.unten, s.y + 20);
    });
  });

  group('Lösbar, seed-fest', () {
    test('jedes Alter und jeder Rang: 200 Seeds, die Reihenfolge der Zahlen '
        'löst das Rätsel genau beim letzten Stern', () {
      for (var alter = 4; alter <= 9; alter++) {
        for (var rang = 0; rang < 7; rang++) {
          for (var seed = 0; seed < 200; seed++) {
            final p = createPuzzle(
              MinigameType.sternbild,
              rang,
              Random(alter * 1000 + seed),
            ) as SternbildPuzzle;
            expect(p.solved, isFalse);
            // Richtige Reihenfolge nach den Zahlen auf den Schildern (nicht
            // nach dem Index): „die nächstgrößere / nächstkleinere Zahl“.
            final z = p.aufgabe.beschriftungen;
            final regel = p.aufgabe.regel;
            final reihe = List<int>.generate(z.length, (i) => i)
              ..sort(
                (x, y) => regel == SternbildRegel.rueckwaerts
                    ? z[y].compareTo(z[x])
                    : z[x].compareTo(z[y]),
              );
            for (var k = 0; k < reihe.length; k++) {
              expect(p.solved, isFalse);
              final t = p.tippe(reihe[k]);
              expect(
                t,
                k == reihe.length - 1 ? SternTipp.geloest : SternTipp.richtig,
                reason: 'R$rang seed $seed Schritt $k ${p.aufgabe}',
              );
            }
            expect(p.solved, isTrue);
            expect(p.mistakes, 0);
          }
        }
      }
    });

    test('gleicher Zufallsstart → gleiche Aufgabe; andere Seeds → andere '
        'Aufgaben', () {
      for (var rang = 0; rang < 7; rang++) {
        final a = SternbildPuzzle.generate(rang, Random(7)).aufgabe;
        final b = SternbildPuzzle.generate(rang, Random(7)).aufgabe;
        expect(b.toString(), a.toString());
        expect(b.sterne, a.sterne);
        final viele = {
          for (var s = 0; s < 100; s++)
            SternbildPuzzle.generate(rang, Random(s)).aufgabe.toString(),
        };
        expect(viele.length, greaterThan(20), reason: 'R$rang');
      }
    });

    test('jedes Alter und jeder Rang über createPuzzle', () {
      for (var alter = 4; alter <= 9; alter++) {
        for (var rang = 0; rang < rangAnzahl; rang++) {
          final p = createPuzzle(MinigameType.sternbild, rang, Random(alter));
          expect(p.type, MinigameType.sternbild);
          expect(p.rang, rang);
          expect(p.solved, isFalse);
          expect(p.failed, isFalse);
          expect(p.canHint, isTrue);
        }
      }
    });
  });

  group('Spielzustand (MG2-3-02 bis MG2-3-05)', () {
    SternbildPuzzle neu([int rang = 0, int seed = 1]) =>
        SternbildPuzzle.generate(rang, Random(seed));

    test('MG2-3-02: Tipp auf den nächsten Stern → verbunden, der nächste ist '
        'dran', () {
      final p = neu(1);
      expect(p.naechster, 0);
      expect(p.tippe(0), SternTipp.richtig);
      expect(p.naechster, 1);
      expect(p.istVerbunden(0), isTrue);
      expect(p.istVerbunden(1), isFalse);
      expect(p.tippe(1), SternTipp.richtig);
      expect(p.verbundene, 2);
      expect(p.solved, isFalse);
    });

    test('MG2-3-03: Stern außer der Reihe → falsch, keine Linie, derselbe '
        'Stern bleibt dran, Stern bleibt antippbar', () {
      final p = neu(1);
      p.tippe(0);
      expect(p.tippe(3), SternTipp.falsch);
      expect(p.naechster, 1);
      expect(p.istVerbunden(3), isFalse);
      expect(p.tippe(3), SternTipp.falsch, reason: 'bleibt antippbar');
      expect(p.falscheTipps, 2);
      expect(p.mistakes, 2);
      expect(p.tippe(1), SternTipp.richtig);
    });

    test('MG2-3-04: schon verbundener Stern, Index und Punkt ins Leere → '
        'nichts', () {
      final p = neu(1);
      p.tippe(0);
      p.tippe(1);
      expect(p.tippe(0), SternTipp.nichts);
      expect(p.tippe(1), SternTipp.nichts);
      expect(p.tippe(-1), SternTipp.nichts);
      expect(p.tippe(99), SternTipp.nichts);
      expect(p.tippeAn(0, 0), SternTipp.nichts);
      expect(p.tippeAn(500, 500), SternTipp.nichts);
      expect(p.naechster, 2);
      expect(p.mistakes, 0, reason: 'Nichts zählt nie als Fehler');
    });

    test('tippeAn: ein Punkt auf dem Stern trifft ihn, auch auf dem Schild '
        '(Trefferfläche 22 × 26), knapp daneben nicht', () {
      final p = neu(1);
      final a = p.aufgabe;
      final s0 = a.sterne[0];
      expect(a.sternAn(s0.x.toDouble(), s0.y.toDouble()), 0);
      expect(a.sternAn(s0.x + 10.0, s0.y - 5.0), 0);
      expect(a.sternAn(s0.x - 10.0, s0.y + 19.0), 0, reason: 'auf dem Schild');
      expect(a.sternAn(s0.x + 12.0, s0.y.toDouble()), isNot(0));
      expect(a.sternAn(s0.x.toDouble(), s0.y - 7.0), isNot(0));
      expect(a.sternAn(s0.x.toDouble(), s0.y + 21.0), isNot(0));
      expect(p.tippeAn(s0.x.toDouble(), s0.y + 15.0), SternTipp.richtig);
      final s2 = a.sterne[2];
      expect(p.tippeAn(s2.x.toDouble(), s2.y.toDouble()), SternTipp.falsch);
    });

    test('jede Mitte trifft ihren eigenen Stern (alle Vorlagen, Lagen)', () {
      for (var rang = 0; rang < 7; rang++) {
        for (var seed = 0; seed < 100; seed++) {
          final a = SternbildPuzzle.generate(rang, Random(seed)).aufgabe;
          for (var i = 0; i < a.anzahl; i++) {
            expect(
              a.sternAn(a.sterne[i].x.toDouble(), a.sterne[i].y.toDouble()),
              i,
              reason: 'R$rang seed $seed Stern $i',
            );
          }
        }
      }
    });

    test('MG2-3-05 (Logik-Hälfte): letzter Stern → geloest; die Linie '
        'schließt sich nur bei geschlossenen Vorlagen; danach nichts mehr', () {
      final p = SternbildPuzzle.ausAufgabe(
        2,
        _bau(
          v: SternbildVorlage.mond,
          regel: SternbildRegel.aufsteigend,
          zahlen: [1, 2, 3, 4, 5, 6],
        ),
      );
      for (var i = 0; i < 5; i++) {
        expect(p.tippe(i), SternTipp.richtig);
      }
      expect(p.solved, isFalse);
      expect(p.tippe(5), SternTipp.geloest);
      expect(p.solved, isTrue);
      expect(p.aufgabe.geschlossen, isFalse);
      expect(p.aufgabe.linien, [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5)]);
      expect(p.tippe(0), SternTipp.nichts);
      expect(p.tippe(5), SternTipp.nichts);
      // Geschlossen: eine Linie mehr, zurück zum ersten.
      final k = _bau();
      expect(k.geschlossen, isTrue);
      expect(k.linien, [(0, 1), (1, 2), (2, 3), (3, 0)]);
      expect(k.bild, SternbildBild.kreisel);
    });

    test('Nach dem Lösen zählt ein weiterer Tipp nicht als Fehler', () {
      final p = neu(0);
      _loese(p);
      expect(p.solved, isTrue);
      expect(p.tippe(2), SternTipp.nichts);
      expect(p.mistakes, 0);
    });

    test('Fehler für den Rang (10.5): falsche Tipps; Hilfe zählt 1 dazu', () {
      final p = neu(0);
      expect(p.mistakes, 0);
      p.tippe(2);
      p.tippe(3);
      p.tippe(3);
      expect(p.mistakes, 3);
      expect(p.fehlerFuerRang, 3);
      _loese(p);
      expect(p.mistakes, 3, reason: 'Lösen ändert die Fehler nicht');
      final h = neu(0);
      expect(h.loeseMitHilfe(), isTrue);
      expect(h.fehlerFuerRang, 1);
    });

    test('MG2-0-10: nie ein Fehler-Zustand — Rätsel scheitert nie', () {
      final p = neu(6);
      for (var k = 0; k < 200; k++) {
        p.tippe(Random(k).nextInt(10));
        expect(p.failed, isFalse);
      }
    });
  });

  group('Hilfe löst das ganze Rätsel (10.3 „Hilfe“, D15, MG2-3-09)', () {
    test('vom Anfang: alle Sterne der Reihe nach, danach gelöst', () {
      final p = SternbildPuzzle.generate(3, Random(2));
      expect(p.hilfeSterne, [0, 1, 2, 3, 4, 5, 6, 7]);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(p.naechster, 8);
      expect(p.fehlerFuerRang, 1);
    });

    test('mitten im Spiel: nur die fehlenden Sterne, die schon verbundenen '
        'bleiben', () {
      final p = SternbildPuzzle.generate(4, Random(2));
      p.tippe(0);
      p.tippe(1);
      p.tippe(2);
      p.tippe(7); // falsch
      expect(p.hilfeSterne, [3, 4, 5, 6, 7, 8, 9]);
      expect(p.loeseMitHilfe(), isTrue);
      expect(p.hilfeSterne, isEmpty);
      expect(p.solved, isTrue);
      expect(
        p.mistakes,
        1,
        reason:
            'der falsche Tipp bleibt, die Hilfe '
            'kommt über fehlerFuerRang dazu',
      );
      expect(p.fehlerFuerRang, 2);
    });

    test('alle Ränge, 200 Seeds, aus jedem Zwischenstand löst die Hilfe', () {
      for (var rang = 0; rang < 7; rang++) {
        for (var seed = 0; seed < 200; seed++) {
          final p = SternbildPuzzle.generate(rang, Random(seed));
          final bis = seed % p.aufgabe.anzahl;
          for (var i = 0; i < bis; i++) {
            p.tippe(i);
          }
          expect(p.canHint, isTrue);
          expect(p.loeseMitHilfe(), isTrue, reason: 'R$rang seed $seed');
          expect(p.solved, isTrue);
          expect(p.naechster, p.aufgabe.anzahl);
        }
      }
    });

    test('Hilfe bei gelöstem Rätsel: nichts zu tun', () {
      final p = SternbildPuzzle.generate(0, Random(1));
      _loese(p);
      expect(p.canHint, isFalse);
      expect(p.loeseMitHilfe(), isFalse);
      expect(p.stelleLoesungHer(), isFalse);
      expect(p.mitHilfe, isFalse);
    });
  });

  group('Sternbild ist im Topf (Teil 2, Schritt 4)', () {
    test(
      'Sternbild steht in der Auswahl jedes Alters; neueMinigames bleibt',
      () {
        expect(neueSpieleImTopf, contains(MinigameType.sternbild));
        expect(topfMinigames, contains(MinigameType.sternbild));
        for (var alter = 4; alter <= 9; alter++) {
          expect(minigamesFuerAlter(alter), contains(MinigameType.sternbild));
        }
        expect(neueMinigames, contains(MinigameType.sternbild));
      },
    );
  });
}

/// Eine Aufgabe mit frei gesetzten Sternen (nur für die Verstoß-Tests):
/// Die Sterne liegen genau dort, wo der Test sie hinsetzt.
class _SternbildTestAufgabe {
  static SternbildAufgabe mitSternen(List<SternPunkt> sterne) {
    // Vorlage mit gleicher Punktzahl (Kreisel, geschlossen), dann die Sterne
    // über Verschiebung nicht erreichbar — deshalb eine Unterklasse.
    return _FesteSterne(sterne);
  }
}

class _FesteSterne extends SternbildAufgabe {
  _FesteSterne(this._fest)
    : super(
        vorlage: SternbildVorlage.kreisel,
        gespiegelt: false,
        dx: 0,
        dy: 0,
        regel: SternbildRegel.wuerfel,
        beschriftungen: const [1, 2, 3, 4],
        startRing: true,
      );

  final List<SternPunkt> _fest;

  @override
  List<SternPunkt> get sterne => _fest;
}

/// Ein Zufall, dessen erstes Mischen einer Liste mit 20 Zahlen nichts ändert
/// (jede Ziehung ist der letzte Platz), danach echt.
class _ErsteZiehungOhneMischen implements Random {
  _ErsteZiehungOhneMischen(this._echt);

  final Random _echt;
  int aufrufe = 0;

  @override
  int nextInt(int max) => aufrufe++ < 19 ? max - 1 : _echt.nextInt(max);

  @override
  bool nextBool() => _echt.nextBool();

  @override
  double nextDouble() => _echt.nextDouble();
}
