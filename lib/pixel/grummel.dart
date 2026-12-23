import 'dart:math';
import 'dart:ui' show Color, Offset;

import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/pixel/grummel_items.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';

/// Grummels Stufen aus „Grummels Weg“ (v7): die drei alten Bilder.
/// Neue Zeichnungen nutzen [drawGrummelStufe] mit einer Stufe 0–8
/// (ux-spec 4.2).
enum GrummelStufe { schatten, scheu, waechter }

/// Alte Stufe → Entwicklungsstufe 0–8.
int stufeVonAlterStufe(GrummelStufe s) => switch (s) {
  GrummelStufe.schatten => 0,
  GrummelStufe.scheu => 1,
  GrummelStufe.waechter => 8,
};

// Farben (ux-spec 8.3.2): helles Blaugrau statt fast Schwarz, dunkler
// Umriss `#2b2420` trägt die Lesbarkeit.
final _b = hex('#6b7599');
final _licht = hex('#8791b5');
final _schatten = hex('#4f5878');
final _bauch = hex('#9aa4c4');
final _w = hex('#fbf7ee');
final _weiss = hex('#ffffff');
final _iris1 = hex('#ffd25e');
final _iris2 = hex('#8fd3ff');
final _cheek = hex('#ff9f9f');
final _mouth = hex('#5b2a3a');
final _capW = hex('#fdf8ef');
final _capY = hex('#ffd25e');
final _out = hex('#2b2420');
final _lamp1 = hex('#ffe07a');
final _lamp2 = hex('#fff6c2');
final _bow = hex('#ff9a5c');

/// Rechtes Lach-Auge ab Grummels Mitte je Radius im Level (Design-Spec 1.7),
/// das linke ist gespiegelt.
const _lachBogen = {
  6: [(2, -2), (1, -1), (3, -1)],
  7: [(2, -2), (3, -2), (1, -1), (4, -1)],
  8: [(2, -3), (3, -3), (4, -3), (1, -2), (5, -2), (1, -1), (5, -1)],
  9: [(3, -3), (4, -3), (5, -3), (2, -2), (6, -2), (2, -1), (6, -1)],
};

/// Rechtes Auge im Versteck bei Radius 7 ab Grummels Mitte (Design-Spec 1.7),
/// das linke ist gespiegelt.
const _versteckWeiss = [(3, -4), (4, -4), (3, 0), (4, 0)];
const _versteckIris = [(2, -3), (5, -3), (2, -2), (5, -2), (2, -1), (5, -1)];
const _versteckPupille = [(3, -3), (4, -3), (3, -2), (4, -2), (3, -1), (4, -1)];

/// Glanzpunkte links und rechts. Beide sitzen oben links in der Pupille.
const _versteckGlanz = [(-4, -3), (3, -3)];

/// So weit ragt Grummel samt allem, was er trägt, links und rechts über die
/// Spalte seiner Mitte hinaus, in px (Design-Spec 1.6). Das Ärmchen zählt
/// gesenkt, sonst schwankte der Wert beim Winken.
({int links, int rechts}) grummelUeberstand(
  int r,
  int stufe, {
  Map<ItemSlot, String> items = const {},
}) {
  final rr = max(4, r);
  // Bei diesen Radien ragen die Öhrchen 1 px über den Körper.
  final koerper = rr == 6 || rr == 8 ? rr + 1 : rr;
  final traegt = itemLod(rr) == ItemLod.mittel;
  return (
    links: [
      koerper,
      if (stufe >= 2) rr + 3,
      if (stufe >= 5) rr + 5,
      if (traegt && items.containsKey(ItemSlot.daneben)) (rr * 1.6).round() + 4,
    ].reduce(max),
    rechts: [
      koerper,
      if (stufe == 3 || stufe == 4) rr + 2,
      if (stufe >= 7) rr + 5,
      if (traegt && items.containsKey(ItemSlot.hand)) rr + 9,
    ].reduce(max),
  );
}

