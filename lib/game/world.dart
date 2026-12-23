import 'dart:math';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/aufgaben_plaetze.dart' show zelleUeberDemBett;
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/game/world_tiles.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/world_sprites.dart';

/// Traumwelten: je 4 Level (1–4 Wiese, 5–8 Spielzimmer, 9–12 Unterwasser,
/// 13–16 Süßigkeitenwald), UX-Spec (Vault: 2_PROJEKTE/Coding-Projekte/Dreamfall/Dreamfall – UX-Spec.md) 5.3.
enum DreamWorld {
  wolkenwiese('Wolkenwiese', Music.wiese),
  spielzimmer('Spielzimmer', Music.spielzimmer),
  unterwasser('Unterwasser-Traum', Music.unterwasser),
  suesswald('Süßigkeitenwald', Music.suesswald);

  const DreamWorld(this.label, this.music);

  final String label;

  /// Hintergrundmusik der Welt (Datei `music_<name>.wav`).
  final Music music;

  static DreamWorld forLevel(int level) =>
      values[((level - 1) ~/ 4).clamp(0, values.length - 1).toInt()];

  Color get edge => switch (this) {
    wolkenwiese => hex('#5d9a6a'),
    spielzimmer => hex('#1f2b33'),
    unterwasser => hex(unterwasserRand),
    suesswald => hex(suesswaldRand),
  };

  Color get shadow => switch (this) {
    wolkenwiese => hex('#6aa977'),
    spielzimmer => hex('#c4935c'),
    unterwasser => hex(sandSchatten),
    suesswald => hex(zuckerSchatten),
  };
}

/// Kachel-Raster wie in den Mockups: Zellen und Wände sind je eine
/// 16-px-Kachel. Ränder links/rechts für die Traumbewohner, oben Himmel.
class WorldLayout {
  WorldLayout(this.maze)
    : cols = 2 * maze.width + 1,
      rows = 2 * maze.height + 1;

  final double tile = 16;
  final double side = 40;
  final double sky = 112;
  final double bottom = 96;

  final Maze maze;
  final int cols;
  final int rows;

  double get width => cols * tile + 2 * side;
  double get height => sky + rows * tile + bottom;
  double get mazeLeft => side;
  double get mazeRight => side + cols * tile;
  double get mazeTop => sky;
  double get mazeBottom => sky + rows * tile;

  double tileX(int c) => side + c * tile;
  double tileY(int r) => sky + r * tile;

  /// Mitte einer Zelle (auch für Zwischenpositionen beim Laufen).
  Offset cellCenter(double x, double y) => Offset(
    side + (2 * x + 1) * tile + tile / 2,
    sky + (2 * (maze.height - 1 - y) + 1) * tile + tile / 2,
  );

  (int, int) cellTile(Cell c) => (2 * (maze.height - 1 - c.y) + 1, 2 * c.x + 1);

  bool isFloor(int r, int c) {
    if (r <= 0 || c <= 0 || r >= rows - 1 || c >= cols - 1) return false;
    final cell = Cell((c - 1) ~/ 2, maze.height - 1 - (r - 1) ~/ 2);
    if (r.isOdd && c.isOdd) return true;
    if (r.isOdd && c.isEven) return maze.isOpen(cell, Direction.right);
    if (r.isEven && c.isOdd) return maze.isOpen(cell, Direction.down);
    return false;
  }

  int get doorCol => 2 * maze.exit.x + 1;

  /// Die Tor-Kachel (Zeile, Spalte) zwischen den Zellen `torUnten` und
  /// `torOben`; `null` ohne Tor-Reihe.
  (int, int)? get torKachel {
    final unten = maze.torUnten;
    if (unten == null) return null;
    final (r, c) = cellTile(unten);
    return (r - 1, c);
  }

  /// Die beiden Wandkacheln links und rechts der Tor-Kachel (Pfosten).
  List<(int, int)> get pfosten {
    final t = torKachel;
    return t == null ? const [] : [(t.$1, t.$2 - 1), (t.$1, t.$2 + 1)];
  }

  /// Das Bett steht rechts vom Tor, weil links kein Platz ist.
  bool get bettRechts {
    final c = zelleUeberDemBett(maze);
    return c != null && c.x > maze.torOben!.x;
  }

