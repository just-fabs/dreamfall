// Grummel trägt Items (ux-spec 8.5.1): Slot-Positionen je Radius/Stufe als
// Daten und die vier Zeichenebenen, in denen [drawGrummelStufe] die Items
// über oder unter den Körper legt.
//
// Reihenfolge (Px bündelt je Farbe, deshalb `flush` zwischen den Ebenen):
// 1. hinten: Flügel, Rucksack (hinter dem Körper),
// 2. Körper: Pulli, Schwimmring, Träger, Hals, Füße (vor den Augen),
// 3. Gesicht: Brillen, Nase, Schnuller (über Augen und Mund),
// 4. oben: Kopf (über der Zipfelmütze), Hand (am Stummel-Ärmchen), Daneben.

import 'dart:math';
import 'dart:ui' show Offset;

import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/px.dart';

/// Welche Sprite-Größe zu welchem Grummel-Radius gehört (8.5.1).
enum ItemLod {
  /// Radius ≥ 20: alle 7 Slots, Master.
  gross,

  /// Radius 10–19: Kopf, Gesicht, Hand, Daneben, halbe Größe.
  mittel,

  /// Radius < 10: nur Kopf, 3 × 3-Symbol.
  klein,
}

/// Stufe der Item-Darstellung für einen Radius [r].
ItemLod itemLod(int r) => r >= 20
    ? ItemLod.gross
    : r >= 10
    ? ItemLod.mittel
    : ItemLod.klein;

/// Zeigt die Größe [lod] diesen Slot?
bool itemSlotSichtbar(ItemSlot slot, ItemLod lod) => switch (lod) {
  ItemLod.gross => true,
  ItemLod.mittel =>
    slot == ItemSlot.kopf ||
        slot == ItemSlot.gesicht ||
        slot == ItemSlot.hand ||
        slot == ItemSlot.daneben,
  ItemLod.klein => slot == ItemSlot.kopf,
};

/// Das Sprite, mit dem [sp] in Größe [lod] gezeichnet wird (`null` = nicht
/// sichtbar).
PixelSprite? itemBild(ItemSprites sp, ItemSlot slot, ItemLod lod) {
  if (!itemSlotSichtbar(slot, lod)) return null;
  return switch (lod) {
    ItemLod.gross => sp.gross,
    ItemLod.mittel => sp.mittel,
    ItemLod.klein => sp.klein,
  };
}

/// Maße eines Grummels, aus denen alle Slot-Positionen folgen. Dieselbe
/// Geometrie wie in [drawGrummelStufe] (Augen, Mund, Mütze).
class GrummelMass {
  GrummelMass(this.cx, this.cy, int r, int stufe)
    : rr = max(4, r),
      stufe = max(0, min(8, stufe)),
      er = max(1, (max(4, r) * 0.26 + 0.6).round()),
      abstand = max(
        max(1, (max(4, r) * 0.26 + 0.6).round()) + 2,
        (max(4, r) * 0.4).round(),
      ),
      ey = cy - (max(4, r) * 0.18).round(),
      mundY = cy + (max(4, r) * 0.38).round(),
      tief = max(1, min(4, (max(4, r) * 0.22).round()));

  final int cx, cy, rr, stufe, er, abstand, ey, mundY, tief;

  ItemLod get lod => itemLod(rr);

  /// Oberkante der Zipfelmütze (nur ab Stufe 6 sichtbar).
  int get muetzeY => cy - (rr * 0.95).round();
}