/// Zeichnet Grummel mit einer der drei alten Stufen (Port aus Mockup v7).
void drawGrummel(
  Px g,
  int cx,
  int cy,
  int r,
  GrummelStufe stufe,
  double t, {
  bool sleeping = false,
}) => drawGrummelStufe(
  g,
  cx,
  cy,
  r,
  stufeVonAlterStufe(stufe),
  t,
  sleeping: sleeping,
);

/// Orte am Sprite, an denen Items sitzen (ux-spec 8.5, 7 Slots).
enum GrummelSlot { kopf, gesicht, hals, koerper, hand, fuesse, daneben }

/// Ankerpunkte der sieben Slots für ein Sprite mit Mitte ([cx], [cy]),
/// Radius [r] und Stufe [stufe] (0–8), in Bühnen-Pixeln. Reine Daten: Die
/// Punkte folgen derselben Geometrie wie [drawGrummelStufe].
///
/// - `kopf`: oberste Stelle (ab Stufe 6 über der Zipfelmütze),
/// - `gesicht`: Mitte der Augenlinie, `hals`: unter dem Mund,
/// - `koerper`: Bäuchlein, `hand`: rechter Rand (Ärmchen),
/// - `fuesse`: unter dem Saum, `daneben`: links neben Grummel (`cx − 1,7·r`,
///   8.5.1; rechts hält die Hand das Hand-Item).
///
/// Die Item-Sprites selbst setzt `itemPlatz` (grummel_items.dart) anhand
/// derselben Maße; diese Punkte sind die Mitte des jeweiligen Slots.
Map<GrummelSlot, Offset> grummelAnker(int cx, int cy, int r, int stufe) {
  final st = stufe.clamp(0, 8);
  final rr = max(4, r);
  final kopfY = st >= 6 ? cy - (rr * 0.95).round() - 8 : cy - (rr * 0.92).round() - 1;
  return {
    GrummelSlot.kopf: Offset(cx.toDouble(), kopfY.toDouble()),
    GrummelSlot.gesicht: Offset(cx.toDouble(), (cy - (rr * 0.18).round()).toDouble()),
    GrummelSlot.hals: Offset(cx.toDouble(), (cy + (rr * 0.38).round() + 4).toDouble()),
    GrummelSlot.koerper: Offset(cx.toDouble(), (cy + (rr * 0.4).round()).toDouble()),
    GrummelSlot.hand: Offset((cx + rr).toDouble(), (cy + 2).toDouble()),
    GrummelSlot.fuesse: Offset(cx.toDouble(), (cy + (rr * 0.72).round() + 2).toDouble()),
    GrummelSlot.daneben: Offset((cx - (rr * 1.7).round()).toDouble(), (cy + (rr * 0.4).round()).toDouble()),
  };
}