  /// Obere linke Ecke des Schäfchen-Betts in Welt-Pixeln, `null` ohne Tor. Es
  /// liegt mittig auf der Wandkachel neben dem Pfosten.
  Offset? get bettOrt {
    final c = zelleUeberDemBett(maze);
    if (c == null) return null;
    final (zeile, spalte) = cellTile(c);
    return Offset(tileX(spalte) - 1, tileY(zeile + 1));
  }
}

/// Feste Deko auf dem Boden.
class Decor {
  const Decor(this.type, this.r, this.c);

  final String type;
  final int r;
  final int c;
}

/// Deko, die nur in Sackgassen steht (Spec 5.1/5.2).
const _deadEndDecor = {
  'pond', 'teddy', 'muschel', 'amphore', 'lollipop', 'teich', //
};

List<Decor> placeDecor(WorldLayout l, LevelPlan plan, DreamWorld world) {
  final rng = Random(plan.seed ^ 0xdec0);
  final blocked = <(int, int)>{
    l.cellTile(plan.maze.start),
    l.cellTile(plan.maze.exit),
    for (final c in plan.crystals) l.cellTile(c),
    // Sternchen zuerst: Die Deko weicht ihren Plätzen aus (Stufe 2).
    for (final c in plan.sternchen) l.cellTile(c),
    // Ebenso den Plätzen der Aufgaben (11.1). An der Kreuzung liegt der
    // Lichtkreis der Laterne.
    for (final c in plan.schaefchen) l.cellTile(c),
    if (plan.versteck case final c?) l.cellTile(c),
    for (final laterne in plan.laternen) l.cellTile(laterne.kreuzung),
  };
  final (sr, sc) = l.cellTile(plan.maze.start);

  final deadEnds = <(int, int)>[];
  final floors = <(int, int)>[];
  for (var r = 1; r < l.rows - 1; r++) {
    for (var c = 1; c < l.cols - 1; c++) {
      if (!l.isFloor(r, c) || blocked.contains((r, c))) continue;
      if ((r - sr).abs() + (c - sc).abs() < 2) continue;
      floors.add((r, c));
      if (r.isOdd && c.isOdd) {
        var n = 0;
        for (final (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)]) {
          if (l.isFloor(r + dr, c + dc)) n++;
        }
        if (n == 1) deadEnds.add((r, c));
      }
    }
  }
  deadEnds.shuffle(rng);
  floors.shuffle(rng);

  final types = switch (world) {
    DreamWorld.wolkenwiese => [
      // Keine Deko-Schafe: Ein Kind hielte sie für Schäfchen zum Retten.
      'flowers', 'pond', 'mush', 'flowers', 'mush', 'flowers', 'flowers', //
    ],
    DreamWorld.spielzimmer => ['teddy', 'ball', 'blocks', 'blocks', 'ball', 'blocks'],
    DreamWorld.unterwasser => [
      'seegras', 'muschel', 'seestern', 'blasen', 'amphore', 'faecher', //
      'seegras', 'seestern', 'blasen', 'faecher',
    ],
    DreamWorld.suesswald => [
      'zuckerstange', 'gummi', 'lollipop', 'bonbons', 'teich', 'marshmallow', //
      'gummi', 'bonbons', 'zuckerstange', 'marshmallow',
    ],
  };
  final count = (floors.length * 0.16).round();
  final taken = <(int, int)>{};
  final result = <Decor>[];
  for (var i = 0; i < count; i++) {
    final type = types[i % types.length];
    final pool = _deadEndDecor.contains(type) ? deadEnds : floors;
    final pick = pool.where((p) => !taken.contains(p)).firstOrNull;
    if (pick == null) continue;
    taken.add(pick);
    result.add(Decor(type, pick.$1, pick.$2));
  }
  return result;
}

// ------------------------------------------------------------ Kacheln

