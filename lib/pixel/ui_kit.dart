// Bausteine der Auswahl-Screens, portiert aus Mockup v7.

import 'dart:math';

import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';

final inkC = hex('#2b1c12');
final parchC = hex('#f7e9c6');
final parchDC = hex('#efdcb1');
final beigeC = hex('#fff6df');
final beigeDC = hex('#ead39f');
final bevelC = hex('#c9a873');
final goldC = hex('#ffd25e');
final goldDC = hex('#d99a2b');
final _white = hex('#ffffff');
final _night0 = hex('#1a2d45');
final _night1 = hex('#22405c');
final _night2 = hex('#2c5470');
final _starA = hex('#9fb7d4');
final _starB = hex('#fff6c2');
final _cloud = hex('#eef3fc');
final _cloudD = hex('#dbe4f4');
final _cloudL = hex('#bfcbe3');
final _btnEdge = hex('#5b3b20');
final _dotOff = hex('#4a5d78');
final _moonPal = {'o': hex('#b8772a'), 'y': hex('#ffe07a')};

/// Nachthimmel mit Mond und Wolkenboden (`sky()` aus v7), auf Höhe [h].
void skyScene(Px g, double w, double h) {
  final bands = [(0.0, _night0), (h * 0.32, _night1), (h * 0.63, _night2)];
  for (var y = 0; y < h; y++) {
    var col = bands[0].$2;
    for (final b in bands) {
      if (y >= b.$1) col = b.$2;
    }
    g.rect(0, y, w, 1, col);
    for (var i = 1; i < bands.length; i++) {
      final y0 = bands[i].$1.round();
      if (y >= y0 - 6 && y < y0) {
        for (var x = 0; x < w; x++) {
          if (bayer[y & 3][x & 3] < (y - (y0 - 6)) * 2.6) {
            g.px(x, y, bands[i].$2);
          }
        }
      }
    }
  }
  for (var i = 0; i < 26; i++) {
    g.px(
      hash2(i, 5) % w.toInt(),
      hash2(i, 6) % (h * 0.75).toInt(),
      i % 3 == 0 ? _starB : _starA,
    );
  }
  // Mond, doppelt groß, mit Schlafgesicht
  for (var r = 0; r < moonRows.length; r++) {
    for (var c = 0; c < moonRows[r].length; c++) {
      final col = _moonPal[moonRows[r][c]];
      if (col != null) g.rect(w - 28 + c * 2, 4 + r * 2, 2, 2, col);
    }
  }
  g.rect(w - 23, 14, 2, 1, hex('#2b2420'));
  for (var x = 0; x < w; x++) {
    final hgt = (6 + sin(x / 7) * 3 + sin(x / 3.1) * 1.5).round();
    g.rect(x, h - hgt, 1, hgt, _cloud);
    g.px(x, h - hgt, x % 5 == 0 ? _white : _cloudD);
    g.rect(x, h - 2, 1, 2, _cloudL);
  }
}

void driftingClouds(Px g, double w, double t) {
  for (final (x0, y, sp) in [(10.0, 8.0, 0.6), (80.0, 14.0, 0.4)]) {
    final x = ((x0 + t * sp * 4) % (w + 30)) - 20;
    g.image(cloudSprite.image, x.roundToDouble(), y);
  }
}

void twinkle(Px g, double w, double h, double t) {
  for (var i = 0; i < 8; i++) {
    if (sin(t * 2.2 + i * 1.7) > 0.6) {
      sparkle(
        g,
        hash2(i, 15) % w.toInt(),
        4 + hash2(i, 16) % (h * 0.7).toInt(),
        true,
      );
    }
  }
}

/// Rote Banderole für Überschriften.
void ribbon(Px g, double x, double y, double w) {
  final red = hex('#b8443f');
  g.rect(x - 6, y + 2, 7, 12, red);
  g.rect(x + w - 1, y + 2, 7, 12, red);
  g.px(x - 6, y + 7, _night0);
  g.px(x - 5, y + 8, _night0);
  g.px(x + w + 5, y + 7, _night0);
  g.px(x + w + 4, y + 8, _night0);
  g.rect(x, y, w, 15, inkC);
  g.rect(x + 1, y + 1, w - 2, 13, hex('#b8443f')); // R1-08: 4,84 : 1 mit Creme
  g.rect(x + 1, y + 1, w - 2, 1, hex('#c9564f'));
  g.rect(x + 1, y + 12, w - 2, 2, red);
}

/// Pergament-Karte, ausgewählt mit goldenem Rand.
void card(Px g, double x, double y, double w, double h, bool selected) {
  g.rect(x, y, w, h, selected ? goldC : inkC);
  g.rect(x + 1, y + 1, w - 2, h - 2, selected ? goldDC : hex('#8a5a32'));
  g.rect(x + 2, y + 2, w - 4, h - 4, inkC);
  g.rect(x + 3, y + 3, w - 6, h - 6, parchC);
  g.rect(x + 3, y + 3, w - 6, 1, beigeC);
  for (var i = 0; i < 18; i++) {
    g.px(
      x + 4 + hash2(i + x.toInt(), y.toInt()) % (w - 8).toInt(),
      y + 4 + hash2(i, (x + y).toInt()) % (h - 8).toInt(),
      parchDC,
    );
  }
}

