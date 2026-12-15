// Zeichnen für Schattenbilder (ux-spec 10.1): Wand mit Nachtlicht, Schatten
// und das farbige Bild in gleicher Lage, Funkel-Kreuze, Erklärbild.
// Reines Zeichnen auf der Px-Ebene, ohne Zustand.

import 'dart:ui' as ui;

import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';

/// Farbe des Schattens (ux-spec 10.1): harte Kanten, kein Verlauf.
final schattenFarbe = hex('#4a3f38');

/// Ein Bild in einer Lage, zugeschnitten wie die Maske: je Pixel die Farbe
/// oder `null`. Die gefüllten Pixel sind genau die der [SchattenMaske].
class SchattenRaster {
  SchattenRaster._(this.breite, this.hoehe, this._farben);

  final int breite;
  final int hoehe;
  final List<ui.Color?> _farben;

  ui.Color? farbe(int x, int y) =>
      x < 0 || y < 0 || x >= breite || y >= hoehe ? null : _farben[y * breite + x];

  /// Das Bild von [m] in [lage], aus `PixelSprite.rows` und Palette.
  factory SchattenRaster.von(SchattenMotiv m, SchattenLage lage) =>
      _cache[(m, lage)] ??= _bauen(m, lage);

  static final Map<(SchattenMotiv, SchattenLage), SchattenRaster> _cache = {};

  static SchattenRaster _bauen(SchattenMotiv m, SchattenLage lage) {
    final sp = m.sprite;
    final maske = m.maske; // zugeschnitten: Größe der Box
    // Ursprung der Box im Bild: erste Zeile/Spalte mit einem gefüllten Pixel.
    var x0 = sp.width, y0 = sp.height;
    for (var y = 0; y < sp.height; y++) {
      final row = sp.rows[y];
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '.') continue;
        if (x < x0) x0 = x;
        if (y < y0) y0 = y;
      }
    }
    ui.Color? at(int x, int y) {
      if (y < 0 || y >= sp.rows.length) return null;
      final row = sp.rows[y];
      if (x < 0 || x >= row.length || row[x] == '.') return null;
      return sp.pal[row[x]];
    }

    var b = maske.breite, h = maske.hoehe;
    var f = <ui.Color?>[
      for (var y = 0; y < h; y++)
        for (var x = 0; x < b; x++) at(x0 + x, y0 + y),
    ];
    ui.Color? get(List<ui.Color?> l, int w, int x, int y) => l[y * w + x];
    switch (lage) {
      case SchattenLage.gerade:
        break;
      case SchattenLage.gespiegelt:
        final alt = f;
        f = [
          for (var y = 0; y < h; y++)
            for (var x = 0; x < b; x++) get(alt, b, b - 1 - x, y),
        ];
      case SchattenLage.gedreht:
        // Wie SchattenMaske.drehen90: neu(x, y) = alt(y, hoehe - 1 - x).
        final alt = f, ab = b, ah = h;
        b = ah;
        h = ab;
        f = [
          for (var y = 0; y < h; y++)
            for (var x = 0; x < b; x++) get(alt, ab, y, ah - 1 - x),
        ];
    }
    return SchattenRaster._(b, h, f);
  }
}

/// Wand, Boden und Lichtfleck als ein Bild (102 × 69 bei (13, 64)); einmal
/// gerendert. [hell]: Lichtfleck `#fff3d0` auf hellerer Wand (gelöst).
ui.Image _wandBild(bool hell) => hell ? _wandHell : _wandDunkel;

final ui.Image _wandDunkel = _wandRendern(false);
final ui.Image _wandHell = _wandRendern(true);

ui.Image _wandRendern(bool hell) {
  final rec = ui.PictureRecorder();
  final g = Px(ui.Canvas(rec));
  // Koordinaten wie in der Bühne, verschoben um (-13, -64).
  g.rect(0, 0, 102, 69, inkC);
  g.rect(1, 1, 100, 63, hex(hell ? '#f3e2b5' : '#d9c08e'));
  final licht = hex(hell ? '#fff3d0' : '#f3e2b5');
  for (var y = 65; y < 128; y++) {
    for (var x = 14; x < 114; x++) {
      final dx = (x - 64) / 44, dy = (y - 98) / 32;
      final d = dx * dx + dy * dy;
      if (d < 0.55 || (d < 1 && bayer[y & 3][x & 3] < 8)) {
        g.px(x - 13, y - 64, licht);
      }
    }
  }
  g.rect(1, 64, 100, 3, hex('#8d6136'));
  g.rect(1, 67, 100, 1, hex('#74492a'));
  g.flush();
  return rec.endRecording().toImageSync(102, 69);
}

/// Wand mit Rahmen, Boden und Lichtfleck.
void zeichneWand(Px g, {required bool hell}) =>
    g.image(_wandBild(hell), 13, 64);

