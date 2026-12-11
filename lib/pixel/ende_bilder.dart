// Bilder der Story: Zwischensequenzen (4.5), Finale (4.7) und Abspann (4.8)
// (die guten Enden aus 4.4 entfallen, UX-Spec (Vault) 8.5). Alles im bestehenden Pixelstil, ohne fremdes Artwork.

import 'dart:math';
import 'dart:ui' show Color;

import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';

final _nacht0 = hex('#101a2b');
final _nacht1 = hex('#16233a');
final _nacht2 = hex('#1d2c47');
final _glowIn = hex('#2e4a6d');
final _glowOut = hex('#223a58');
final _wolke = hex('#eef3fc');
final _wolkeD = hex('#dbe4f4');
final _wolkeL = hex('#bfcbe3');
final _gold = hex('#ffd25e');
final _goldD = hex('#d99a2b');
final _creme = hex('#fff3d6');
final _rot = hex('#e0605a');
final _holz = hex('#a0703f');
final _holzD = hex('#74492a');
final _weiss = hex('#ffffff');
final _ink = hex('#2b1c12');

/// Weicher Lichtschein hinter Grummel, damit sein dunkler Körper vor dem
/// Nachthimmel lesbar bleibt.
void _glow(Px g, int cx, int cy, int r) {
  for (var yy = -r; yy <= r; yy++) {
    for (var xx = -r; xx <= r; xx++) {
      final d = xx * xx + yy * yy;
      if (d > r * r) continue;
      g.px(cx + xx, cy + yy, d < (r * 0.7) * (r * 0.7) ? _glowIn : _glowOut);
    }
  }
}

/// Nachthimmel mit Sternen.
void himmel(Px g, int w, int h) {
  for (var y = 0; y < h; y++) {
    final k = y / h;
    g.rect(0, y, w, 1, k < 0.45 ? _nacht0 : (k < 0.75 ? _nacht1 : _nacht2));
  }
  for (var i = 0; i < 10; i++) {
    g.px(
      hash2(i, 31) % w,
      hash2(i, 32) % max(1, (h * 0.6).toInt()),
      i.isEven ? _gold : _creme,
    );
  }
}

/// Wolkenboden am unteren Rand.
void wolkenboden(Px g, int w, int h, {int hoehe = 4}) {
  for (var x = 0; x < w; x++) {
    final hgt = (hoehe + sin(x / 5.0) * 1.5).round();
    g.rect(x, h - hgt, 1, hgt, _wolke);
    g.px(x, h - hgt, x % 4 == 0 ? _weiss : _wolkeD);
    g.px(x, h - 1, _wolkeL);
  }
}

void _mond(Px g, int x, int y, int r) {
  for (var yy = -r; yy <= r; yy++) {
    for (var xx = -r; xx <= r; xx++) {
      if (xx * xx + yy * yy <= r * r) {
        g.px(x + xx, y + yy, _gold);
      }
    }
  }
  g.px(x + 2, y, hex('#b8772a'));
  g.px(x + 4, y + 3, hex('#b8772a'));
}

