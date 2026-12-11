// Grafik der vier neuen Minigames (UX-Spec (Vault) 8.1): Schiebepuzzle-Bilder,
// Memory-Motive und erweiterte Wort-Bilder. Alles in Spielpalette, jede Figur
// mit dunklem Umriss.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flutter/painting.dart';

final _umriss = hex(out);

/// Bild-Hinweis fürs Wortraten, erweitert um Hase, Vogel und Kerze.
PixelSprite? wortBild(String? key) => switch (key) {
  'bunny' => bunnySprite,
  'bird' => birdSprite,
  'candle' => candleLit,
  _ => wordPicture(key),
};

/// Gefüllte Ellipse mit 1 px Umriss, Mittelpunkt ([cx], [cy]).
void ellipse(
  Px g,
  double cx,
  double cy,
  double rx,
  double ry,
  Color fill, {
  Color? rand,
}) {
  void fuelle(double rx, double ry, Color c) {
    for (var dy = -ry.floor(); dy <= ry.floor(); dy++) {
      final k = 1 - (dy * dy) / (ry * ry + 0.001);
      if (k < 0) continue;
      final w = (rx * sqrt(k)).floor();
      g.rect(cx - w, cy + dy, 2 * w + 1, 1, c);
    }
  }

  fuelle(rx + 1, ry + 1, rand ?? _umriss);
  fuelle(rx, ry, fill);
}

// ------------------------------------------------------------ Memory-Motive

/// Zeichnet Motiv [motiv] (0–17, siehe `memoryMotive`) mittig bei
/// ([cx], [cy]) in einen Kasten von etwa 14 × 14 px.
void zeichneMemoryMotiv(Px g, int motiv, double cx, double cy) {
  PixelSprite? sprite;
  switch (motiv) {
    case 0:
      sprite = symbolSprites[0];
    case 1:
      sprite = starSprite;
    case 2:
      sprite = mushSprite;
    case 3:
      sprite = symbolSprites[4];
    case 4:
      sprite = symbolSprites[2];
    case 5:
      sprite = ballSprite;
    case 8:
      sprite = sheepSprite;
    case 9:
      sprite = owlSprite;
    case 10:
      sprite = hedgehogSprite;
    case 11:
      sprite = duckSprite;
    case 12:
      sprite = candleLit;
  }
  if (sprite != null) {
    g.image(
      sprite.image,
      (cx - sprite.width / 2).roundToDouble(),
      (cy - sprite.height / 2).roundToDouble(),
    );
    return;
  }
  final x = cx - 7, y = cy - 7; // linke obere Ecke des 14×14-Kastens
  switch (motiv) {
    case 6: // Blume
      g.rect(x + 6, y + 8, 2, 6, _umriss);
      g.rect(x + 6.5, y + 8, 1, 6, hex('#5fb878'));
      for (final (dx, dy) in [(3, 5), (11, 5), (7, 2), (7, 8)]) {
        ellipse(g, x + dx, y + dy, 2, 2, hex('#ff8fb0'));
      }
      ellipse(g, x + 7, y + 5, 2, 2, hex('#ffd25e'));
    case 7: // Fisch
      ellipse(g, x + 6, y + 7, 5, 3, hex('#ff9a5c'));
      g.rect(x + 11, y + 4, 1, 7, _umriss);
      g.rect(x + 12, y + 3, 2, 9, _umriss);
      g.rect(x + 12, y + 4, 1, 7, hex('#ffb878'));
      g.px(x + 3, y + 6, hex('#ffffff'));
      g.px(x + 3, y + 7, _umriss);
      g.rect(x + 6, y + 5, 2, 1, hex('#ffd25e'));
    case 13: // Ballon
      ellipse(g, x + 7, y + 5, 4, 5, hex('#e0605a'));
      g.px(x + 5, y + 3, hex('#ffb3a8'));
      g.px(x + 5, y + 4, hex('#ffb3a8'));
      g.rect(x + 6, y + 11, 2, 1, _umriss);
      g.px(x + 7, y + 12, _umriss);
      g.px(x + 6, y + 13, _umriss);
    case 14: // Krebs
      ellipse(g, x + 7, y + 8, 4, 3, hex('#e0605a'));
      ellipse(g, x + 2, y + 4, 2, 2, hex('#e0605a'));
      ellipse(g, x + 12, y + 4, 2, 2, hex('#e0605a'));
      g.rect(x + 3, y + 6, 1, 2, _umriss);
      g.rect(x + 10, y + 6, 1, 2, _umriss);
      g.px(x + 6, y + 7, hex('#ffffff'));
      g.px(x + 8, y + 7, hex('#ffffff'));
      for (final dx in [3, 5, 8, 10]) {
        g.px(x + dx, y + 12, _umriss);
      }
    case 15: // Schildkröte
      ellipse(g, x + 6, y + 7, 5, 3, hex('#5fb878'));
      ellipse(g, x + 12, y + 7, 2, 2, hex('#8fe0a2'));
      g.px(x + 12, y + 6, _umriss);
      g.rect(x + 3, y + 10, 2, 2, _umriss);
      g.rect(x + 8, y + 10, 2, 2, _umriss);
      for (final dx in [3, 6, 8]) {
        g.px(x + dx, y + 6, hex('#3fae5f'));
        g.px(x + dx + 1, y + 8, hex('#3fae5f'));
      }
    case 16: // Bonbon
      g.rect(x, y + 4, 4, 6, _umriss);
      g.rect(x + 10, y + 4, 4, 6, _umriss);
      g.rect(x + 1, y + 5, 3, 4, hex('#ffd25e'));
      g.rect(x + 10, y + 5, 3, 4, hex('#ffd25e'));
      ellipse(g, x + 7, y + 7, 3, 3, hex('#ff8fb0'));
      g.px(x + 6, y + 5, hex('#ffffff'));
      g.px(x + 7, y + 7, hex('#ffffff'));
      g.px(x + 8, y + 9, hex('#ffffff'));
    default: // 17: Gummibär
      ellipse(g, x + 4, y + 2, 1, 1, hex('#ff9a5c'));
      ellipse(g, x + 10, y + 2, 1, 1, hex('#ff9a5c'));
      ellipse(g, x + 7, y + 4, 3, 3, hex('#ff9a5c'));
      ellipse(g, x + 7, y + 10, 3, 3, hex('#ff9a5c'));
      g.rect(x + 3, y + 8, 2, 2, hex('#ff9a5c'));
      g.rect(x + 9, y + 8, 2, 2, hex('#ff9a5c'));
      g.px(x + 6, y + 4, _umriss);
      g.px(x + 8, y + 4, _umriss);
      g.px(x + 7, y + 6, hex('#ffd0a8'));
  }
}