/// Zeichnet Grummel in Entwicklungsstufe [stufe] (0–8, ux-spec 4.2/8.3.2).
///
/// Jede Stufe kommt zur vorigen dazu (additiv): Stufe 0 Schmollmund und
/// Brauen, 1 rundes Lächeln, 2 Schleife, 3 winkt, 4 freundliche Augen,
/// 5 hält den Begleiter, 6 Zipfelmütze, 7 Sternenstaub, 8 Traumwächter mit
/// Nachtlicht. Rund, Kulleraugen mit Glanz, rosa Wangen ab Stufe 0 und
/// **nie Zähne** (F24, 8.3.2).
///
/// [cx]/[cy] Mitte, [r] Radius in Pixeln, [t] Zeit in Sekunden. Mit [nebel],
/// der Nebelfarbe an einem Pixel, löst sich der Saum in Nebelfetzen auf
/// (Level, 8.3.1).
/// [items] sind die getragenen Items je Slot (IDs, 8.5.1); je nach Radius
/// werden alle 7 Slots (r ≥ 20), vier (r ≥ 10) oder nur der Kopf gezeigt.
///
/// Für das Versteck (11.4): [ohneSaum] führt den Körper gerade nach unten
/// weiter, [ohrenHoch] hebt die Öhrchen um 1 px, [lachAugen] zeichnet Bögen
/// statt der Kulleraugen. [versteckAugen] zeichnet bei Radius 7 runde Augen
/// ohne dunklen Rand, bei jedem anderen Radius ändert es nichts. Blinzeln und
/// Lach-Augen gehen vor.
void drawGrummelStufe(
  Px g,
  int cx,
  int cy,
  int r,
  int stufe,
  double t, {
  bool sleeping = false,
  Begleiter? begleiter,
  Color Function(int x, int y)? nebel,
  Map<ItemSlot, String> items = const {},
  bool ohneSaum = false,
  bool ohrenHoch = false,
  bool lachAugen = false,
  bool versteckAugen = false,
}) {
  final st = stufe.clamp(0, 8);
  final rr = max(4, r);
  final mass = GrummelMass(cx, cy, r, st);
  // Die Größe bestimmt, welche Slots sichtbar sind (8.5.1, LOD).
  final tragen = items.isNotEmpty;
  final w2 = 2 * rr + 6;
  final h2 = 2 * rr + 6;
  final ox = cx - rr - 3;
  final oy = cy - rr - 3;
  final mask = List.generate(h2, (_) => List.filled(w2, false));
  final bots = <int, int>{};
  if (tragen) zeichneItemsHinten(g, items, mass);

  // Kuppel oben (0,92 · r), sanfter Wellensaum unten (Amplitude 1 px).
  for (var x = -rr; x <= rr; x++) {
    final top = (-sqrt(max(0, rr * rr - x * x)) * 0.92).round();
    final bot = ohneSaum
        ? rr
        : (rr * 0.72 + sin((x + t * 5) / 2.2) + (x.abs() > rr * 0.85 ? -2 : 0))
              .round();
    bots[x] = bot;
    for (var y = top; y <= bot; y++) {
      final mx = x + rr + 3, my = y + rr + 3;
      if (my >= 0 && my < h2) mask[my][mx] = true;
    }
  }
  // Runde Öhrchen: Scheiben mit Radius r/6 (erst ab Radius 6).
  if (rr >= 6) {
    final re = max(1.5, rr / 6);
    for (final sd in [-1, 1]) {
      final hx = (sd * rr * 0.55).round(), hy = (-rr * 0.82).round() - (ohrenHoch ? 1 : 0);
      for (var dy = -re.ceil(); dy <= re.ceil(); dy++) {
        for (var dx = -re.ceil(); dx <= re.ceil(); dx++) {
          if (dx * dx + dy * dy > re * re) continue;
          final mx = hx + dx + rr + 3, my = hy + dy + rr + 3;
          if (my >= 0 && my < h2 && mx >= 0 && mx < w2) mask[my][mx] = true;
        }
      }
    }
  }
  bool m(int y, int x) => y >= 0 && y < h2 && x >= 0 && x < w2 && mask[y][x];
  for (var y = 0; y < h2; y++) {
    for (var x = 0; x < w2; x++) {
      if (!mask[y][x]) continue;
      final edge = !m(y - 1, x) || !m(y + 1, x) || !m(y, x - 1) || !m(y, x + 1);
      final lx = x - rr - 3, ly = y - rr - 3;
      var c = _b;
      if (edge) {
        c = _out;
      } else if (rr >= 6 &&
          pow(lx / (rr * 0.5), 2) + pow((ly - rr * 0.38) / (rr * 0.32), 2) <=
              1) {
        c = _bauch;
      } else if (lx + ly * 0.6 > rr * 0.45) {
        c = _schatten;
      } else if (lx < -rr * 0.2 && ly < -rr * 0.25 && (lx + ly) % 3 == 0) {
        c = _licht;
      }
      g.px(ox + x, oy + y, c);
    }
  }
  // Px zeichnet je Farbe gebündelt: Körper erst abschließen, sonst liegen
  // Umriss-Pixel (Augen, Brauen) unter den Körperfarben.
  g.flush();
  // Saum löst sich in Nebelfetzen der Phasenfarbe auf (8.3.1).
  if (nebel != null) {
    for (var x = -rr; x <= rr; x++) {
      final bx = cx + x, by = cy + bots[x]!;
      for (var d = 0; d < 2; d++) {
        if (bayer[(by - d) & 3][bx & 3] < 9) {
          g.px(bx, by - d, nebel(bx, by - d));
        }
      }
      if ((x + rr) % 3 == 0) g.px(bx, by + 1, nebel(bx, by + 1));
    }
  }
  if (tragen) {
    g.flush();
    zeichneItemsKoerper(
      g,
      items,
      mass,
      (x, y) =>
          m(y - oy, x - ox) &&
          m(y - oy - 1, x - ox) &&
          m(y - oy + 1, x - ox) &&
          m(y - oy, x - ox - 1) &&
          m(y - oy, x - ox + 1),
    );
    g.flush();
  }

  // Kulleraugen: r · 0,26 + 0,6, Umriss, gelbe Iris, Pupille, Glanzpunkt.
  final er = max(1, (rr * 0.26 + 0.6).round());
  final abstand = max(er + 2, (rr * 0.4).round());
  final ey = cy - (rr * 0.18).round();
  final blink = sleeping || (t % 3.6) < 0.15;
  final freundlich = st >= 4;
  final iris = freundlich ? _iris2 : _iris1;
  final bogen = _lachBogen[rr];
  for (final sd in [-1, 1]) {
    final ex = cx + sd * abstand;
    if (lachAugen && bogen != null) {
      for (final (x, y) in bogen) {
        g.px(cx + sd * x, cy + y, _out);
      }
      continue;
    }
    if (lachAugen) {
      for (var xx = -er; xx <= er; xx++) {
        g.px(ex + xx, ey - 1 + (1.5 * xx * xx / (er * er)).round(), _out);
      }
      continue;
    }
    if (blink) {
      g.rect(ex - er, ey, er * 2 + 1, 1, _out);
      continue;
    }
    if (versteckAugen && rr == 7) {
      for (final (punkte, farbe) in [
        (_versteckWeiss, _w),
        (_versteckIris, iris),
        (_versteckPupille, _out),
      ]) {
        for (final (x, y) in punkte) {
          g.px(cx + sd * x, cy + y, farbe);
        }
      }
      g.flush(); // Pupillen unter die Glanzpunkte
      for (final (x, y) in _versteckGlanz) {
        if (x.sign == sd) g.px(cx + x, cy + y, _weiss);
      }
      continue;
    }
    for (var yy = -er - 1; yy <= er + 1; yy++) {
      for (var xx = -er - 1; xx <= er + 1; xx++) {
        final d = xx * xx + yy * yy;
        if (d <= (er + 1) * (er + 1) && d > er * er) {
          g.px(ex + xx, ey + yy, _out);
        } else if (d <= er * er) {
          g.px(ex + xx, ey + yy, _w);
        }
      }
    }
    g.flush(); // Umriss/Weiß unter die Iris
    final ir = max(1, (er * 0.65).round()), iy = ey + 1;
    for (var yy = -ir; yy <= ir; yy++) {
      for (var xx = -ir; xx <= ir; xx++) {
        if (xx * xx + yy * yy <= ir * ir) g.px(ex + xx, iy + yy, iris);
      }
    }
    g.flush(); // Iris unter die Pupille
    g.px(ex, iy, _out);
    if (ir > 1) {
      g.px(ex + 1, iy, _out);
      g.px(ex, iy + 1, _out);
      g.px(ex + 1, iy + 1, _out);
    }
    g.flush(); // Pupille unter den Glanzpunkt
    // Glanzpunkt 2 × 2 weiß (bei sehr kleinen Augen 1 × 1).
    final gx = ex - max(1, ir - 1), gy = ey - max(1, ir - 1);
    g.px(gx, gy, _weiss);
    if (er >= 3) {
      g.px(gx + 1, gy, _weiss);
      g.px(gx, gy + 1, _weiss);
      g.px(gx + 1, gy + 1, _weiss);
    }
  }

  g.flush();
  // Stufe 0: weiche Brauen, innere Enden oben (bekümmert, aber süß).
  if (st == 0 && rr >= 6 && !blink && !lachAugen) {
    final by = ey - er - 2;
    for (final sd in [-1, 1]) {
      final ex = cx + sd * abstand;
      for (var j = 0; j < 4; j++) {
        g.px(ex + sd * (er - 1) - sd * j, by - (j ~/ 2), _out);
      }
    }
  }

  // Wangen: rosa ab Stufe 0 (r 1,8).
  final wx = (rr * 0.7).round(), wy = cy + (rr * 0.3).round();
  for (final sd in [-1, 1]) {
    if (rr >= 6) {
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          g.px(cx + sd * wx + dx, wy + dy, _cheek);
        }
      }
    } else {
      g.px(cx + sd * wx, wy, _cheek);
    }
  }

  // Mund: nie Zähne. Stufe 0 Schmollmund, ab Stufe 1 rundes Lächeln.
  final my = cy + (rr * 0.38).round(), mx = cx;
  if (st == 0) {
    final bw = max(2, (rr * 0.22).round());
    for (var i = -bw; i <= bw; i++) {
      g.px(mx + i, my + 1 + (1.6 * pow(i / bw, 2)).round(), _mouth);
    }
  } else {
    final bw = max(2, (rr * 0.28).round()) + (st >= 8 ? 1 : 0);
    final tief = max(1, min(4, (rr * 0.22).round()));
    for (var i = -bw; i <= bw; i++) {
      g.px(mx + i, my + (tief * (1 - pow(i / bw, 2))).round(), _mouth);
    }
    // Mundwinkel-Pixel
    g.px(mx - bw - 1, my - 1, _mouth);
    g.px(mx + bw + 1, my - 1, _mouth);
    if (st >= 8) g.rect(mx - 1, my + tief + 1, 3, 1, _mouth);
  }

  if (tragen) {
    g.flush();
    zeichneItemsGesicht(g, items, mass);
  }

  // Stufe 2: Schleife am linken Öhrchen (5 × 4 px)
  if (st >= 2 && rr >= 5) {
    const bow = ['.##..', '#####', '#####', '.##..'];
    final bx = cx - rr - 3, by = cy - rr - 2;
    for (var row = 0; row < bow.length; row++) {
      for (var col = 0; col < bow[row].length; col++) {
        if (bow[row][col] == '#') g.px(bx + col, by + row, _bow);
      }
    }
    g.px(bx + 2, by + 1, _capY);
    g.px(bx + 2, by + 2, _capY);
  }

  // Stufe 3: winkt mit dem Stummel-Ärmchen rechts (2 Frames, alle 1,2 s);
  // ab Stufe 5 hält das Ärmchen stattdessen den Begleiter. Trägt Grummel ein
  // Hand-Item, wächst das Ärmchen auch vor Stufe 3 (8.5.1); ab Stufe 8 hält
  // die Hand das Nachtlicht der Geschichte, das Hand-Item steht darüber (B25).
  final handItem = tragen && st < 8 && traegtHandItem(items, mass);
  final winkt = st >= 3 && st < 5;
  final armHoch = winkt && ((t / 1.2).floor()).isEven;
  if (winkt || handItem) {
    final ax = cx + rr - 1, ay = cy + 1;
    if (armHoch) {
      g.rect(ax, ay - 3, 3, 5, _out);
      g.rect(ax, ay - 2, 2, 3, _b);
    } else {
      g.rect(ax, ay, 4, 3, _out);
      g.rect(ax, ay + 1, 3, 1, _b);
    }
  }

  // Stufe 5: hält den Mini-Begleiter an der Hand
  if (st >= 5) {
    final ax = cx - rr - 5, ay = cy + 2;
    g.rect(ax + 3, ay, 5, 3, _out);
    g.rect(ax + 4, ay + 1, 3, 1, _b);
    _miniPuppet(g, ax, ay - 1, begleiter);
  }

  // Stufe 6: Zipfelmütze (Creme und Gelb, ohne Stern)
  if (st >= 6) {
    final capY = cy - (rr * 0.95).round();
    for (var i = 0; i < 6; i++) {
      g.rect(cx - 6 + i, capY - i, 13 - i, 1, i == 0 ? _capW : _capY);
    }
    g.rect(cx - 7, capY, 15, 2, _capW);
    g.rect(cx + 5, capY - 7, 3, 3, _capW);
    if (st >= 8) {
      // Stern auf der Mütze
      g.px(cx - 1, capY - 2, _lamp2);
      g.px(cx, capY - 3, _lamp2);
      g.px(cx + 1, capY - 2, _lamp2);
      g.px(cx, capY - 1, _lamp2);
    }
  }

  // Stufe 7: Sternenstaub (die Wangen sind jetzt ab Stufe 0 da)
  if (st >= 7) {
    for (var k = 0; k < 7; k++) {
      final a = t * 1.6 + k * 0.898;
      final sx = (cx + cos(a) * (rr + 5)).round();
      final sy = (cy + sin(a) * (rr * 0.85)).round();
      g.px(sx, sy, k.isEven ? _lamp2 : _capY);
    }
  }

  // Stufe 8: Traumwächter mit Nachtlicht (v7)
  if (st >= 8) {
    final lx = cx + rr + 4, ly = cy + 2;
    g.rect(lx + 1, ly - 4, 1, 3, _out);
    g.rect(lx - 2, ly - 1, 7, 1, _out);
    g.rect(lx - 2, ly, 1, 7, _out);
    g.rect(lx + 4, ly, 1, 7, _out);
    g.rect(lx - 2, ly + 7, 7, 1, _out);
    g.rect(lx - 1, ly, 5, 7, (t * 4).floor() % 2 == 0 ? _lamp1 : _capY);
    g.rect(lx, ly + 2, 3, 3, _lamp2);
  }

  if (tragen) {
    g.flush();
    zeichneItemsOben(
      g,
      items,
      mass,
      handAn: st < 8,
      handNebenLampe: st >= 8,
      armHoch: armHoch,
      t: t,
    );
  }
}

