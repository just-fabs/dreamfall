// Stufe 2c: Wegweiser (UX-Spec 9.4), Kriterien L2-26 bis L2-33.
// Der Teil ohne Flame (Zustand, Raster, Ort) läuft hier; das Zusammenspiel
// mit dem Spiel steht in labyrinth_wegweiser_spiel_test.dart.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/wegweiser.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

const _frei = Rect.fromLTRB(0, 30, 180, 360);
const _k1 = WegweiserZiel.kristall(Cell(2, 7), 1);
const _k2 = WegweiserZiel.kristall(Cell(1, 15), 2);
const _tuer = WegweiserZiel.tuer(Cell(2, 15));

/// Ziel weit oberhalb des Bildes.
Rect _kachelOben = Rect.fromCenter(
  center: const Offset(120, -200),
  width: 16,
  height: 16,
);

void _tick(
  WegweiserAnsicht a,
  double ms, {
  bool aktiv = true,
  bool ruhig = false,
  WegweiserZiel ziel = _k1,
  Rect? kachel,
  Rect frei = _frei,
  Offset figur = const Offset(90, 250),
}) {
  final k = kachel ?? _kachelOben;
  a.update(
    ms,
    aktiv: aktiv,
    ruhig: ruhig,
    ziel: ziel,
    zielKachel: k,
    frei: frei,
    figur: figur,
    zielMitte: k.center,
  );
}

/// Läuft [n] Mal je [ms].
void _lauf(WegweiserAnsicht a, int n, double ms, {Rect? kachel, bool aktiv = true}) {
  for (var i = 0; i < n; i++) {
    _tick(a, ms, kachel: kachel, aktiv: aktiv);
  }
}

/// Wegweiser, der an ist und die Blende hinter sich hat.
WegweiserAnsicht _an() {
  final a = WegweiserAnsicht();
  _lauf(a, 10, 100);
  _lauf(a, 3, 100);
  expect(a.stufe, 2);
  return a;
}