void _floorMeadow(Px g, double x, double y, int r, int c) {
  for (var by = 0; by < 2; by++) {
    for (var bx = 0; bx < 2; bx++) {
      final chk =
          ((((x + bx * 8).toInt() >> 3) + ((y + by * 8).toInt() >> 3)) & 1) ==
          1;
      g.rect(
        x + bx * 8,
        y + by * 8,
        8,
        8,
        chk ? hex('#82c68b') : hex('#89cb91'),
      );
    }
  }
  final h = hash2(r * 31 + 7, c * 17 + 3);
  final tuft = hex('#5fa872'), light = hex('#b2e4a9');
  for (var i = 0; i < 3; i++) {
    final tx = x + 2 + ((h >> (i * 5)) % 11),
        ty = y + 3 + ((h >> (i * 7 + 2)) % 10);
    g.px(tx, ty + 1, tuft);
    g.px(tx + 1, ty, tuft);
    g.px(tx + 2, ty + 1, tuft);
    g.px(tx + 1, ty - 1, light);
  }
  if (h % 3 == 0) {
    final fx = x + 3 + (h >> 9) % 9, fy = y + 3 + (h >> 13) % 9;
    final pc = [hex('#ffb3c6'), hex('#fff3a0'), hex('#a8d8ff')][(h >> 3) % 3];
    g.px(fx, fy - 1, pc);
    g.px(fx - 1, fy, pc);
    g.px(fx + 1, fy, pc);
    g.px(fx, fy + 1, pc);
    g.px(fx, fy, hex('#ffcf4a'));
  }
}

void _floorWood(Px g, double x, double y) {
  for (var pr = 0; pr < 2; pr++) {
    final py = y + pr * 8;
    final row = py.toInt() >> 3;
    final hv = hash2(row, 99);
    g.rect(x, py, 16, 7, hv % 2 == 1 ? hex('#e9c08a') : hex('#e3b882'));
    g.rect(x, py + 7, 16, 1, hex('#c4935c'));
    if (hv % 3 == 0) g.rect(x, py, 16, 1, hex('#f3d2a2'));
    final off = hv % 48;
    for (var gx = x.toInt(); gx < x + 16; gx++) {
      if ((gx + off) % 48 == 0) g.rect(gx, py, 1, 7, hex('#c4935c'));
    }
    for (var k = 0; k < 2; k++) {
      final gx = x + ((hv >> (k * 4 + 3)) % 16);
      g.px(gx, py + 3 + k, hex('#d6a874'));
    }
  }
}

void _wallCloud(
  Px g,
  double x,
  double y,
  bool up,
  bool down,
  bool left,
  bool right,
  int r,
  int c,
) {
  final ol = hex('#4d5a78');
  g.rect(x, y, 16, 16, hex('#eef3fc'));
  final h = hash2(r + 11, c + 5);
  final white = hex('#ffffff');
  g.rect(x + 2 + h % 4, y + 2 + (h >> 4) % 3, 4, 2, white);
  g.rect(x + 9 + (h >> 6) % 3, y + 6 + (h >> 8) % 3, 3, 2, white);
  g.rect(x + 4 + (h >> 10) % 6, y + 9, 3, 1, hex('#dbe4f4'));
  if (down) {
    g.rect(x, y + 9, 16, 6, hex('#a9b8d6'));
    g.rect(x, y + 13, 16, 2, hex('#8f9fc2'));
    for (var i = 0; i < 16; i += 4) {
      g.rect(x + i + 1, y + 9, 2, 1, hex('#eef3fc'));
      g.px(x + i, y + 9, ol);
    }
    g.rect(x, y + 15, 16, 1, ol);
  }
  if (left) {
    g.rect(x, y, 1, 16, ol);
    g.px(x + 1, y + 4, ol);
    g.px(x + 1, y + 11, ol);
  }
  if (right) {
    g.rect(x + 15, y, 1, 16, ol);
    g.px(x + 14, y + 4, ol);
    g.px(x + 14, y + 11, ol);
  }
  if (up) {
    g.rect(x, y, 16, 1, ol);
    for (var i = 1; i < 15; i += 5) {
      g.rect(x + i, y - 1, 3, 1, ol);
      g.rect(x + i, y, 3, 1, white);
    }
  }
}

const _glyph = {
  'A': ['###', '#.#', '###', '#.#', '#.#'],
  'B': ['##.', '#.#', '##.', '#.#', '##.'],
  'C': ['###', '#..', '#..', '#..', '###'],
  'Z': ['###', '..#', '.#.', '#..', '###'],
};