/// Linke obere Ecke von [bild] am Slot [slot]. [armHoch]: Das Ärmchen winkt
/// gerade und hebt das Hand-Item mit. [t] lässt schwebende Items wippen.
/// Für Gesicht liefert die Funktion die Mitte zwischen den Augen (diese
/// Items werden an Augen und Mund angepasst gezeichnet).
Offset itemPlatz(
  ItemSlot slot,
  PixelSprite bild,
  GrummelMass m, {
  bool armHoch = false,
  bool schwebt = false,
  double t = 0,
  int? griff,
}) {
  final w = bild.width, h = bild.height;
  switch (slot) {
    case ItemSlot.kopf:
      {
        final basis = m.stufe >= 6
            ? m.muetzeY - (m.lod == ItemLod.klein ? 4 : 3)
            : m.cy - (m.rr * 0.92).round() + (m.lod == ItemLod.klein ? 1 : 2);
        return Offset((m.cx - w ~/ 2).toDouble(), (basis - h).toDouble());
      }
    case ItemSlot.gesicht:
      return Offset(m.cx.toDouble(), m.ey.toDouble());
    case ItemSlot.hals:
      return Offset(
        (m.cx - w ~/ 2).toDouble(),
        (m.cy + (m.rr * 0.58).round()).toDouble(),
      );
    case ItemSlot.koerper:
      return Offset(
        (m.cx - m.rr + 5 - w).toDouble(),
        (m.cy - (m.rr * 0.1).round() - 4).toDouble(),
      );
    case ItemSlot.hand:
      {
        // Das Ärmchen endet bei cx + r + 2 (winkend 1): dort sitzt der Griff.
        final x = m.cx + m.rr + (armHoch ? 1 : 2) - (griff ?? w ~/ 2) + 1;
        final unten = m.cy + 4 - (armHoch ? 2 : 0);
        return Offset(x.toDouble(), (unten - h).toDouble());
      }
    case ItemSlot.fuesse:
      return Offset(
        (m.cx - (m.rr * 0.35).round() - w ~/ 2).toDouble(),
        (m.cy + (m.rr * 0.72).round()).toDouble(),
      );
    case ItemSlot.daneben:
      {
        final x = m.cx - (m.rr * 1.6).round() - w ~/ 2;
        // steht auf dem Wolkenboden (Unterkante der Stiefel), schwebt sonst
        final y = schwebt
            ? m.cy - (m.rr * 0.1).round() - h ~/ 2 + (sin(t * 2) * 1.5).round()
            : m.cy + (m.rr * 0.72).round() + 8 - h;
        return Offset(x.toDouble(), y.toDouble());
      }
  }
}

final _ink = hex('#2b1c12');
final _orange = hex('#ff9a5c');
final _orangeD = hex('#c9692e');
final _rot = hex('#e0605a');
final _rotD = hex('#b8443f');
final _gold = hex('#ffd25e');
final _creme = hex('#fdf8ef');
final _weiss = hex('#ffffff');
final _band = hex('#5c544c');
final _pulliH = hex('#c4bdb3');
final _pulliD = hex('#8f857a');
final _rosa = hex('#f4a6c0');
final _rosaD = hex('#d97ea0');

ItemSprites? _sp(Map<ItemSlot, String> items, ItemSlot slot) =>
    itemSprites(items[slot]);

bool _ist(Map<ItemSlot, String> items, ItemSlot slot, String id) =>
    items[slot] == id;

/// Ebene 1: hinter dem Körper (vor dem Körper zeichnen).
void zeichneItemsHinten(Px g, Map<ItemSlot, String> items, GrummelMass m) {
  if (m.lod != ItemLod.gross) return;
  final sp = _sp(items, ItemSlot.koerper);
  if (sp == null) return;
  if (sp.id == 'feenfluegel') {
    final y = m.cy - (m.rr * 0.2).round() - 6;
    g.image(sp.links.image, m.cx - m.rr + 4 - sp.links.width, y);
    g.image(sp.rechts.image, m.cx + m.rr - 4, y);
  } else if (sp.id == 'rucksack') {
    final p = itemPlatz(ItemSlot.koerper, sp.gross, m);
    g.image(sp.gross.image, p.dx, p.dy);
  }
}

/// Ebene 2: auf dem Körper, vor den Augen. [innen] sagt, ob ein Pixel zum
/// Körper gehört, aber nicht zum Umriss.
void zeichneItemsKoerper(
  Px g,
  Map<ItemSlot, String> items,
  GrummelMass m,
  bool Function(int x, int y) innen,
) {
  if (m.lod != ItemLod.gross) return;
  final kp = _sp(items, ItemSlot.koerper);
  if (kp != null) {
    if (_ist(items, ItemSlot.koerper, 'rucksack')) {
      // Träger vor dem Bauch
      final x = (m.rr * 0.5).round();
      final y0 = m.cy + 4, y1 = m.cy + (m.rr * 0.7).round() - 1;
      for (final sd in [-1, 1]) {
        g.rect(m.cx + sd * x - 1, y0, 2, y1 - y0, _orangeD);
      }
    } else if (_ist(items, ItemSlot.koerper, 'sternenpulli')) {
      _pulli(g, m, innen);
    } else if (_ist(items, ItemSlot.koerper, 'schwimmring')) {
      _schwimmring(g, m);
    }
  }
  final hals = _sp(items, ItemSlot.hals);
  if (hals != null) {
    final p = itemPlatz(ItemSlot.hals, hals.gross, m);
    g.image(hals.gross.image, p.dx, p.dy);
  }
  final fuesse = _sp(items, ItemSlot.fuesse);
  if (fuesse != null) {
    final p = itemPlatz(ItemSlot.fuesse, fuesse.links, m);
    final off = (m.rr * 0.35).round();
    g.image(fuesse.links.image, p.dx, p.dy);
    g.image(fuesse.rechts.image, (m.cx + off - fuesse.rechts.width ~/ 2), p.dy);
  }
}