/// Bild einer Zwischensequenz (4.5). [bild] 0 = vorher, 1 = nachher;
/// Veränderung 4 hat drei Bilder (Angst → Fürsorge → weiche Augen).
void zeichneVeraenderungBild(
  Px g,
  int w,
  int h,
  Veraenderung v,
  int bild,
  double t, {
  Begleiter? begleiter,
  Figur figur = Figur.junge,
  Haarfarbe haarfarbe = Haarfarbe.braun,
  Map<ItemSlot, String> items = const {},
}) {
  final int cx = w ~/ 2;
  final int r = max(8, (min(w, h) * 0.30).round());
  final int cy = h ~/ 2 + 6;
  himmel(g, w, h);
  _glow(g, cx, cy, r + 10);
  wolkenboden(g, w, h, hoehe: max(4, h ~/ 10));

  final vorher = bild == 0;
  final stufe = vorher ? max(0, v.stufe - 1) : v.stufe;
  int gy = cy;
  int zitter = 0;

  // Figur und Begleiter im Vordergrund (nicht bei Bild 1 von Veränderung 4:
  // da hockt Grummel allein in der dunklen Ecke).
  final einsam = v.nummer == 4 && bild == 0;
  if (!einsam) {
    g.image(kidSprite(figur, haarfarbe).image, 6, h - 26);
    final buddy = buddySprite(begleiter ?? Begleiter.schnuffi);
    g.image(buddy.image, w - buddy.width - 6, h - 24);
  } else {
    // Nebel-Ecke (8.3.1): Der Nebel flackert, die Phase springt in 400 ms.
    final flackern = ((t / 0.4).floor()).isEven ? nebelRosa : nebelKoralle;
    g.rect(0, 0, w, h, nebelPhasen[flackern].fuellung);
    for (var i = 0; i < 20; i++) {
      g.px(hash2(i, 9) % w, hash2(i, 10) % h, nebelPhasen[flackern].wirbel);
    }
    gy = cy + 8;
    zitter = ((t * 12).floor() % 3) - 1;
    // Schweißtropfen
    g.px(cx + r + 2, gy - r + 2, hex('#cfeaff'));
    g.px(cx + r + 2, gy - r + 3, hex('#cfeaff'));
  }

  // Bei Veränderung 2 springt die Schleife erst im zweiten Bild aufs Ohr.
  if (v.nummer == 2 && bild == 0) {
    // Päckchen neben ihm
    g.rect(cx + r + 4, gy + r - 6, 10, 8, _ink);
    g.rect(cx + r + 5, gy + r - 5, 8, 6, _creme);
    g.rect(cx + r + 5, gy + r - 2, 8, 1, _rot);
    drawGrummelStufe(
      g,
      cx + zitter,
      gy,
      r,
      1,
      t,
      begleiter: begleiter,
      items: items,
    );
  } else {
    drawGrummelStufe(
      g,
      cx + zitter,
      gy,
      r,
      stufe,
      t,
      begleiter: begleiter,
      items: items,
    );
  }

  if (bild > 0) {
    // Funken im Moment der Veränderung
    for (var k = 0; k < 8; k++) {
      final a = t * 2 + k * 0.785;
      sparkle(
        g,
        (cx + cos(a) * (r + 7)).round(),
        (gy + sin(a) * (r * 0.8)).round(),
        k.isEven,
      );
    }
  }
  if (v.nummer == 4 && bild == 1) {
    // Taschenlampe der Figur leuchtet in die Ecke
    final lx = 18, ly = h - 20;
    g.rect(lx, ly, 4, 3, _gold);
    for (var i = 0; i < r * 2; i++) {
      final y = ly - i ~/ 2;
      g.px(lx + 4 + i ~/ 2, y, i % 3 == 0 ? _gold : _creme);
    }
  }
}