void main() {
  group('L2-26: Sichtbarkeit', () {
    test('an erst nach 1000 ms ganz außerhalb (999 ms: noch nicht)', () {
      final a = WegweiserAnsicht();
      _lauf(a, 9, 100);
      _tick(a, 99);
      expect(a.an, isFalse);
      expect(a.stufe, 0);
      _tick(a, 1);
      expect(a.an, isTrue);
    });

    test('Blenden: 2 Stufen zu je 100 ms hinein, erste Stufe 50 %', () {
      final a = WegweiserAnsicht();
      _lauf(a, 10, 100); // 1000 ms
      expect(a.stufe, 1, reason: 'sofort die erste Stufe (50 %)');
      _tick(a, 99);
      expect(a.stufe, 1);
      _tick(a, 1);
      expect(a.stufe, 2, reason: '100 ms später 100 %');
    });

    test('Blenden hinaus: 2 Stufen zu je 100 ms', () {
      final a = _an();
      final sichtbar = Rect.fromCenter(
        center: const Offset(90, 200),
        width: 16,
        height: 16,
      );
      _tick(a, 16, kachel: sichtbar);
      expect(a.an, isFalse);
      expect(a.stufe, 1, reason: 'Stufe 50 %');
      _tick(a, 84, kachel: sichtbar);
      expect(a.stufe, 1);
      _tick(a, 16, kachel: sichtbar);
      expect(a.stufe, 0, reason: 'nach 100 ms weg');
    });

    test('aus ab 50 % der Kachel im freien Bereich, bei 43 % noch an', () {
      // Oberkante des freien Bereichs: y = 30. Kachel zentriert bei y = 30
      // liegt genau zur Hälfte darin.
      Rect bei(double y) =>
          Rect.fromCenter(center: Offset(90, y), width: 16, height: 16);
      final a = _an();
      _tick(a, 16, kachel: bei(29)); // 7 von 16 Zeilen = 43,75 %
      expect(a.an, isTrue, reason: 'unter 50 %: bleibt an (Hysterese)');
      _tick(a, 16, kachel: bei(30)); // genau 50 %
      expect(a.an, isFalse, reason: '≥ 50 %: aus');
    });

    test('Hysterese: teilweise im Bild setzt die 1000 ms zurück', () {
      Rect bei(double y) =>
          Rect.fromCenter(center: Offset(90, y), width: 16, height: 16);
      final a = WegweiserAnsicht();
      _lauf(a, 8, 100); // 800 ms ganz draußen
      _tick(a, 16, kachel: bei(29)); // ein Stück im Bild
      _lauf(a, 9, 100); // wieder 900 ms draußen
      expect(a.an, isFalse, reason: 'zählt neu ab dem letzten Teilsichtkontakt');
    });

    test('Kachel, die den Rand nur berührt, zählt als ganz außerhalb', () {
      final a = WegweiserAnsicht();
      final beruehrt = Rect.fromLTWH(80, 14, 16, 16); // untere Kante = 30
      _lauf(a, 10, 100, kachel: beruehrt);
      expect(a.an, isTrue);
    });

    test('ein Zielwechsel setzt die 1000 ms nicht zurück', () {
      final a = WegweiserAnsicht();
      _lauf(a, 5, 100);
      _tick(a, 100, ziel: _k2);
      _lauf(a, 4, 100);
      expect(a.an, isTrue);
    });
  });

  group('L2-27: aus vor dem ersten Wisch und bei Karten', () {
    test('nicht aktiv: kein Einschalten, auch nach 10 Sekunden', () {
      final a = WegweiserAnsicht();
      _lauf(a, 100, 100, aktiv: false);
      expect(a.an, isFalse);
      expect(a.stufe, 0);
      expect(a.pixel(), isNull);
    });

    test('wird er inaktiv, blendet er aus, und die 1000 ms beginnen neu', () {
      final a = _an();
      _lauf(a, 3, 100, aktiv: false);
      expect(a.stufe, 0);
      _lauf(a, 9, 100); // 900 ms
      expect(a.an, isFalse);
      _lauf(a, 1, 100);
      expect(a.an, isTrue);
    });
  });

  group('L2-28: Schild, Symbol und Pfeil', () {
    const tinte = Color(0xff2b1c12);
    const pergament = Color(0xfff7e9c6);
    const gold = Color(0xffffd25e);

    Map<(int, int), Color> bild(
      WegweiserArt art,
      Himmelsrichtung r, {
      bool blitz = false,
    }) => wegweiserPixel(
      art: art,
      richtung: r,
      blitz: blitz,
      kreuzPaar: 0,
      pfeilVersatz: 0,
    );

    test('Schild 15 × 15: Tinte-Umriss 1 px, Pergament, Ecken frei', () {
      final p = bild(WegweiserArt.kristall, Himmelsrichtung.nord);
      for (final e in [(0, 0), (14, 0), (0, 14), (14, 14)]) {
        // Die Funkel-Kreuze sitzen mittig auf zwei Ecken; die anderen zwei
        // sind leer. Das Ecken-Pixel gehört nie zum Schild.
        final c = p[e];
        expect(c == tinte || c == pergament, isFalse, reason: 'Ecke $e frei');
      }
      // Umriss; (1, 0), (0, 1), (13, 14), (14, 13) tragen die Funkel-Arme.
      expect(p[(13, 0)], tinte);
      expect(p[(14, 1)], tinte);
      expect(p[(1, 14)], tinte);
      expect(p[(0, 13)], tinte);
      expect(p[(7, 0)], tinte);
      expect(p[(7, 14)], tinte);
      expect(p[(0, 7)], tinte);
      expect(p[(14, 7)], tinte);
      expect(p[(2, 2)], pergament);
      expect(p[(12, 12)], pergament);
      // Außerhalb des Pfeils und der Kreuze nichts über das Schild hinaus.
      final schild = p.keys.where((k) => k.$1 >= 0 && k.$1 < 15 && k.$2 >= 0 && k.$2 < 15);
      expect(schild.length, greaterThan(15 * 15 - 4 - 1));
    });

    test('Symbol Kristall 7 × 9 mittig, Farben von crystalOpen', () {
      final p = bild(WegweiserArt.kristall, Himmelsrichtung.nord);
      // Oberste Spitze: Zeile 0, Spalte 3 des Rasters = (4 + 3, 3 + 0).
      expect(p[(7, 3)], const Color(0xff2b2420));
      // Weißes Glanzpixel (Spalte 3, Zeile 1), Umriss davor (Spalte 2).
      expect(p[(4 + 3, 3 + 1)], const Color(0xffffffff));
      expect(p[(4 + 2, 3 + 1)], const Color(0xff2b2420));
      // Kern `C` = #5fd0e8 in Zeile 2, Spalte 4.
      expect(p[(4 + 4, 3 + 2)], const Color(0xff5fd0e8));
      // Fuß `y` = Gold, Zeile 6.
      expect(p[(4 + 2, 3 + 6)], gold);
      // Unterkante Tinte, Zeile 8, alle 7 Spalten.
      for (var x = 0; x < 7; x++) {
        expect(p[(4 + x, 3 + 8)], const Color(0xff2b2420));
      }
    });

    test('Symbol Tür 7 × 9 mittig, Farben der offenen Tür', () {
      final p = bild(WegweiserArt.tuer, Himmelsrichtung.nord);
      expect(p[(4 + 1, 3 + 1)], const Color(0xffdc9a5e)); // a
      expect(p[(4 + 2, 3 + 1)], const Color(0xffffd25e)); // A offen
      expect(p[(4 + 2, 3 + 2)], const Color(0xfffff6c2)); // n offen
      expect(p[(4 + 3, 3 + 3)], const Color(0xffffe07a)); // y
      expect(p[(4 + 5, 3 + 2)], const Color(0xffd99a2b)); // q offen
    });

    test('Pfeil nach Norden: Raster der Spec, 1 px über dem Schild', () {
      expect(pfeilNord, [
        '...o...',
        '..oyo..',
        '.oyyyo.',
        'oyyoyyo',
        'oo...oo',
      ]);
      final p = bild(WegweiserArt.kristall, Himmelsrichtung.nord);
      // Pfeil in Zeilen −6..−2, Spalten 4..10; Zeile −1 bleibt frei.
      expect(p[(7, -6)], tinte);
      expect(p[(7, -5)], gold);
      expect(p[(4, -2)], tinte);
      for (var x = 0; x < 15; x++) {
        expect(p[(x, -1)], anyOf(isNull, const Color(0xfffff6c2)),
            reason: 'Zeile −1 ist die Lücke (höchstens Funkel-Arm)');
      }
    });

    test('8 Richtungen: Pfeil sitzt 1 px neben dem Schild, auf der Zielseite', () {
      for (final r in Himmelsrichtung.values) {
        final rect = pfeilRechteck(r);
        final v = richtungsVektor(r);
        // Abstand zum Schild genau 1 px in jeder Achse, in der er versetzt ist.
        if (v.dx > 0) expect(rect.left, 16, reason: '$r');
        if (v.dx < 0) expect(rect.right, -1, reason: '$r');
        if (v.dy > 0) expect(rect.top, 16, reason: '$r');
        if (v.dy < 0) expect(rect.bottom, -1, reason: '$r');
        if (v.dx == 0) {
          expect(rect.center.dx, 7.5, reason: '$r mittig');
        }
        if (v.dy == 0) {
          expect(rect.center.dy, 7.5, reason: '$r mittig');
        }
        // Maße: gerade 7 × 5 bzw. 5 × 7, schräg 6 × 6.
        final schraeg = v.dx != 0 && v.dy != 0;
        if (schraeg) {
          expect((rect.width, rect.height), (6, 6), reason: '$r');
        } else {
          expect(
            {rect.width, rect.height},
            {7.0, 5.0},
            reason: '$r',
          );
        }
      }
    });

    test('8 Richtungen: acht verschiedene Raster, alle mit Tinte und Gold', () {
      final raster = {for (final r in Himmelsrichtung.values) pfeilRaster[r]!.join('|')};
      expect(raster.length, 8);
      for (final r in Himmelsrichtung.values) {
        final flach = pfeilRaster[r]!.join();
        expect(flach.contains('o'), isTrue);
        expect(flach.contains('y'), isTrue);
        // Gleiche Machart: Anzahl Gold je Pfeilart gleich.
        final gold = 'y'.allMatches(flach).length;
        expect(gold, r.index.isEven ? 8 : 5, reason: '$r');
      }
    });

    test('Pfeil nach Nordosten: 6 × 6 und seine Drehungen', () {
      expect(pfeilNordost.length, 6);
      expect(pfeilNordost.every((z) => z.length == 6), isTrue);
      // Raster aus der UX-Spec mit Kerbe in Zeile 3.
      expect(pfeilNordost, [
        'oooooo',
        '.oyyyo',
        '..ooyo',
        '...oyo',
        '....oo',
        '.....o',
      ]);
      // Südost = Nordost, 90° im Uhrzeigersinn: die Spitze wandert nach unten rechts.
      expect(pfeilRaster[Himmelsrichtung.suedost]![5][5], 'o');
      expect(pfeilRaster[Himmelsrichtung.suedwest]![5][0], 'o');
      expect(pfeilRaster[Himmelsrichtung.nordwest]![0][0], 'o');
      expect(pfeilRaster[Himmelsrichtung.nordost]![0][5], 'o');
    });

    test('Ost und West sind die gedrehten Pfeile (Spitze zeigt zur Seite)', () {
      final ost = pfeilRaster[Himmelsrichtung.ost]!;
      expect(ost.length, 7);
      expect(ost[3][4], 'o', reason: 'Spitze rechts in der Mitte');
      final west = pfeilRaster[Himmelsrichtung.west]!;
      expect(west[3][0], 'o', reason: 'Spitze links in der Mitte');
      final sued = pfeilRaster[Himmelsrichtung.sued]!;
      expect(sued[4][3], 'o', reason: 'Spitze unten in der Mitte');
    });

    test('Richtung aus der Luftlinie, auf 45° gerundet (Bildschirm-y nach unten)', () {
      final a = WegweiserAnsicht();
      Himmelsrichtung r(Offset fig, Offset ziel) {
        final k = Rect.fromCenter(center: ziel, width: 16, height: 16);
        a.update(
          16,
          aktiv: true,
          ruhig: false,
          ziel: _k1,
          zielKachel: k,
          frei: _frei,
          figur: fig,
          zielMitte: ziel,
        );
        return a.richtung!;
      }

      const f = Offset(90, 200);
      expect(r(f, const Offset(90, -300)), Himmelsrichtung.nord);
      expect(r(f, const Offset(400, -100)), Himmelsrichtung.nordost);
      expect(r(f, const Offset(500, 200)), Himmelsrichtung.ost);
      expect(r(f, const Offset(400, 500)), Himmelsrichtung.suedost);
      expect(r(f, const Offset(90, 900)), Himmelsrichtung.sued);
      expect(r(f, const Offset(-300, 500)), Himmelsrichtung.suedwest);
      expect(r(f, const Offset(-500, 200)), Himmelsrichtung.west);
      expect(r(f, const Offset(-300, -100)), Himmelsrichtung.nordwest);
    });
  });

  group('L2-29: ganz im freien Bereich, mindestens 4 px vom HUD und Rand', () {
    void pruefe(Rect frei, Offset figur, Offset ziel, {bool ruhig = false}) {
      final a = WegweiserAnsicht();
      final k = Rect.fromCenter(center: ziel, width: 16, height: 16);
      // Bild 1000 ms außerhalb, dann beide Phasen der Animation.
      for (var i = 0; i < 45; i++) {
        a.update(
          100,
          aktiv: true,
          ruhig: ruhig,
          ziel: _k1,
          zielKachel: k,
          frei: frei,
          figur: figur,
          zielMitte: ziel,
        );
        final p = a.pixel();
        if (p == null) continue;
        final erlaubt = frei.deflate(4);
        for (final e in p.entries) {
          final x = e.key.$1.toDouble();
          final y = e.key.$2.toDouble();
          if (x < erlaubt.left ||
              x + 1 > erlaubt.right ||
              y < erlaubt.top ||
              y + 1 > erlaubt.bottom) {
            fail(
              'Pixel ($x, $y) außerhalb von $erlaubt '
              '(Figur $figur, Ziel $ziel, ${a.richtung})',
            );
          }
        }
      }
      expect(a.stufe, 2);
    }

    test('Breite 168, Ziel in allen Richtungen, Figur an verschiedenen Orten', () {
      const frei = Rect.fromLTRB(0, 30, 168, 360);
      final rnd = Random(7);
      for (var i = 0; i < 400; i++) {
        final figur = Offset(
          4 + rnd.nextDouble() * 160,
          40 + rnd.nextDouble() * 300,
        );
        // Ziel auf einem Ring weit außerhalb.
        final w = rnd.nextDouble() * 2 * pi;
        final ziel = Offset(84 + 600 * cos(w), 195 + 600 * sin(w));
        pruefe(frei, figur, ziel);
      }
    });

    test('Breite 192 und mit Sicherheitsrand, auch bei „Animationen entfernen“', () {
      const frei = Rect.fromLTRB(12, 52, 180, 330);
      final rnd = Random(11);
      for (var i = 0; i < 200; i++) {
        final figur = Offset(20 + rnd.nextDouble() * 140, 60 + rnd.nextDouble() * 250);
        final w = rnd.nextDouble() * 2 * pi;
        final ziel = Offset(96 + 500 * cos(w), 190 + 500 * sin(w));
        pruefe(frei, figur, ziel, ruhig: i.isOdd);
      }
    });

    test('Figur am Rand des freien Bereichs, Ziel gerade nach oben', () {
      pruefe(
        const Rect.fromLTRB(0, 30, 168, 360),
        const Offset(2, 33),
        const Offset(2, -400),
      );
      pruefe(
        const Rect.fromLTRB(0, 30, 168, 360),
        const Offset(166, 357),
        const Offset(166, 900),
      );
    });

    test('Ort liegt auf ganzen Pixeln', () {
      final a = _an();
      expect(a.ort.dx, a.ort.dx.roundToDouble());
      expect(a.ort.dy, a.ort.dy.roundToDouble());
      for (var i = 0; i < 30; i++) {
        _tick(a, 16, figur: Offset(30.0 + i * 3.3, 250 - i * 1.7));
        expect(a.ort.dx, a.ort.dx.roundToDouble());
        expect(a.ort.dy, a.ort.dy.roundToDouble());
      }
    });

    test('Er gleitet mit k = dt · 6 zum neuen Ort', () {
      final a = _an();
      final vorher = a.ort.dx;
      // Das Ziel wandert weit nach rechts: der Ort folgt, aber nicht sofort.
      final neu = Rect.fromCenter(
        center: const Offset(700, -100),
        width: 16,
        height: 16,
      );
      _tick(a, 16, kachel: neu);
      expect(a.ort.dx, greaterThan(vorher), reason: 'bewegt sich');
      final schritt1 = a.ort.dx - vorher;
      // Ein Frame (16 ms) bewegt höchstens ≈ 10 % der Strecke (k = 0,096).
      _lauf(a, 60, 16, kachel: neu);
      final ende = a.ort.dx;
      expect(schritt1, lessThan((ende - vorher) * 0.15));
    });
  });

  group('L2-30: Funkeln und Stupsen, kein Blinken', () {
    test('Kreuze wechseln alle 500 ms die Diagonale', () {
      final a = _an();
      final start = a.animMs;
      final folge = <int>[];
      for (var i = 0; i < 20; i++) {
        folge.add(a.kreuzPaar);
        _tick(a, 250);
      }
      // 250-ms-Schritte: je zwei Bilder gleich, dann Wechsel.
      expect(folge.take(8), [
        for (var i = 0; i < 8; i++) ((start + i * 250) ~/ 500) % 2,
      ]);
      expect(folge.toSet(), {0, 1});
    });

    test('Pfeil rückt 1 px auf das Ziel zu, 2 Bilder zu je 500 ms', () {
      final a = WegweiserAnsicht();
      _lauf(a, 10, 100); // an
      final p0 = a.pixel()!;
      final versatz0 = a.pfeilVersatz;
      // 500 ms später die andere Phase.
      _lauf(a, 5, 100);
      final p1 = a.pixel()!;
      expect(a.pfeilVersatz, 1 - versatz0);
      // Der Pfeil nach Norden liegt in der anderen Phase 1 px höher.
      int obersteZeile(Map<(int, int), Color> p) =>
          p.entries.where((e) => e.value == const Color(0xff2b1c12)).map((e) => e.key.$2).reduce(min);
      final h0 = obersteZeile(p0);
      final h1 = obersteZeile(p1);
      expect((h0 - h1).abs(), 1);
    });

    test('Stupser in 8 Richtungen: genau 1 px, bei schrägen in beiden Achsen', () {
      for (final r in Himmelsrichtung.values) {
        final a = wegweiserPixel(art: WegweiserArt.kristall, richtung: r, pfeilVersatz: 0);
        final b = wegweiserPixel(art: WegweiserArt.kristall, richtung: r, pfeilVersatz: 1);
        final v = richtungsVektor(r);
        // Linkes oberes Pfeil-Pixel: kleinstes (x, y) aller Gold-Pixel.
        (int, int) ecke(Map<(int, int), Color> p) {
          final g = p.entries
              .where(
                (e) =>
                    e.value == const Color(0xffffd25e) &&
                    (e.key.$1 < 0 || e.key.$1 >= 15 || e.key.$2 < 0 || e.key.$2 >= 15),
              )
              .map((e) => e.key);
          return (g.map((k) => k.$1).reduce(min), g.map((k) => k.$2).reduce(min));
        }
        final ea = ecke(a);
        final eb = ecke(b);
        expect((eb.$1 - ea.$1, eb.$2 - ea.$2), (v.dx.round(), v.dy.round()), reason: '$r');
      }
    });

    test('kein Sichtbarkeits-Blinken: ist er an, bleibt Stufe 2 über 10 s', () {
      final a = _an();
      for (var i = 0; i < 625; i++) {
        _tick(a, 16);
        expect(a.stufe, 2);
        expect(a.pixel(), isNotNull);
      }
    });

    test('Farbe und Größe des Schilds ändern sich nie (nur Kreuze und Pfeil)', () {
      final a = _an();
      final basis = <(int, int), Color>{};
      Map<(int, int), Color> schild() {
        final p = a.pixel()!;
        final ox = a.ort.dx.round();
        final oy = a.ort.dy.round();
        return {
          for (final e in p.entries)
            if (e.key.$1 >= ox + 2 &&
                e.key.$1 <= ox + 12 &&
                e.key.$2 >= oy + 2 &&
                e.key.$2 <= oy + 12 &&
                // Symbol ausnehmen
                !(e.key.$1 >= ox + 4 && e.key.$1 <= ox + 10 && e.key.$2 >= oy + 3 && e.key.$2 <= oy + 11))
              e.key: e.value,
        };
      }
      basis.addAll(schild());
      for (var i = 0; i < 30; i++) {
        _tick(a, 100);
        expect(schild(), basis);
      }
    });

    test('„Animationen entfernen“: Kreuze bleiben an der ersten Diagonale, kein Stupser', () {
      final a = WegweiserAnsicht();
      for (var i = 0; i < 40; i++) {
        _tick(a, 100, ruhig: true);
        expect(a.kreuzPaar, 0);
        expect(a.pfeilVersatz, 0);
      }
      expect(a.stufe, 2);
    });

    test('bei Pause stehen Funkeln und Stupsen still', () {
      final a = _an();
      final t = a.animMs;
      _lauf(a, 20, 100, aktiv: false);
      expect(a.animMs, t);
    });
  });

  group('L2-32: Zielwechsel', () {
    test('Symbol wechselt im selben Bild, Schild 1 Bild weiß', () {
      final a = _an();
      Color? mitte() => a.pixel()![(a.ort.dx.round() + 7, a.ort.dy.round() + 2)];
      Color? rand() => a.pixel()![(a.ort.dx.round() + 3, a.ort.dy.round() + 3)];
      expect(rand(), const Color(0xfff7e9c6));
      expect(a.blitz, isFalse);
      _tick(a, 16, ziel: _k2);
      // Das Bild des Wechsels: weiße Füllung.
      expect(a.blitz, isTrue);
      expect(a.pixel()![(a.ort.dx.round() + 3, a.ort.dy.round() + 3)], const Color(0xffffffff));
      expect(a.pixel()![(a.ort.dx.round() + 2, a.ort.dy.round() + 12)], const Color(0xffffffff));
      // Umriss bleibt Tinte.
      expect(a.pixel()![(a.ort.dx.round() + 7, a.ort.dy.round())], const Color(0xff2b1c12));
      // Das nächste Bild: wieder Pergament.
      _tick(a, 16, ziel: _k2);
      expect(a.blitz, isFalse);
      expect(rand(), const Color(0xfff7e9c6));
      expect(mitte(), isNotNull);
    });

    test('Kristall → Tür: Symbol ist im selben Bild schon die Tür', () {
      final a = _an();
      Color? punkt() => a.pixel()![(a.ort.dx.round() + 4 + 1, a.ort.dy.round() + 3 + 1)];
      final vorher = punkt(); // Kristall: Zeile 1 Spalte 1 leer → Pergament
      _tick(a, 16, ziel: _tuer);
      expect(a.blitz, isTrue);
      expect(a.ziel, _tuer);
      // Tür: Zeile 1, Spalte 1 = `a` (#dc9a5e).
      expect(punkt(), const Color(0xffdc9a5e));
      expect(vorher, isNot(const Color(0xffdc9a5e)));
    });

    test('derselbe Zielwechsel blitzt nicht erneut, und der Start blitzt nicht', () {
      final a = WegweiserAnsicht();
      _tick(a, 16);
      expect(a.blitz, isFalse, reason: 'erstes Ziel: kein Wechsel');
      _tick(a, 16);
      expect(a.blitz, isFalse);
    });
  });

  group('L2-33: Semantik', () {
    test('„Kristall: oben“, „Tür: unten links“ usw. nur solange er an ist', () {
      final a = WegweiserAnsicht();
      expect(a.ansage, isNull);
      _lauf(a, 10, 100);
      expect(a.ansage, 'Kristall: oben');
    });

    test('alle 8 Richtungen haben ein deutsches Wort', () {
      expect({for (final r in Himmelsrichtung.values) richtungsWort(r)}, {
        'oben',
        'oben rechts',
        'rechts',
        'unten rechts',
        'unten',
        'unten links',
        'links',
        'oben links',
      });
      expect(zielWort(WegweiserArt.kristall), 'Kristall');
      expect(zielWort(WegweiserArt.tuer), 'Tür');
    });

    test('die Ansage wechselt nur bei Wechsel von Ziel oder Richtung', () {
      final a = WegweiserAnsicht();
      final folge = <String?>[];
      void merke() {
        if (folge.isEmpty || folge.last != a.ansage) folge.add(a.ansage);
      }

      for (var i = 0; i < 12; i++) {
        _tick(a, 100);
        merke();
      }
      // Figur wandert, Richtung bleibt oben: keine neue Ansage.
      for (var i = 0; i < 20; i++) {
        _tick(a, 16, figur: Offset(60 + i * 2.0, 250));
        merke();
      }
      // Zielwechsel: Tür, Richtung oben.
      _tick(a, 16, ziel: _tuer);
      merke();
      _tick(a, 16, ziel: _tuer);
      merke();
      // Ziel wandert nach rechts oben (Nordost).
      final ne = Rect.fromCenter(center: const Offset(700, -300), width: 16, height: 16);
      _tick(a, 16, ziel: _tuer, kachel: ne);
      merke();
      _tick(a, 16, ziel: _tuer, kachel: ne);
      merke();
      expect(folge, [null, 'Kristall: oben', 'Tür: oben', 'Tür: oben rechts']);
    });
  });
}
