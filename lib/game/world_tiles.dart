// Kacheln, Kartenrand und Hintergrund für Welt 3 (Unterwasser-Traum) und
// Welt 4 (Süßigkeitenwald). Hex-Werte stehen 1:1 in UX-Spec (Vault: 2_PROJEKTE/Coding-Projekte/Dreamfall/Dreamfall – UX-Spec.md) 5.1/5.2.
// Regeln aus den Mockups: Wand mit hoher Vorderkante, Boden ruhiger als die
// Wände, eine Wandfarbe plus seltener Akzent (höchstens 1 von 8, nie
// nebeneinander).

import 'dart:math';
import 'dart:ui' show Color;

import 'package:dreamfall/pixel/px.dart';

// ------------------------------------------------------------ Paletten

/// Farben einer Wandkachel (Deckfläche, Glanz, Seite, Vorderkante).
class WallPalette {
  const WallPalette({
    required this.top,
    required this.hi,
    required this.side,
    required this.front,
    required this.frontLo,
    required this.outline,
  });

  final Color top;
  final Color hi;
  final Color side;
  final Color front;
  final Color frontLo;
  final Color outline;
}

final korallenWand = WallPalette(
  top: hex('#e46d54'),
  hi: hex('#f79c7f'),
  side: hex('#c9533f'),
  front: hex('#a23c30'),
  frontLo: hex('#7d2d25'),
  outline: hex('#3b1d1f'),
);
final seetangWand = WallPalette(
  top: hex('#4aa677'),
  hi: hex('#7fd0a0'),
  side: hex('#348a5f'),
  front: hex('#266b49'),
  frontLo: hex('#1b4f35'),
  outline: hex('#3b1d1f'),
);
final lebkuchenWand = WallPalette(
  top: hex('#a8643a'),
  hi: hex('#c98458'),
  side: hex('#8e5030'),
  front: hex('#6e3c22'),
  frontLo: hex('#4f2a17'),
  outline: hex('#2e1a10'),
);
final gummiWand = WallPalette(
  top: hex('#e0605a'),
  hi: hex('#f08a82'),
  side: hex('#b8443f'),
  front: hex('#8f2f2b'),
  frontLo: hex('#6a211f'),
  outline: hex('#2e1a10'),
);

// Boden: Schachbrett A/B, Schlagschatten (Hex siehe Spec)
const sandA = '#efdcae', sandB = '#e8d3a0';
const zuckerA = '#f6e7c9', zuckerB = '#f2dfbc';
const sandSchatten = '#bfa56c', zuckerSchatten = '#d3b88a';
const unterwasserRand = '#14343a', suesswaldRand = '#3b2418';

// ------------------------------------------------------------ Akzent-Wand

bool _akzentRoh(int r, int c) => hash2(r * 7 + 1, c * 13 + 2) % 8 == 0;

/// Akzent-Wand: höchstens 1 von 8 Kacheln und nie neben einer anderen.
bool istAkzentWand(int r, int c) =>
    _akzentRoh(r, c) &&
    !_akzentRoh(r, c - 1) &&
    !_akzentRoh(r, c + 1) &&
    !_akzentRoh(r - 1, c) &&
    !_akzentRoh(r + 1, c);

// ------------------------------------------------------------ Boden

/// Schachbrett mit 8-px-Feldern, in Weltkoordinaten (läuft über Kacheln durch).
void _schachbrett(Px g, double x, double y, Color a, Color b) {
  for (var by = 0; by < 2; by++) {
    for (var bx = 0; bx < 2; bx++) {
      final chk =
          ((((x + bx * 8).toInt() >> 3) + ((y + by * 8).toInt() >> 3)) & 1) ==
          1;
      g.rect(x + bx * 8, y + by * 8, 8, 8, chk ? a : b);
    }
  }
}