/// Bild des Finales (4.7), [bild] 0–5.
void zeichneFinaleBild(
  Px g,
  int w,
  int h,
  int bild,
  double t, {
  Begleiter? begleiter,
  Figur figur = Figur.junge,
  Haarfarbe haarfarbe = Haarfarbe.braun,
  Map<ItemSlot, String> items = const {},
}) {
  final int cx = w ~/ 2;
  final int r = max(6, (min(w, h) * 0.22).round());
  final int cy = h - r - 8;
  himmel(g, w, h);
  _glow(g, cx, cy, r + 6);
  wolkenboden(g, w, h, hoehe: max(3, h ~/ 14));
  switch (bild) {
    case 0:
      // Alles dunkel, Grummel klein und zitternd
      g.rect(0, 0, w, h, hex('#0b0a10'));
      _glow(g, w ~/ 2, h - 20, r + 6);
      for (var i = 0; i < 16; i++) {
        g.px(hash2(i, 11) % w, hash2(i, 12) % h, hex('#1d1b29'));
      }
      drawGrummelStufe(
        g,
        cx + ((t * 12).floor() % 3) - 1,
        cy,
        max(5, r - 3),
        7,
        t,
        begleiter: begleiter,
        items: items,
      );
      // leerer Platz neben ihm
      g.rect(cx + r + 8, cy + 2, 10, 1, hex('#2a3352'));
    case 1:
      // Begleiter hält das Nachtlicht hin
      final buddy = buddySprite(begleiter ?? Begleiter.schnuffi);
      g.image(buddy.image, cx - r - 26, h - 24);
      g.rect(cx - 10, cy, 6, 8, _ink);
      g.rect(cx - 9, cy + 1, 4, 6, (_gold));
      g.px(cx - 8, cy + 3, _weiss);
      sparkle(g, cx - 7, cy - 2, true);
      _glow(g, cx + 8, cy, r + 8);
      drawGrummelStufe(
        g,
        cx + 8,
        cy,
        r,
        7,
        t,
        begleiter: begleiter,
        items: items,
      );
    case 2:
      // Nachtlicht groß links der Mitte, Grummel rechts daneben: So bleibt
      // Platz für sein Hand-Item vor dem Bildrand.
      final lx = cx - 12;
      final pr = 8 + (sin(t * 2) * 1).round();
      g.rect(lx - pr - 2, cy - pr - 10, 2 * pr + 5, 2 * pr + 22, _ink);
      g.rect(lx - pr - 1, cy - pr - 9, 2 * pr + 3, 2 * pr + 20, _goldD);
      g.rect(lx - pr, cy - pr - 8, 2 * pr + 1, 2 * pr + 18, _gold);
      g.rect(lx - 3, cy - 4, 7, 9, _weiss);
      for (var k = 0; k < 6; k++) {
        final a = t * 3 + k * 1.047;
        sparkle(
          g,
          (lx + cos(a) * (pr + 6)).round(),
          (cy + sin(a) * (pr + 4)).round(),
          true,
        );
      }
      drawGrummelStufe(g, w - 38, cy + 6, 20, 7, t, items: items);
    case 3:
      // Grummel hält das Nachtlicht, wird hell, Mütze mit Stern
      _glow(g, cx, cy, r + 10);
      drawGrummelStufe(
        g,
        cx,
        cy,
        r + 2,
        8,
        t,
        begleiter: begleiter,
        items: items,
      );
      for (var k = 0; k < 10; k++) {
        final a = t * 2.6 + k * 0.628;
        sparkle(
          g,
          (cx + cos(a) * (r + 11)).round(),
          (cy + sin(a) * (r + 6)).round(),
          k.isEven,
        );
      }
    case 4:
      // kleine Nebelwölkchen mit Kulleraugen flitzen kichernd davon
      _glow(g, cx, cy, r + 8);
      drawGrummelStufe(
        g,
        cx,
        cy,
        r,
        8,
        t,
        begleiter: begleiter,
        items: items,
      );
      for (var k = 0; k < 3; k++) {
        final x = ((t * 26 + k * 34) % (w + 30)) - 15;
        final y = 14 + k * 12 + (sin(t * 3 + k) * 2).round();
        for (var i = 0; i < 8; i++) {
          g.rect(
            (x + i).round(),
            y + (i ~/ 3),
            1,
            3,
            nebelPhasen[(k + 3) % 5].fuellung,
          );
        }
        g.px((x + 2).round(), y + 1, _ink);
        g.px((x + 5).round(), y + 1, _ink);
      }
    case 5:
      // Figur und Begleiter winken, Sternenstaub
      _glow(g, cx + 6, cy, r + 8);
      drawGrummelStufe(
        g,
        cx + 6,
        cy,
        r,
        8,
        t,
        begleiter: begleiter,
        items: items,
      );
      g.image(kidSprite(figur, haarfarbe).image, 8, h - 26);
      final buddy = buddySprite(begleiter ?? Begleiter.schnuffi);
      g.image(buddy.image, w - buddy.width - 10, h - 24);
      for (var k = 0; k < 8; k++) {
        final a = t * 1.8 + k * 0.785;
        sparkle(
          g,
          (cx + cos(a) * (r + 14)).round(),
          (cy - 6 + sin(a) * (r + 2)).round(),
          k.isEven,
        );
      }
  }
}