// ------------------------------------------------------ Schiebepuzzle-Bilder

/// Kantenlänge der Schiebepuzzle-Bilder.
const schiebeBildGroesse = 108;

final _bildCache = <int, ui.Image>{};

/// Das Bild [bild] (0–5) als fertig gezeichnetes Pixelbild 108 × 108.
ui.Image schiebeBild(int bild) => _bildCache.putIfAbsent(bild % 6, () {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  final g = Px(canvas);
  _szene(g, bild % 6);
  g.flush();
  return rec.endRecording().toImageSync(schiebeBildGroesse, schiebeBildGroesse);
});

/// Dither-Band: füllt [y0, y1) in [a], mit Übergang zu [b] in den letzten
/// 8 Zeilen.
void _band(Px g, double y0, double y1, Color a, Color b) {
  g.rect(0, y0, 108, y1 - y0, a);
  for (var y = (y1 - 8).floor(); y < y1; y++) {
    for (var x = 0; x < 108; x++) {
      if (bayer[y & 3][x & 3] < (y - (y1 - 8) + 1) * 2) g.px(x, y, b);
    }
  }
}

void _skaliert(Px g, double x, double y, double k, void Function() zeichne) {
  g.flush();
  g.canvas.save();
  g.canvas.translate(x, y);
  g.canvas.scale(k);
  zeichne();
  g.flush();
  g.canvas.restore();
}

void _sprite(Px g, PixelSprite s, double x, double y, double k) =>
    g.image(s.image, x, y, scale: k);

void _sterne(Px g, int saat, int n, double hoehe) {
  for (var i = 0; i < n; i++) {
    g.px(
      hash2(i, saat) % 108,
      hash2(i, saat + 1) % hoehe.toInt(),
      i.isEven ? hex('#fff6c2') : hex('#9fb7d4'),
    );
  }
}