void _wallBlock(Px g, double x, double y, bool down, int r, int c) {
  final h = hash2(r * 7 + 1, c * 13 + 2);
  final acc = h % 6 == 0;
  final top = acc ? hex('#f2c14e') : hex('#5aa6c8');
  final hi = acc ? hex('#ffe08a') : hex('#8fcbe4');
  final side = acc ? hex('#d39b2a') : hex('#4890b2');
  final front = acc ? hex('#b07c1c') : hex('#2f6f8f');
  final frontLo = acc ? hex('#8f6214') : hex('#245a75');
  g.rect(x, y, 16, 16, hex('#1f2b33'));
  final fh = down ? 8 : 14;
  g.rect(x + 1, y + 1, 14, fh, top);
  g.rect(x + 1, y + 1, 14, 1, hi);
  g.rect(x + 1, y + 1, 1, fh, hi);
  g.rect(x + 14, y + 2, 1, fh - 1, side);
  if (down) {
    g.rect(x + 1, y + 9, 14, 6, front);
    g.rect(x + 1, y + 9, 14, 1, hex('#1f2b33'));
    g.rect(x + 1, y + 13, 14, 2, frontLo);
  }
  if (h % 3 == 0) {
    final letter = 'ABCZ'[(h >> 4) % 4];
    final gl = _glyph[letter]!;
    final col = acc ? hex('#b8443f') : hex('#fff7e6');
    for (var yy = 0; yy < 5; yy++) {
      for (var xx = 0; xx < 3; xx++) {
        if (gl[yy][xx] == '#') g.px(x + 6 + xx, y + 2 + yy, col);
      }
    }
  }
}

// ------------------------------------------------------- Kartenrand