/// Sand: höchstens 2 Details je Kachel (Rippel, Lichtfleck, Korn).
void floorSand(Px g, double x, double y, int r, int c) {
  _schachbrett(g, x, y, hex(sandA), hex(sandB));
  final h = hash2(r * 31 + 7, c * 17 + 3);
  final ripple = hex('#d9c28a');
  var details = 0;
  if ((r + 2 * c) % 4 == 0) {
    // Lichtfleck „jede 4. Kachel“ (Wasserlicht, 3 px)
    final lx = x + 3 + (h >> 4) % 9, ly = y + 3 + (h >> 8) % 9;
    g.rect(lx, ly, 3, 1, hex('#fbeec8'));
    details++;
  }
  if ((h >> 3) % 3 != 0) {
    final rx = x + 2 + (h >> 5) % 8, ry = y + 4 + (h >> 9) % 8;
    g.rect(rx, ry, 4, 1, ripple);
    g.px(rx - 1, ry + 1, ripple);
    details++;
  }
  if (details < 2 && (h >> 6) % 4 == 0) {
    final rx = x + 2 + (h >> 12) % 8, ry = y + 10 + (h >> 14) % 4;
    g.rect(rx, ry, 3, 1, ripple);
    details++;
  }
  if (details < 2 && (h >> 9) % 5 == 0) {
    g.px(x + 2 + (h >> 7) % 12, y + 2 + (h >> 11) % 12, hex('#cdb47a'));
  }
}

/// Zuckerboden: Streusel höchstens 1 je Kachel (jede 3. Kachel), Korn selten.
void floorZucker(Px g, double x, double y, int r, int c) {
  _schachbrett(g, x, y, hex(zuckerA), hex(zuckerB));
  final h = hash2(r * 29 + 5, c * 19 + 11);
  if ((r + c) % 3 == 0) {
    final col = [hex('#e9b7b0'), hex('#cfe3b0'), hex('#fff3a0')][(h >> 3) % 3];
    final sx = x + 2 + (h >> 5) % 11, sy = y + 3 + (h >> 9) % 10;
    g.rect(sx, sy, 2, 1, col);
  }
  if ((h >> 8) % 4 == 0) {
    g.px(x + 2 + (h >> 12) % 12, y + 2 + (h >> 16) % 12, hex('#ffffff'));
  }
}

// ------------------------------------------------------------ Wände

/// Wandkachel mit hoher Vorderkante (8 px) und Umriss.
void _wandPlatte(Px g, double x, double y, bool down, WallPalette p) {
  g.rect(x, y, 16, 16, p.outline);
  final fh = down ? 7 : 14;
  g.rect(x + 1, y + 1, 14, fh, p.top);
  g.rect(x + 1, y + 1, 14, 1, p.hi);
  g.rect(x + 1, y + 1, 1, fh, p.hi);
  g.rect(x + 14, y + 2, 1, fh - 1, p.side);
  if (down) {
    g.rect(x + 1, y + 8, 14, 7, p.front);
    g.rect(x + 1, y + 8, 14, 1, p.outline);
    g.rect(x + 1, y + 13, 14, 2, p.frontLo);
  }
}

/// Koralle: orange-rote Wand mit 2–3 Poren; Akzent = Seetang-Block.
void wallKoralle(
  Px g,
  double x,
  double y,
  bool down,
  int r,
  int c, {
  bool akzentErlaubt = true,
}) {
  final akzent = akzentErlaubt && istAkzentWand(r, c);
  _wandPlatte(g, x, y, down, akzent ? seetangWand : korallenWand);
  if (akzent) return;
  final h = hash2(r + 3, c * 5 + 1);
  final pore = hex('#b8452f');
  final maxY = down ? 6 : 12;
  for (var i = 0; i < 2 + h % 2; i++) {
    final px = x + 3 + (h >> (i * 4 + 2)) % 9;
    final py = y + 3 + (h >> (i * 3 + 5)) % maxY.clamp(1, 12);
    if (py < y + (down ? 8 : 15)) g.px(px, py, pore);
  }
}

/// Lebkuchen: braune Wand, jede 6. Kachel 1–2 Zuckerperlen; Akzent = Gummi.
void wallLebkuchen(
  Px g,
  double x,
  double y,
  bool down,
  int r,
  int c, {
  bool akzentErlaubt = true,
}) {
  final akzent = akzentErlaubt && istAkzentWand(r, c);
  _wandPlatte(g, x, y, down, akzent ? gummiWand : lebkuchenWand);
  if (akzent) return;
  final h = hash2(r * 3 + 9, c * 11 + 4);
  if ((r + c * 2) % 6 == 0) {
    g.px(x + 4 + h % 6, y + 3 + (h >> 4) % 3, hex('#e0605a'));
    if ((h >> 8).isOdd) {
      g.px(x + 9 + (h >> 10) % 3, y + 3 + (h >> 12) % 3, hex('#ffd25e'));
    }
  }
}