void _szene(Px g, int bild) {
  switch (bild) {
    case 0: // Wolkenwiese
      _band(g, 0, 50, hex('#a9cdf0'), hex('#cfe6f8'));
      g.rect(0, 50, 108, 58, hex('#cfe6f8'));
      ellipse(g, 88, 18, 8, 8, hex('#ffe07a'));
      for (final (x, y, r) in [(24, 20, 9), (58, 34, 11), (94, 52, 8)]) {
        ellipse(g, x.toDouble(), y.toDouble(), r + 6, r.toDouble(), hex('#ffffff'));
      }
      ellipse(g, 30, 118, 70, 38, hex('#7fc47a'));
      ellipse(g, 90, 124, 50, 30, hex('#5fa872'));
      _sprite(g, sheepSprite, 36, 64, 3);
      for (var i = 0; i < 12; i++) {
        g.px(6 + hash2(i, 3) % 96, 86 + hash2(i, 4) % 20, i.isEven ? hex('#ffd25e') : hex('#ff8fb0'));
      }
    case 1: // Spielzimmer
      g.rect(0, 0, 108, 78, hex('#f0d9a8'));
      g.rect(0, 78, 108, 30, hex('#c98a3c'));
      for (var x = 0; x < 108; x += 18) {
        g.rect(x, 78, 1, 30, hex('#a8702c'));
      }
      g.rect(8, 8, 34, 38, hex('#8d6136'));
      g.rect(10, 10, 30, 34, hex('#22405c'));
      g.rect(24, 10, 2, 34, hex('#8d6136'));
      _sprite(g, symbolSprites[0], 12, 14, 1.5);
      _sterne(g, 7, 6, 30);
      g.rect(54, 52, 48, 4, hex('#8d6136'));
      _sprite(g, teddySprite, 60, 20, 2.6);
      _sprite(g, ballSprite, 16, 70, 2.4);
      for (final (x, y, c) in [(60, 90, '#e0605a'), (74, 90, '#ffd25e'), (67, 78, '#5fb878')]) {
        g.rect(x.toDouble(), y.toDouble(), 12, 12, _umriss);
        g.rect(x + 1.0, y + 1.0, 10, 10, hex(c));
      }
    case 2: // Unterwasser
      _band(g, 0, 40, hex('#4b8fcf'), hex('#3a75ad'));
      _band(g, 40, 90, hex('#3a75ad'), hex('#2c5470'));
      g.rect(0, 90, 108, 18, hex('#e3cc9a'));
      for (final x in [10.0, 30.0, 88.0]) {
        for (var y = 60; y < 92; y++) {
          g.rect(x + (sin(y / 4 + x) * 2).round(), y.toDouble(), 3, 1, hex('#3fae5f'));
        }
      }
      _skaliert(g, 34, 28, 3, () => zeichneMemoryMotiv(g, 7, 7, 7));
      _skaliert(g, 66, 60, 2, () => zeichneMemoryMotiv(g, 15, 7, 7));
      for (final (x, y) in [(70, 20), (74, 12), (20, 30), (24, 50), (96, 40)]) {
        ellipse(g, x.toDouble(), y.toDouble(), 2, 2, hex('#cfe6f8'));
      }
    case 3: // Süßigkeitenwald
      _band(g, 0, 60, hex('#f9c6d8'), hex('#ffdfe9'));
      g.rect(0, 60, 108, 48, hex('#ffdfe9'));
      g.rect(0, 84, 108, 24, hex('#ffb27a'));
      for (var i = 0; i < 4; i++) {
        final x = 14.0 + i * 26;
        g.rect(x, 40, 3, 50, hex('#8d6136'));
        final c = [hex('#e0605a'), hex('#ffd25e'), hex('#5fb878'), hex('#ff8fb0')][i];
        ellipse(g, x + 1, 32, 10, 10, c);
        for (var a = 0; a < 6; a++) {
          g.px(x + 1 + cos(a + i) * (a + 1), 32 + sin(a + i) * (a + 1), hex('#ffffff'));
        }
      }
      for (final x in [8.0, 62.0, 96.0]) {
        g.rect(x, 74, 4, 14, _umriss);
        g.rect(x + 1, 75, 2, 12, hex('#ffffff'));
        g.px(x + 1, 78, hex('#e0605a'));
        g.px(x + 2, 82, hex('#e0605a'));
      }
      _skaliert(g, 40, 70, 2, () => zeichneMemoryMotiv(g, 16, 7, 7));
    case 4: // Begleiter
      _band(g, 0, 50, hex('#22405c'), hex('#2c5470'));
      g.rect(0, 50, 108, 58, hex('#2c5470'));
      _sterne(g, 11, 14, 60);
      g.rect(0, 84, 108, 24, hex('#5fa872'));
      _sprite(g, dogSprite, 6, 56, 2.6);
      _sprite(g, teddySprite, 40, 52, 2.6);
      _sprite(g, robotSprite, 72, 52, 2.6);
    default: // Grummel
      _band(g, 0, 60, hex('#1a2d45'), hex('#22405c'));
      g.rect(0, 60, 108, 48, hex('#22405c'));
      _sterne(g, 5, 18, 70);
      _sprite(g, symbolSprites[0], 78, 8, 2);
      g.rect(0, 92, 108, 16, hex('#2c5470'));
      ellipse(g, 54, 64, 28, 26, hex('#6b7599'), rand: hex('#2b2420'));
      ellipse(g, 30, 42, 6, 6, hex('#6b7599'));
      ellipse(g, 78, 42, 6, 6, hex('#6b7599'));
      for (final x in [42.0, 66.0]) {
        ellipse(g, x, 56, 8, 9, hex('#ffffff'));
        ellipse(g, x, 58, 5, 6, hex('#ffd25e'));
        g.rect(x - 1, 57, 3, 4, _umriss);
        g.rect(x - 2, 54, 2, 2, hex('#ffffff'));
      }
      g.rect(46, 76, 16, 2, hex('#5b2a3a'));
      g.rect(44, 74, 2, 2, hex('#5b2a3a'));
      g.rect(62, 74, 2, 2, hex('#5b2a3a'));
      ellipse(g, 32, 72, 3, 2, hex('#ff9f9f'));
      ellipse(g, 76, 72, 3, 2, hex('#ff9f9f'));
  }
}