/// Bild des Abspanns (4.8), [bild] 0–4; Bild 6 (Schlusskarte) baut die UI.
void zeichneAbspannBild(
  Px g,
  int w,
  int h,
  int bild,
  double t, {
  Begleiter? begleiter,
  Figur figur = Figur.junge,
  Haarfarbe haarfarbe = Haarfarbe.braun,
  Map<ItemSlot, String> items = const {},
  List<String> kasten = const [],
}) {
  switch (bild) {
    case 0:
      // Kinderzimmer, Morgensonne, Figur wacht auf
      g.rect(0, 0, w, h, hex('#2f3a52'));
      for (var i = 0; i < 10; i++) {
        // Sonnenstrahlen
        final y = h ~/ 3 + i * 3;
        g.rect(0, y, w ~/ 2 + i * 4, 1, hex('#f7d9a0'));
      }
      _mond(g, w - 24, 22, 10);
      g.rect(10, h - 26, w - 20, 12, _holzD);
      g.rect(12, h - 25, w - 24, 10, _creme);
      g.rect(18, h - 18, w - 36, 3, _rot);
      final kid = kidSprite(figur, haarfarbe);
      g.image(kid.image, 24, h - 40);
      final buddy = buddySprite(begleiter ?? Begleiter.schnuffi);
      g.image(buddy.image, w - buddy.width - 24, h - 30);
    case 1:
      // Postkarten: Wolkenwiese und Spielzimmer
      himmel(g, w, h);
      _postkarte(g, 8, 12, w - 16, h ~/ 2 - 16, hex('#6ab06f'));
      _postkarte(g, 8, h ~/ 2 + 4, w - 16, h ~/ 2 - 16, hex('#c98a5a'));
      g.image(sheepSprite.image, 18, 22);
      g.image(cloudSprite.image, 30, h ~/ 2 + 12);
      g.image(ballSprite.image, 34, h ~/ 2 + 24);
    case 2:
      // Postkarten: Unterwasser und Süßigkeitenwald
      himmel(g, w, h);
      _postkarte(g, 8, 12, w - 16, h ~/ 2 - 16, hex('#2f7fa8'));
      _postkarte(g, 8, h ~/ 2 + 4, w - 16, h ~/ 2 - 16, hex('#b4638a'));
      _schildkroete(g, 18, 20);
      _muschel(g, 44, 26);
      _zuckerstange(g, 22, h ~/ 2 + 14);
      _gummibaer(g, 46, h ~/ 2 + 20);
    case 3:
      // Grummels Weg: neun kleine Bilder 0–8, der letzte glüht
      himmel(g, w, h);
      final int y = h ~/ 2 - 4;
      for (var s = 0; s < 9; s++) {
        final int x = 8 + s * 12;
        final glanz = s == 8;
        // kleines Bild (Pergament), damit der dunkle Mini-Grummel lesbar ist
        g.rect(x - 1, y - 3, 10, 14, hex('#8a5a32'));
        g.rect(x, y - 2, 8, 12, hex('#f7e9c6'));
        if (glanz) {
          for (var k = 0; k < 6; k++) {
            final a = t * 2 + k * 1.047;
            sparkle(
              g,
              (x + 4 + cos(a) * 9).round(),
              (y + 3 + sin(a) * 9).round(),
              k.isEven,
            );
          }
        }
        drawGrummelMini(g, x, y, s);
        g.rect(x, y + 9, 8, 1, glanz ? _gold : hex('#4a5d78'));
      }
      zeichneItemReihe(g, kasten, 4, y + 20);
    case 4:
      // Nacht: Figur schläft, Traumwächter mit Nachtlicht auf dem Fensterbrett
      g.rect(0, 0, w, h, hex('#141f33'));
      _mond(g, w - 20, 16, 8);
      g.rect(10, h - 22, w - 20, 12, _holzD);
      g.rect(12, h - 21, w - 24, 10, _creme);
      final kid = kidSprite(figur, haarfarbe);
      g.image(kid.image, 20, h - 34);
      for (var k = 0; k < 3; k++) {
        drawZ(g, w - 40 - k * 6, 22 + ((t * 5 + k * 5) % 12).round(), k.isEven);
      }
      drawGrummelStufe(g, w - 34, h - 34, 8, 8, t, items: items);
      g.rect(w - 44, h - 26, 20, 2, _holz);
  }
}