void stepDots(Px g, int n, int of, double w, double y) {
  final x0 = ((w - (of * 6 + (of - 1) * 5)) / 2).roundToDouble();
  for (var i = 0; i < of; i++) {
    final x = x0 + i * 11;
    g.rect(x, y, 6, 6, inkC);
    g.rect(x + 1, y + 1, 4, 4, i < n ? goldC : _dotOff);
  }
}

/// Knopf (`button()` aus v7). [disabled] zeigt ihn blass.
void pixelButton(
  Px g,
  double x,
  double y,
  double w,
  double h, {
  bool pressed = false,
  bool disabled = false,
  String? fill,
}) {
  g.rect(x, y, w, h, disabled ? hex('#6b6259') : _btnEdge);
  final f = disabled
      ? hex('#bdb3a7')
      : fill != null
      ? hex(fill)
      : (pressed ? beigeDC : beigeC);
  g.rect(x + 1, y + 1, w - 2, h - 2, f);
  if (!pressed) {
    g.rect(x + 1, y + 1, w - 2, 1, disabled ? hex('#d8cfc4') : _white);
    g.rect(x + 1, y + h - 3, w - 2, 2, disabled ? hex('#8f857a') : bevelC);
  } else {
    g.rect(x + 1, y + 1, w - 2, 2, bevelC);
  }
}

/// Holz-Knopf mit Hintergrund (ux-spec 8.4): Rahmen 1 px, Fläche, Glanz
/// oben, Schatten unten 2 px. Gedrückt: Fläche 2 px nach unten, kein
/// Schatten. [fill]/[rand]/[schatten]/[glanz] sind Hex-Werte.
void holzKnopf(
  Px g,
  double x,
  double y,
  double w,
  double h, {
  required String fill,
  required String rand,
  required String schatten,
  String? glanz,
  bool pressed = false,
  bool disabled = false,
}) {
  g.rect(x, y, w, h, hex(disabled ? '#8f857a' : rand));
  final f = hex(disabled ? '#d9d0c0' : fill);
  if (pressed) {
    g.rect(x + 1, y + 3, w - 2, h - 4, f);
    return;
  }
  g.rect(x + 1, y + 1, w - 2, h - 2, f);
  if (glanz != null && !disabled) g.rect(x + 1, y + 1, w - 2, 1, hex(glanz));
  g.rect(x + 1, y + h - 3, w - 2, 2, hex(disabled ? '#bdb3a7' : schatten));
}

/// Blinkende Auswahl-Klammern an den Ecken.
void brackets(Px g, double x, double y, double w, double h, double t) {
  final col = (t * 2.5).floor().isEven ? goldC : hex('#fff6c2');
  for (final (cx, cy, sx, sy) in [
    (x - 2, y - 2, 1, 1),
    (x + w + 1, y - 2, -1, 1),
    (x - 2, y + h + 1, 1, -1),
    (x + w + 1, y + h + 1, -1, -1),
  ]) {
    for (var i = 0; i < 5; i++) {
      g.px(cx + i * sx, cy, col);
      g.px(cx, cy + i * sy, col);
    }
  }
}

void glyph(Px g, List<String> map, double x, double y, String color) {
  final c = hex(color);
  for (var r = 0; r < map.length; r++) {
    for (var col = 0; col < map[r].length; col++) {
      if (map[r][col] == '#') g.px(x + col, y + r, c);
    }
  }
}

const arrowRight = ['#...', '##..', '###.', '####', '###.', '##..', '#...'];
const arrowLeft = ['...#', '..##', '.###', '####', '.###', '..##', '...#'];
const heart = ['.#.#.', '#####', '#####', '.###.', '..#..'];
const question = ['.##.', '#..#', '..#.', '.#..', '....', '.#..'];

/// Nebelpfütze, aus der Grummel steigt (ux-spec 8.3.1: Regenbogen-Nebel,
/// ohne Bewegung). [phase] ist ein Index in [nebelPhasen]: Rosa/Koralle auf
/// A1, Mint/Türkis im Intro und beim Taufen.
void fogPuddle(Px g, double cx, double y, double w, {int phase = nebelMint}) {
  final p = nebelPhasen[phase.clamp(0, nebelPhasen.length - 1)];
  final fuellung = p.fuellung, kante = p.kante;
  for (var yy = 0; yy < 8; yy++) {
    for (var xx = -w; xx <= w; xx++) {
      final d = pow(xx / w, 2) + pow((yy - 3) / 4, 2);
      if (d > 1) continue;
      if (d < 0.5) {
        g.px(cx + xx, y + yy, fuellung);
      } else if (bayer[(y + yy).toInt() & 3][(cx + xx).toInt() & 3] <
          (1 - d) * 22) {
        g.px(cx + xx, y + yy, d > 0.8 ? kante : fuellung);
      }
    }
  }
}

/// Text-Feld-Rahmen (beige, wie im Mockup).
void textField(Px g, double x, double y, double w, double h) {
  g.rect(x, y, w, h, inkC);
  g.rect(x + 1, y + 1, w - 2, h - 2, beigeC);
  g.rect(x + 1, y + 1, w - 2, 1, _white);
}