/// Nachtlicht bei (19, 108); die Flamme flackert in 2 Bildern à 300 ms
/// (Bild 1: Flamme 1 px nach rechts). [bild] 0 oder 1.
void zeichneNachtlicht(Px g, int bild) {
  if (bild == 0) {
    g.image(candleLit.image, 19, 108);
    return;
  }
  g.image(candleOut.image, 19, 108 + 6);
  g.spr([
    for (final r in candleLit.rows.sublist(0, 6))
      '.${r.substring(0, r.length - 1)}',
  ], candleLit.pal, 19, 108);
}

/// Teil von [a] unten rechts: wo liegt Ziel [j] im zugeschnittenen Schatten?
/// (x-Versatz, y-Versatz) in Bildpixeln, wie `SchattenMaske.uebereinander`.
(int, int) _teilVersatz(SchattenAufgabe a, int j, SchattenRaster r, int hoehe) {
  final ax = a.versatz < 0 ? -a.versatz : 0;
  final bx = a.versatz < 0 ? 0 : a.versatz;
  return ((j == 0 ? ax : bx), hoehe - r.hoehe);
}

/// Linke obere Ecke des Schattens (Bühnen-px): mittig auf x 64, unten kurz
/// über dem Boden (Spec 10.1, Mockup: Teddy bei (40, 79), 48 px hoch).
(double, double) schattenOrt(SchattenMaske m) =>
    ((64 - m.breite * 1.5).floorToDouble(), 127.0 - m.hoehe * 3);

/// Zeichnet den Schatten der Aufgabe [a] mit 3 × 3 je Pixel. [farbigK] je
/// Ziel: 0 = nur Schatten, 1 = farbiges Bild, dazwischen löst sich der
/// Schatten Pixel für Pixel in das Bild auf (400 ms, Überblendung ohne
/// Verlauf).
void zeichneSchatten(
  Px g,
  SchattenAufgabe a,
  SchattenMaske maske,
  List<double> farbigK,
) {
  final (ox, oy) = schattenOrt(maske);
  final teile = [
    for (final z in a.ziele) SchattenRaster.von(z, a.lage),
  ];
  for (var y = 0; y < maske.hoehe; y++) {
    var laufStart = -1;
    ui.Color? laufFarbe;
    void ende(int bis) {
      if (laufStart >= 0 && laufFarbe != null) {
        g.rect(
          ox + laufStart * 3,
          oy + y * 3,
          (bis - laufStart) * 3,
          3,
          laufFarbe,
        );
      }
      laufStart = -1;
    }

    for (var x = 0; x < maske.breite; x++) {
      ui.Color? c;
      if (maske.gefuellt(x, y)) {
        c = schattenFarbe;
        for (var j = 0; j < teile.length; j++) {
          final k = farbigK[j];
          if (k <= 0) continue;
          final (tx, ty) = _teilVersatz(a, j, teile[j], maske.hoehe);
          final f = teile[j].farbe(x - tx, y - ty);
          if (f == null) continue;
          if (k >= 1 || hash2(x + 31 * j, y + 7) % 100 < k * 100) c = f;
        }
      }
      if (c != laufFarbe) {
        ende(x);
        if (c != null) {
          laufStart = x;
          laufFarbe = c;
        } else {
          laufFarbe = null;
        }
      }
    }
    ende(maske.breite);
  }
}

/// Vier Funkel-Kreuze um das Bild (Positionen wie im Mockup). [zeit] lässt
/// sie blinken.
void zeichneFunkeln(Px g, double zeit) {
  const orte = [(34, 84), (94, 82), (30, 112), (98, 116)];
  for (var k = 0; k < orte.length; k++) {
    sparkle(g, orte[k].$1, orte[k].$2, ((zeit * 4).floor() + k).isEven);
  }
}

/// Erklärbild (y 60–92): Teddy-Schatten 2-fach (32 × 32) links bei (30, 60),
/// daneben der Teddy 1-fach bei (80, 68). Alle 600 ms wird der Schatten zum
/// Teddy und zurück (bei „Animationen entfernen“ steht [zeit] auf 0: Schatten).
void zeichneSchattenErklaerung(Px g, double zeit) {
  final farbig = (zeit / 0.6).floor().isOdd;
  final r = SchattenRaster.von(SchattenMotiv.teddy, SchattenLage.gerade);
  final m = SchattenMotiv.teddy.maske;
  final x0 = 30.0 + ((32 - r.breite * 2) / 2).floorToDouble();
  final y0 = 60.0 + 32 - r.hoehe * 2;
  for (var y = 0; y < m.hoehe; y++) {
    for (var x = 0; x < m.breite; x++) {
      if (!m.gefuellt(x, y)) continue;
      g.rect(
        x0 + x * 2,
        y0 + y * 2,
        2,
        2,
        farbig ? (r.farbe(x, y) ?? schattenFarbe) : schattenFarbe,
      );
    }
  }
  g.image(SchattenMotiv.teddy.sprite.image, 80, 68);
}