void _skyBackground(Px g, WorldLayout l) {
  final bands = [
    (0, hex('#1a2d45')),
    (44, hex('#22405c')),
    (80, hex('#2c5470')),
  ];
  final w = l.width;
  for (var y = 0; y < l.sky; y++) {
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
  // Sterne
  final n = (w * l.sky / 260).round();
  for (var i = 0; i < n; i++) {
    final c = i % 3 == 0 ? hex('#fff6c2') : hex('#9fb7d4');
    g.px(hash2(i, 5) % w.toInt(), hash2(i, 6) % (l.sky.toInt() - 20), c);
  }
  // Wolkenboden am unteren Himmelsrand, hinter der obersten Wand
  for (var x = 0; x < w; x++) {
    final hgt = (8 + sin(x / 7) * 3 + sin(x / 3.1) * 1.5).round();
    g.rect(x, l.sky - hgt, 1, hgt, hex('#eef3fc'));
    g.px(x, l.sky - hgt, x % 5 == 0 ? hex('#ffffff') : hex('#dbe4f4'));
    g.rect(x, l.sky - 3, 1, 3, hex('#bfcbe3'));
  }
}

void _marginMeadow(Px g, WorldLayout l) {
  final edge = DreamWorld.wolkenwiese.edge;
  final dark = hex('#4e8a5c'), light = hex('#7cc08a'), bush = hex('#4f8a5d');
  final bushHi = hex('#6fb07d'), bushOl = hex('#3d6e4a');
  g.rect(0, l.sky, l.width, l.rows * l.tile + l.bottom, edge);
  bool inMargin(double x, double y) =>
      x < l.mazeLeft - 2 || x > l.mazeRight + 1 || y > l.mazeBottom + 1;
  for (var ty = l.sky; ty < l.height; ty += 16) {
    for (var tx = 0.0; tx < l.width; tx += 16) {
      if (!inMargin(tx + 8, ty + 8)) continue;
      final h = hash2(tx.toInt() * 3 + 1, ty.toInt() * 5 + 2);
      for (var i = 0; i < 2; i++) {
        final x = tx + 2 + (h >> (i * 6)) % 12,
            y = ty + 3 + (h >> (i * 5 + 3)) % 10;
        g.px(x, y + 1, dark);
        g.px(x + 1, y, dark);
        g.px(x + 2, y + 1, dark);
        g.px(x + 1, y - 1, light);
      }
      if (h % 5 == 0) {
        // kleiner Busch
        final bx = tx + 2 + (h >> 7) % 4, by = ty + 4;
        for (var yy = 0; yy < 9; yy++) {
          for (var xx = 0; xx < 12; xx++) {
            final d = pow((xx - 5.5) / 6, 2) + pow((yy - 4.5) / 4.8, 2);
            if (d > 1) continue;
            final col = d > 0.78 ? bushOl : (xx + yy < 8 ? bushHi : bush);
            g.px(bx + xx, by + yy, col);
          }
        }
        g.px(bx + 4, by + 3, hex('#ffb3c6'));
        g.px(bx + 8, by + 5, hex('#fff3a0'));
      } else if (h % 4 == 1) {
        final pc = [
          hex('#ffb3c6'),
          hex('#fff3a0'),
          hex('#a8d8ff'),
        ][(h >> 3) % 3];
        final fx = tx + 4 + (h >> 9) % 8, fy = ty + 4 + (h >> 12) % 8;
        g.px(fx, fy - 1, pc);
        g.px(fx - 1, fy, pc);
        g.px(fx + 1, fy, pc);
        g.px(fx, fy + 1, pc);
        g.px(fx, fy, hex('#ffcf4a'));
      }
    }
  }
}

void _marginToyroom(Px g, WorldLayout l) {
  g.rect(
    0,
    l.sky,
    l.width,
    l.rows * l.tile + l.bottom,
    DreamWorld.spielzimmer.edge,
  );
  final dot = hex('#2a3a46'), star = hex('#ffe07a'), starDim = hex('#b8772a');
  for (var ty = l.sky; ty < l.height; ty += 16) {
    for (var tx = 0.0; tx < l.width; tx += 16) {
      if (tx + 8 > l.mazeLeft - 2 &&
          tx + 8 < l.mazeRight + 1 &&
          ty + 8 < l.mazeBottom) {
        continue;
      }
      // Tapetenmuster: Rauten und kleine Sterne
      g.px(tx + 4, ty + 4, dot);
      g.px(tx + 12, ty + 12, dot);
      final h = hash2(tx.toInt() + 3, ty.toInt() * 7);
      if (h % 3 == 0) {
        final sx = tx + 6 + h % 4, sy = ty + 6 + (h >> 4) % 4;
        g.px(sx, sy - 1, starDim);
        g.px(sx - 1, sy, starDim);
        g.px(sx + 1, sy, starDim);
        g.px(sx, sy + 1, starDim);
        g.px(sx, sy, star);
      }
    }
  }
  // Fußleiste entlang des Spielfelds
  final board = hex('#8a5a32'), boardHi = hex('#b07a48');
  g.rect(l.mazeLeft - 4, l.sky, 2, l.rows * l.tile, board);
  g.rect(l.mazeLeft - 4, l.sky, 1, l.rows * l.tile, boardHi);
  g.rect(l.mazeRight + 2, l.sky, 2, l.rows * l.tile, board);
  g.rect(l.mazeRight + 3, l.sky, 1, l.rows * l.tile, boardHi);
}

void _rug(Px g, WorldLayout l, double cx, double cy, double rx, double ry) {
  for (var y = cy - ry; y <= cy + ry; y++) {
    for (var x = cx - rx; x <= cx + rx; x++) {
      final r = ((y - l.sky) / l.tile).floor(),
          c = ((x - l.side) / l.tile).floor();
      if (!l.isFloor(r, c)) continue;
      final d = pow((x - cx) / rx, 2) + pow((y - cy) / ry, 2);
      if (d >= 1) continue;
      var col = hex('#f2a9b8');
      if (d > 0.86) {
        col = hex('#c96a82');
      } else if (d > 0.78) {
        col = hex('#fff0f3');
      } else if (d < 0.2) {
        col = hex('#f8c6d1');
      } else if (d > 0.46 && d < 0.54 && (x + y).toInt() % 4 == 0) {
        col = hex('#fff0f3');
      }
      g.px(x, y, col);
    }
  }
}

/// Goldener Teich mit Platz für die Mond-Spiegelung (die funkelt animiert).
void _karamellTeich(Px g, double x, double y) {
  g.rect(x + 1, y + 2, 14, 12, hex('#a8721c'));
  g.rect(x + 2, y + 3, 12, 10, hex('#d99a2b'));
  g.rect(x + 2, y + 3, 12, 1, hex('#f2c14e'));
  g.rect(x + 3, y + 11, 6, 1, hex('#f2c14e'));
  g.rect(x + 10, y + 7, 3, 1, hex('#f2c14e'));
  for (final (a, b) in [(6, 6), (7, 5), (6, 7), (7, 8)]) {
    g.px(x + a, y + b, hex('#ffffff'));
  }
}

/// Rendert alles, was sich nicht bewegt, in zwei Ebenen, damit die Glitzerspur
/// (UX-Spec 9.1) dazwischen liegen kann: `boden` bis zum Schlagschatten,
/// `oben` ab den Wänden (Wände, Deko, Tür), sonst durchsichtig.
({ui.Image boden, ui.Image oben}) renderStaticLayers(
  WorldLayout l,
  LevelPlan plan,
  DreamWorld world,
  List<Decor> decor,
) {
  ui.Image bild(void Function(Px g) zeichne) {
    final rec = ui.PictureRecorder();
    final g = Px(Canvas(rec));
    zeichne(g);
    g.flush();
    return rec.endRecording().toImageSync(l.width.ceil(), l.height.ceil());
  }

  return (
    boden: bild((g) => _zeichneBoden(g, l, plan, world)),
    oben: bild((g) => _zeichneOben(g, l, world, decor)),
  );
}

/// Himmel, Kartenrand, Boden, Teppiche und Schlagschatten.
void _zeichneBoden(Px g, WorldLayout l, LevelPlan plan, DreamWorld world) {
  switch (world) {
    case DreamWorld.unterwasser:
      skyUnterwasser(g, l.width, l.sky);
      marginUnterwasser(g, l.sky, l.width, l.height, l.mazeLeft, l.mazeRight, l.mazeBottom);
    case DreamWorld.suesswald:
      skySuesswald(g, l.width, l.sky);
      marginSuesswald(g, l.sky, l.width, l.height, l.mazeLeft, l.mazeRight, l.mazeBottom);
    case DreamWorld.wolkenwiese:
      _skyBackground(g, l);
      _marginMeadow(g, l);
    case DreamWorld.spielzimmer:
      _skyBackground(g, l);
      _marginToyroom(g, l);
  }

  for (var r = 0; r < l.rows; r++) {
    for (var c = 0; c < l.cols; c++) {
      if (!l.isFloor(r, c)) continue;
      final x = l.tileX(c), y = l.tileY(r);
      switch (world) {
        case DreamWorld.wolkenwiese:
          _floorMeadow(g, x, y, r, c);
        case DreamWorld.spielzimmer:
          _floorWood(g, x, y);
        case DreamWorld.unterwasser:
          floorSand(g, x, y, r, c);
        case DreamWorld.suesswald:
          floorZucker(g, x, y, r, c);
      }
    }
  }
  if (world == DreamWorld.spielzimmer) {
    final rng = Random(plan.seed ^ 0x7a9);
    for (var i = 0; i < max(1, l.rows ~/ 14); i++) {
      final cy = l.mazeTop + 40 + rng.nextDouble() * (l.rows * l.tile - 80);
      final cx = l.mazeLeft + 24 + rng.nextDouble() * (l.cols * l.tile - 48);
      _rug(g, l, cx.roundToDouble(), cy.roundToDouble(), 30, 20);
    }
  }
  // Schatten unter Wänden
  for (var r = 0; r < l.rows; r++) {
    for (var c = 0; c < l.cols; c++) {
      if (!l.isFloor(r, c)) continue;
      final x = l.tileX(c), y = l.tileY(r);
      if (world.index >= DreamWorld.unterwasser.index) {
        // Schlagschatten 4 px breit: unter und rechts von jeder Wand
        if (!l.isFloor(r - 1, c)) g.rect(x, y, 16, 4, world.shadow);
        if (!l.isFloor(r, c - 1)) g.rect(x, y, 4, 16, world.shadow);
        continue;
      }
      if (l.isFloor(r - 1, c)) continue;
      g.rect(x, y, 16, 3, world.shadow);
      for (var xx = 0; xx < 16; xx++) {
        if ((xx + y.toInt()) % 2 == 0) g.px(x + xx, y + 3, world.shadow);
      }
    }
  }
}

/// Wände, Deko und die geschlossene Tür.
void _zeichneOben(Px g, WorldLayout l, DreamWorld world, List<Decor> decor) {
  final pfosten = l.pfosten;
  for (var r = 0; r < l.rows; r++) {
    for (var c = 0; c < l.cols; c++) {
      if (l.isFloor(r, c)) continue;
      if (r == 0 && c == l.doorCol) continue;
      final x = l.tileX(c), y = l.tileY(r);
      final up = l.isFloor(r - 1, c), down = l.isFloor(r + 1, c);
      final left = l.isFloor(r, c - 1), right = l.isFloor(r, c + 1);
      // Ein Pfosten ist nie eine Akzent-Wand (9.5).
      final akzent = !pfosten.contains((r, c));
      switch (world) {
        case DreamWorld.wolkenwiese:
          _wallCloud(g, x, y, up, down, left, right, r, c);
        case DreamWorld.spielzimmer:
          _wallBlock(g, x, y, down, r, c);
        case DreamWorld.unterwasser:
          wallKoralle(g, x, y, down, r, c, akzentErlaubt: akzent);
        case DreamWorld.suesswald:
          wallLebkuchen(g, x, y, down, r, c, akzentErlaubt: akzent);
      }
    }
  }

  for (final d in decor) {
    final x = l.tileX(d.c), y = l.tileY(d.r);
    switch (d.type) {
      case 'pond':
        g.rect(x + 1, y + 2, 14, 12, hex('#3f7fa8'));
        g.rect(x + 2, y + 3, 12, 10, hex('#7fc8f0'));
        g.rect(x + 2, y + 3, 12, 1, hex('#b7e3fa'));
        for (final (a, b) in [(6, 6), (7, 5), (6, 7), (7, 8)]) {
          g.px(x + a, y + b, hex('#ffe07a'));
        }
        g.rect(x + 9, y + 9, 3, 2, hex('#5fa872'));
        g.px(x + 10, y + 9, hex('#89cb91'));
      case 'mush':
        g.image(mushSprite.image, x, y + 4);
      case 'teddy':
        g.image(teddySprite.image, x, y);
      case 'ball':
        g.image(ballSprite.image, x + 3, y + 4);
      case 'star':
        g.image(starSprite.image, x + 4, y + 5);
      case 'sheep':
        g.image(sheepSprite.image, x, y + 4);
      case 'flowers':
        for (var i = 0; i < 4; i++) {
          final h = hash2(d.r * 9 + i, d.c);
          final pc = [hex('#ffb3c6'), hex('#fff3a0'), hex('#a8d8ff')][h % 3];
          final fx = x + 3 + (h >> 4) % 10, fy = y + 3 + (h >> 8) % 10;
          g.px(fx, fy - 1, pc);
          g.px(fx - 1, fy, pc);
          g.px(fx + 1, fy, pc);
          g.px(fx, fy + 1, pc);
          g.px(fx, fy, hex('#ffcf4a'));
        }
      case 'blocks':
        g.rect(x + 2, y + 8, 6, 6, hex('#e8504a'));
        g.rect(x + 2, y + 8, 6, 1, hex('#ff8f86'));
        g.rect(x + 8, y + 8, 6, 6, hex('#5aa6c8'));
        g.rect(x + 8, y + 8, 6, 1, hex('#8fcbe4'));
        g.rect(x + 5, y + 2, 6, 6, hex('#f2c14e'));
        g.rect(x + 5, y + 2, 6, 1, hex('#ffe08a'));
      case 'muschel':
        g.image(muschelSprite.image, x + 2, y + 3);
      case 'seestern':
        g.image(seesternSprite.image, x + 2, y + 3);
      case 'blasen':
        g.image(sandhaufenSprite.image, x + 3, y + 10);
      case 'amphore':
        g.image(amphoreSprite.image, x + 3, y + 1);
      case 'faecher':
        g.image(faecherSprite.image, x + 3, y + 4);
      case 'zuckerstange':
        g.image(zuckerstangeSprite.image, x, y + 4);
      case 'gummi':
        g.image(gummibaerGruppeSprite.image, x, y + 5);
      case 'teich':
        _karamellTeich(g, x, y);
      case 'bonbons':
        for (final (i, (bx, by)) in [(0, 2), (6, 1), (3, 5), (0, 9), (7, 9)].indexed) {
          g.image(
            [bonbonRosa, bonbonGelb, bonbonGruen, bonbonGelb, bonbonRosa][i].image,
            x + bx,
            y + by + 1,
          );
        }
      case 'marshmallow':
        g.image(marshmallowSprite.image, x + 3, y + 5);
      // 'seegras' und 'lollipop' bewegen sich: LevelObjectsComponent.
    }
  }

  g.image(doorClosed.image, l.tileX(l.doorCol), l.tileY(0));
}