/// Mini-Begleiter-Püppchen (5 × 4 px) für Stufe 5.
void _miniPuppet(Px g, int x, int y, Begleiter? b) {
  final coat = switch (b) {
    Begleiter.baeri => hex('#c99a6a'),
    Begleiter.robi => hex('#9fb7d4'),
    _ => hex('#e0b184'),
  };
  g.rect(x, y + 1, 5, 4, _out);
  g.rect(x + 1, y + 2, 3, 2, coat);
  g.px(x + 2, y + 2, _out);
  if (b == Begleiter.baeri) {
    g.px(x + 1, y + 1, coat);
    g.px(x + 3, y + 1, coat);
  } else if (b == Begleiter.robi) {
    g.px(x + 2, y + 1, _iris2);
  } else {
    g.px(x, y + 2, coat);
    g.px(x + 4, y + 2, coat);
  }
}

/// Mini-Grummel, 8 × 8 Pixel, für HUD und Mut-Buch (ux-spec 4.2/8.3.2).
/// Alle neun Stufen sind unterscheidbar: Schmollmund, Lächeln, Schleife,
/// Ärmchen, blaue Augen, Püppchen, Mütze, Funkeln, Stern und Nachtlicht.
/// Nie Zähne. [x]/[y] sind die linke obere Ecke.
void drawGrummelMini(Px g, num x, num y, int stufe) {
  final st = stufe.clamp(0, 8);
  const body = [
    '..####..',
    '.######.',
    '########',
    '########',
    '########',
    '.######.',
    '..####..',
  ];
  for (var row = 0; row < body.length; row++) {
    for (var col = 0; col < body[row].length; col++) {
      if (body[row][col] != '#') continue;
      final rand = row == 0 || row == body.length - 1 || col == 0 || col == 7;
      g.px(x + col, y + row, rand ? _out : _b);
    }
  }
  // Augen
  for (final ex in [2, 5]) {
    g.px(x + ex, y + 3, st >= 4 ? _iris2 : _iris1);
    g.px(x + ex, y + 4, st >= 4 ? _iris2 : _iris1);
  }
  // Wangen (ab Stufe 0)
  g.px(x + 1, y + 4, _cheek);
  g.px(x + 6, y + 4, _cheek);
  // Mund: Stufe 0 kleiner Schmollmund, ab Stufe 1 rundes Lächeln
  if (st == 0) {
    g.px(x + 3, y + 5, _mouth);
    g.px(x + 4, y + 5, _mouth);
  } else {
    g.px(x + 2, y + 5, _mouth);
    g.px(x + 3, y + 6, _mouth);
    g.px(x + 4, y + 6, _mouth);
    g.px(x + 5, y + 5, _mouth);
  }
  // Schleife oben links
  if (st >= 2) {
    g.px(x - 1, y + 1, _bow);
    g.px(x, y + 1, _capY);
    g.px(x, y + 2, _bow);
  }
  // winkendes Ärmchen rechts
  if (st >= 3 && st < 5) {
    g.px(x + 7, y + 4, _b);
    g.px(x + 7, y + 3, _b);
  }
  // Mini-Begleiter links unten
  if (st >= 5) {
    g.px(x, y + 5, _capY);
    g.px(x, y + 6, _capW);
    g.px(x + 1, y + 6, _capW);
  }
  // Zipfelmütze
  if (st >= 6) {
    g.rect(x + 1, y - 1, 6, 1, _capW);
    g.px(x, y - 2, _capW);
    g.px(x + 5, y - 1, _capY);
  }
  // Sternenstaub und Wangen
  if (st >= 7) {
    g.px(x - 1, y + 6, _lamp2);
    g.px(x + 8, y + 2, _capY);
    g.px(x + 8, y + 7, _lamp2);
  }
  // Traumwächter: Stern auf der Mütze und Nachtlicht
  if (st >= 8) {
    g.px(x + 3, y - 3, _lamp2);
    g.px(x + 4, y - 3, _capY);
    g.rect(x + 7, y + 5, 2, 3, _lamp1);
    g.px(x + 7, y + 5, _lamp2);
  }
}

/// Kleiner Funkel (aus den Mockups).
void sparkle(Px g, num x, num y, bool on) {
  g.px(x, y, hex('#ffffff'));
  if (on) {
    final c = hex('#fff6c2');
    g.px(x - 1, y, c);
    g.px(x + 1, y, c);
    g.px(x, y - 1, c);
    g.px(x, y + 1, c);
  }
}

/// „Zzz“ wie bei den schlafenden Schäfchen.
void drawZ(Px g, num x, num y, bool big) {
  const small = ['##', '.#', '##'];
  const large = ['###', '..#', '.#.', '#..', '###'];
  final z = big ? large : small;
  final shade = hex('#4d5a78'), white = hex('#ffffff');
  for (var r = 0; r < z.length; r++) {
    for (var c = 0; c < z[r].length; c++) {
      if (z[r][c] != '#') continue;
      g.px(x + c + 1, y + r + 1, shade);
      g.px(x + c, y + r, white);
    }
  }
}