/// Das Schatzkästchen als Reihe von Mini-Symbolen im 8er-Raster (8.5.7,
/// Abspann Bild 4): ab [x]/[y], 15 je Zeile, höchstens 2 Zeilen (29 Items).
void zeichneItemReihe(Px g, List<String> ids, int x, int y) {
  for (var i = 0; i < ids.length && i < 30; i++) {
    final sp = itemSprites(ids[i]);
    if (sp == null) continue;
    final b = sp.mini;
    final zx = x + (i % 15) * 8, zy = y + (i ~/ 15) * 9;
    g.image(b.image, zx + (8 - b.width) ~/ 2, zy + (8 - b.height) ~/ 2);
  }
}

void _postkarte(Px g, int x, int y, int w, int h, Color grund) {
  g.rect(x, y, w, h, _ink);
  g.rect(x + 1, y + 1, w - 2, h - 2, grund);
  g.rect(x + 1, y + 1, w - 2, 2, _weiss);
  g.rect(x + 4, y + h - 6, w - 8, 4, hex('#fff3d6'));
  for (var i = 0; i < 4; i++) {
    g.px(x + 6 + i * 5, y + h - 4, _rot);
  }
}

/// Schildkröte (Postkarte Unterwasser).
void _schildkroete(Px g, int x, int y) {
  final panzer = hex('#6fb07d');
  final dunkel = hex('#3d6e4a');
  for (var i = 0; i < 10; i++) {
    for (var j = 0; j < 7; j++) {
      if ((i - 5) * (i - 5) / 25 + (j - 3) * (j - 3) / 9 > 1) continue;
      g.px(x + i, y + j, (i + j) % 3 == 0 ? dunkel : panzer);
    }
  }
  g.rect(x, y + 3, 3, 3, hex('#9fd3a8'));
  g.px(x + 1, y + 2, _ink);
  g.px(x + 9, y + 2, dunkel);
}

/// Muschel (Postkarte Unterwasser).
void _muschel(Px g, int x, int y) {
  final c = hex('#ffd7e6');
  for (var i = 0; i < 9; i++) {
    g.rect(x + i, y + 6 - i ~/ 2, 1, 6, i.isEven ? c : hex('#f0aec6'));
  }
  g.rect(x, y + 6, 9, 1, hex('#8a5a32'));
}

/// Zuckerstange (Postkarte Süßigkeitenwald).
void _zuckerstange(Px g, int x, int y) {
  for (var i = 0; i < 10; i++) {
    g.rect(x + 2, y + i, 2, 1, i.isEven ? _weiss : _rot);
  }
  g.rect(x, y - 3, 5, 3, _ink);
  g.rect(x + 1, y - 2, 3, 1, _weiss);
}

/// Gummibär (Postkarte Süßigkeitenwald).
void _gummibaer(Px g, int x, int y) {
  final c = hex('#ff9a5c');
  g.rect(x + 1, y, 4, 4, c);
  g.rect(x, y + 3, 6, 4, c);
  g.px(x, y, c);
  g.px(x + 5, y, c);
  g.px(x + 2, y + 2, _ink);
  g.px(x + 4, y + 2, _ink);
}