void _pulli(Px g, GrummelMass m, bool Function(int, int) innen) {
  final y0 = m.cy + (m.rr * 0.3).round();
  // Ausschnitt um den Mund: dort bleibt Grummels Gesicht frei, der Rand ist
  // der orange Kragen.
  final bw = max(2, (m.rr * 0.28).round()) + 3;
  final rx = bw + 2.0, ry = m.tief + 3.0, my = m.mundY + 1.0;
  for (var y = y0; y <= m.cy + m.rr; y++) {
    for (var x = m.cx - m.rr; x <= m.cx + m.rr; x++) {
      if (!innen(x, y)) continue;
      final u = (x - m.cx) / rx, v = (y - my) / ry;
      final d = u * u + v * v;
      if (d < 1) continue;
      final kragen = d < 1.5 || y == y0;
      final schatten = (x - m.cx) + (y - m.cy) * 0.6 > m.rr * 0.45;
      g.px(x, y, kragen ? _orange : (schatten ? _pulliD : _pulliH));
    }
  }
  g.flush();
  // gelber Stern rechts unten
  const stern = ['..y..', '.yyy.', 'yyyyy', '.yyy.', '.y.y.'];
  final sx = m.cx + (m.rr * 0.55).round() - 2;
  final sy = m.cy + (m.rr * 0.5).round() - 2;
  for (var r = 0; r < stern.length; r++) {
    for (var c = 0; c < stern[r].length; c++) {
      if (stern[r][c] != 'y') continue;
      final x = sx + c, y = sy + r;
      if (innen(x, y)) g.px(x, y, _gold);
    }
  }
  g.flush();
}

void _schwimmring(Px g, GrummelMass m) {
  final rx = m.rr + 1.0;
  final ry = m.rr * 0.22 + 1;
  final my = m.cy + (m.rr * 0.42).round();
  for (var y = (my - ry).floor(); y <= (my + ry).ceil(); y++) {
    for (var x = m.cx - rx.ceil(); x <= m.cx + rx.ceil(); x++) {
      final u = (x - m.cx) / rx, v = (y - my) / ry;
      final d = u * u + v * v;
      if (d > 1 || d < 0.38) continue;
      final a = atan2(v, u) + pi;
      final streifen = (a * 12 / (2 * pi)).floor().isEven;
      final rand = d > 0.86 || d < 0.46;
      g.px(x, y, rand ? _ink : (streifen ? _orange : _creme));
    }
  }
  g.flush();
}

/// Ebene 3: Gesicht (nach Augen und Mund). Brillen passen sich den Augen an.
void zeichneItemsGesicht(Px g, Map<ItemSlot, String> items, GrummelMass m) {
  final id = items[ItemSlot.gesicht];
  if (id == null || !itemSlotSichtbar(ItemSlot.gesicht, m.lod)) return;
  switch (id) {
    case 'sonnenbrille':
      _brille(g, m, taucher: false);
    case 'taucherbrille':
      _brille(g, m, taucher: true);
    case 'clownsnase':
      _nase(g, m);
    case 'schnuller':
      _schnuller(g, m);
  }
}

void _brille(Px g, GrummelMass m, {required bool taucher}) {
  final lr = m.er + 1;
  for (final sd in [-1, 1]) {
    final ex = m.cx + sd * m.abstand;
    for (var dy = -lr; dy <= lr; dy++) {
      for (var dx = -lr; dx <= lr; dx++) {
        final d = dx * dx + dy * dy;
        if (d > lr * lr + 1) continue;
        final rand = d > (lr - 1) * (lr - 1);
        if (rand) {
          g.px(ex + dx, m.ey + dy, _orange);
        } else if (!taucher) {
          g.px(ex + dx, m.ey + dy, _ink);
        }
      }
    }
  }
  g.flush();
  // Steg und Bügel/Band
  final steg = m.abstand - lr + 1;
  g.rect(m.cx - steg, m.ey - 1, steg * 2 + 1, 2, _orange);
  for (final sd in [-1, 1]) {
    final ex = m.cx + sd * (m.abstand + lr);
    final bw = max(2, m.rr ~/ 6);
    g.rect(sd < 0 ? ex - bw + 1 : ex, m.ey - 1, bw, 2, taucher ? _band : _orange);
  }
  // Glanzpunkte
  for (final sd in [-1, 1]) {
    final ex = m.cx + sd * m.abstand;
    final gx = ex - lr ~/ 2 - 1, gy = m.ey - lr ~/ 2 - 1;
    g.px(gx, gy, _weiss);
    if (m.er >= 3) g.px(gx + 1, gy, _weiss);
  }
  g.flush();
}