// ------------------------------------------------------------ Kartenrand

/// Seeboden links, rechts und unter dem Labyrinth: Sandrippel, Kiesel, Tang.
void marginUnterwasser(
  Px g,
  double sky,
  double w,
  double h,
  double left,
  double right,
  double mazeBottom,
) {
  g.rect(0, sky, w, h - sky, hex(unterwasserRand));
  final ripple = hex('#1b4a50'), pebble = hex('#2a6a70');
  final tang = hex('#1f5f40'), tangHi = hex('#2e8b57');
  for (var ty = sky; ty < h; ty += 16) {
    for (var tx = 0.0; tx < w; tx += 16) {
      final cx = tx + 8, cy = ty + 8;
      final inMaze = cx > left - 2 && cx < right + 1 && cy < mazeBottom + 1;
      if (inMaze) continue;
      final k = hash2(tx.toInt() * 3 + 1, ty.toInt() * 5 + 2);
      g.rect(tx + 2 + k % 6, ty + 5 + (k >> 3) % 6, 5, 1, ripple);
      if (k % 4 == 1) {
        final px = tx + 3 + (k >> 6) % 9, py = ty + 4 + (k >> 9) % 8;
        g.rect(px, py, 2, 1, pebble);
        g.px(px, py + 1, pebble);
      }
      if (k % 5 == 0) {
        // kleiner Tangbusch
        final bx = tx + 4 + (k >> 7) % 6, by = ty + 3;
        for (var i = 0; i < 3; i++) {
          final hh = 5 + (k >> (i + 2)) % 4;
          g.rect(bx + i * 2, by + 9 - hh, 1, hh, i == 1 ? tangHi : tang);
        }
      }
    }
  }
}

/// Schokoboden mit Waffelfugen und Streuseln.
void marginSuesswald(
  Px g,
  double sky,
  double w,
  double h,
  double left,
  double right,
  double mazeBottom,
) {
  g.rect(0, sky, w, h - sky, hex(suesswaldRand));
  final fuge = hex('#2e1a10'), keks = hex('#4a2f1b');
  final streusel = [hex('#e9b7b0'), hex('#cfe3b0'), hex('#fff3a0')];
  for (var ty = sky; ty < h; ty += 16) {
    for (var tx = 0.0; tx < w; tx += 16) {
      final cx = tx + 8, cy = ty + 8;
      final inMaze = cx > left - 2 && cx < right + 1 && cy < mazeBottom + 1;
      if (inMaze) continue;
      final k = hash2(tx.toInt() * 5 + 3, ty.toInt() * 7 + 1);
      // Schoko-Waffel: helleres Feld, dunkle Fuge unten und rechts
      g.rect(tx + 1, ty + 1, 13, 13, keks);
      g.rect(tx, ty + 15, 16, 1, fuge);
      g.rect(tx + 15, ty, 1, 16, fuge);
      g.rect(tx + 1, ty + 1, 13, 1, hex('#553523'));
      if (k % 3 == 0) {
        final sx = tx + 3 + (k >> 4) % 9, sy = ty + 4 + (k >> 8) % 8;
        g.rect(sx, sy, 2, 1, streusel[(k >> 12) % 3]);
      }
    }
  }
}

// ------------------------------------------------------------ Hintergrund

/// Drei Bänder mit Bayer-Dithering im Übergang (wie der Nachthimmel).
void skyBands(Px g, double w, double sky, List<(int, Color)> bands) {
  for (var y = 0; y < sky; y++) {
    var col = bands[0].$2;
    for (var i = 0; i < bands.length; i++) {
      if (y >= bands[i].$1) col = bands[i].$2;
    }
    g.rect(0, y, w, 1, col);
    for (var i = 1; i < bands.length; i++) {
      final y0 = bands[i].$1;
      if (y >= y0 - 6 && y < y0) {
        for (var x = 0; x < w; x++) {
          if (bayer[y & 3][x & 3] < (y - (y0 - 6)) * 2.6) {
            g.px(x, y, bands[i].$2);
          }
        }
      }
    }
  }
}

final unterwasserBaender = [
  (0, hex('#0e3b43')),
  (44, hex('#135058')),
  (80, hex('#1a6a6e')),
];
final suesswaldBaender = [
  (0, hex('#2b1c14')),
  (44, hex('#3d2a1c')),
  (80, hex('#553a24')),
];

/// Wasser: Leuchtplankton-Punkte und Riff-Silhouette am unteren Rand.
void skyUnterwasser(Px g, double w, double sky) {
  skyBands(g, w, sky, unterwasserBaender);
  final n = (w * sky / 420).round();
  for (var i = 0; i < n; i++) {
    final c = i % 3 == 0 ? hex('#fff6c2') : hex('#2a8a88');
    g.px(hash2(i, 5) % w.toInt(), 10 + hash2(i, 6) % (sky.toInt() - 30), c);
  }
  // Riff/Seeboden am unteren Rand, hinter der obersten Wand
  final riff = hex('#14343a'), riffHi = hex('#1b4a50');
  final tang = hex('#1b4f35');
  for (var x = 0; x < w; x++) {
    final hgt = (8 + sin(x / 7) * 3 + sin(x / 3.1) * 1.5).round();
    g.rect(x, sky - hgt, 1, hgt, riff);
    g.px(x, sky - hgt, x % 5 == 0 ? riffHi : riff);
    if (hash2(x ~/ 6, 77) % 5 == 0 && x % 6 < 2) {
      g.rect(x, sky - hgt - 4, 1, 4, tang);
    }
  }
}

/// Karamell-Himmel: Zuckerperlen-Sterne und Lebkuchenhaus-Silhouette.
void skySuesswald(Px g, double w, double sky) {
  skyBands(g, w, sky, suesswaldBaender);
  final perlen = [hex('#fff3a0'), hex('#ffb3c6'), hex('#a8f0c8')];
  final n = (w * sky / 260).round();
  for (var i = 0; i < n; i++) {
    g.px(
      hash2(i, 5) % w.toInt(),
      hash2(i, 6) % (sky.toInt() - 24),
      perlen[i % 3],
    );
  }
  // Hügel unten (hinter der obersten Wand)
  final hill = hex('#4a2f1b');
  for (var x = 0; x < w; x++) {
    final hgt = (8 + sin(x / 9) * 3 + sin(x / 3.7) * 1.2).round();
    g.rect(x, sky - hgt, 1, hgt, hill);
  }
  final hx = lebkuchenhausX(w);
  _lebkuchenhaus(g, hx, sky - 8);
}

/// Position des Lebkuchenhauses (auch für den Rauch).
double lebkuchenhausX(double w) => (w * 0.28).floorToDouble();

/// Schornstein-Spitze des Hauses (Rauch steigt von hier auf).
(double, double) lebkuchenhausRauch(double w, double sky) =>
    (lebkuchenhausX(w) + 19, sky - 8 - 24);

void _lebkuchenhaus(Px g, double x, double base) {
  final haus = hex('#4a2f1b'), dach = hex('#3b2418'), perle = hex('#6a4528');
  // Wände
  g.rect(x, base - 14, 26, 14, haus);
  // Dach (Treppe)
  for (var i = 0; i < 8; i++) {
    g.rect(x - 2 + i, base - 14 - i, 30 - 2 * i, 1, dach);
  }
  // Schornstein
  g.rect(x + 17, base - 22, 4, 8, haus);
  // Fenster und Tür (heller, warm)
  g.rect(x + 4, base - 9, 4, 4, hex('#7a5430'));
  g.rect(x + 11, base - 9, 4, 9, perle);
  g.rect(x + 19, base - 9, 4, 4, hex('#7a5430'));
  // Zuckerguss-Zacken
  for (var i = 0; i < 26; i += 4) {
    g.rect(x + i, base - 14, 2, 2, perle);
  }
}