void _nase(Px g, GrummelMass m) {
  final nr = max(2, (m.rr * 0.13).round());
  final ny = m.cy + (m.rr * 0.16).round();
  for (var dy = -nr; dy <= nr; dy++) {
    for (var dx = -nr; dx <= nr; dx++) {
      final d = dx * dx + dy * dy;
      if (d > nr * nr + 1) continue;
      final rand = d > (nr - 1) * (nr - 1) + 1;
      g.px(
        m.cx + dx,
        ny + dy,
        rand ? _rotD : (dx + dy > nr * 0.7 ? _rotD : _rot),
      );
    }
  }
  g.flush();
  g.px(m.cx - nr ~/ 2, ny - nr ~/ 2, _weiss);
  g.flush();
}

void _schnuller(Px g, GrummelMass m) {
  final sw = max(5, (m.rr * 0.4).round());
  final y = m.mundY - 1;
  // Ring unter dem Schild
  final rad = max(2, sw ~/ 3);
  final ry0 = y + 3 + rad;
  for (var dy = -rad; dy <= rad; dy++) {
    for (var dx = -rad; dx <= rad; dx++) {
      final d = dx * dx + dy * dy;
      if (d <= rad * rad && d > (rad - 1) * (rad - 1)) {
        g.px(m.cx + dx, ry0 + dy, _gold);
      }
    }
  }
  g.flush();
  g.rect(m.cx - sw ~/ 2 - 1, y - 1, sw + 2, 5, _ink);
  g.rect(m.cx - sw ~/ 2, y, sw, 3, _rosa);
  g.rect(m.cx - sw ~/ 2, y + 2, sw, 1, _rosaD);
  g.rect(m.cx - 1, y, 2, 2, _gold);
  g.rect(m.cx - sw ~/ 2 + 1, y, 1, 1, _creme);
}

/// Ebene 4: Kopf, Hand und Daneben (ganz oben). [handAn] bestimmt, ob das
/// Hand-Item an der Hand gezeichnet wird (ab Stufe 8 hält die Hand das
/// Nachtlicht der Geschichte). [handNebenLampe]: Das Hand-Item wird dann
/// über dem Nachtlicht der Geschichte gezeigt (B25); ist es selbst das
/// Nachtlicht, bleibt es bei dem einen aus der Geschichte. [armHoch]:
/// Ärmchen winkt.
void zeichneItemsOben(
  Px g,
  Map<ItemSlot, String> items,
  GrummelMass m, {
  required bool handAn,
  required bool armHoch,
  required double t,
  bool handNebenLampe = false,
}) {
  for (final slot in [ItemSlot.daneben, ItemSlot.hand, ItemSlot.kopf]) {
    if (slot == ItemSlot.hand && handNebenLampe) {
      _handItemUeberLampe(g, items, m);
      continue;
    }
    if (slot == ItemSlot.hand && !handAn) continue;
    final sp = _sp(items, slot);
    if (sp == null) continue;
    final bild = itemBild(sp, slot, m.lod);
    if (bild == null) continue;
    final p = itemPlatz(
      slot,
      bild,
      m,
      armHoch: armHoch,
      schwebt: sp.schwebt,
      t: t,
      griff: sp.griffFuer(bild),
    );
    g.image(bild.image, p.dx, p.dy);
  }
}

/// Stufe 8 (B25): Das getragene Hand-Item steht mittig über dem Nachtlicht
/// der Geschichte (Lampe bei `cx + r + 4`, Griff bei `cy − 2`).
void _handItemUeberLampe(
  Px g,
  Map<ItemSlot, String> items,
  GrummelMass m,
) {
  if (_ist(items, ItemSlot.hand, nachtlichtId)) return;
  final sp = _sp(items, ItemSlot.hand);
  if (sp == null) return;
  final bild = itemBild(sp, ItemSlot.hand, m.lod);
  if (bild == null) return;
  final x = m.cx + m.rr + 5 - bild.width ~/ 2;
  final y = m.cy - 3 - bild.height;
  g.image(bild.image, x.toDouble(), y.toDouble());
}

/// Trägt Grummel ein Hand-Item, das in dieser Größe sichtbar ist? Dann
/// wächst das Stummel-Ärmchen (auch vor Stufe 3).
bool traegtHandItem(Map<ItemSlot, String> items, GrummelMass m) {
  final sp = _sp(items, ItemSlot.hand);
  return sp != null && itemBild(sp, ItemSlot.hand, m.lod) != null;
}
