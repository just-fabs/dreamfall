import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/grummel_items.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter/painting.dart' show HSVColor;
import 'package:flutter_test/flutter_test.dart';

/// Strang C, Teil 2a: Item-Sprites (28 + Nachtlicht) und Grummel trägt Items
/// (ux-spec 8.5.1/8.5.2).

const _b = 128, _h = 128, _cx = 64, _cy = 76;

/// Zeichnet auf 128 × 128 px (grauer Grund) und liefert die RGBA-Bytes.
Future<Uint8List> _rendern(
  WidgetTester tester,
  void Function(Px g) male,
) async {
  final bytes = await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    final g = Px(canvas);
    g.rect(0, 0, _b, _h, hex('#a0a0a0'));
    male(g);
    g.flush();
    final img = await rec.endRecording().toImage(_b, _h);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

int _unterschiede(Uint8List a, Uint8List b) {
  var n = 0;
  for (var i = 0; i < a.length; i += 4) {
    if (a[i] != b[i] || a[i + 1] != b[i + 1] || a[i + 2] != b[i + 2]) n++;
  }
  return n;
}

Future<Uint8List> _grummel(
  WidgetTester tester,
  int r,
  int stufe,
  Map<ItemSlot, String> items,
) => _rendern(
  tester,
  (g) => drawGrummelStufe(g, _cx, _cy, r, stufe, 1.0, items: items),
);

/// Kleinste Box, in der sich zwei Bilder unterscheiden (null = gleich).
({int x0, int y0, int x1, int y1})? _box(Uint8List a, Uint8List b) {
  int? x0, y0, x1, y1;
  for (var i = 0; i < a.length; i += 4) {
    if (a[i] == b[i] && a[i + 1] == b[i + 1] && a[i + 2] == b[i + 2]) continue;
    final p = i ~/ 4, x = p % _b, y = p ~/ _b;
    x0 = x0 == null || x < x0 ? x : x0;
    y0 = y0 == null || y < y0 ? y : y0;
    x1 = x1 == null || x > x1 ? x : x1;
    y1 = y1 == null || y > y1 ? y : y1;
  }
  return x0 == null ? null : (x0: x0, y0: y0!, x1: x1!, y1: y1!);
}

void main() {
  final alle = [...itemPool, nachtlicht];

  group('Item-Sprites', () {
    test('jedes der 28 Items und das Nachtlicht hat einen Sprite-Satz', () {
      expect(alle, hasLength(29));
      expect(itemSpriteIds.toSet(), {for (final i in alle) i.id});
      for (final i in alle) {
        expect(itemSprites(i.id), isNotNull, reason: i.id);
        expect(spritesVon(i).id, i.id);
      }
      expect(itemSprites('gibtsnicht'), isNull);
      expect(itemSprites(null), isNull);
    });

    test('Master: nicht leer, höchstens 16 × 16, rechteckig, Umriss rundum', () {
      for (final i in alle) {
        final rows = spritesVon(i).grossRows;
        expect(rows, isNotEmpty, reason: i.id);
        final w = rows.first.length;
        expect(rows.every((r) => r.length == w), isTrue, reason: '${i.id} eckig');
        expect(w, lessThanOrEqualTo(itemGrossMax), reason: '${i.id} Breite');
        expect(rows.length, lessThanOrEqualTo(itemGrossMax), reason: i.id);
        final farbig = rows.join().replaceAll('.', '').replaceAll('k', '');
        expect(farbig.length, greaterThan(12), reason: '${i.id} zu leer');
        // Umriss: der Rand des Rasters ist leer oder Tinte, nie Farbe.
        expect(rows.first.replaceAll('.', '').replaceAll('k', ''), isEmpty);
        expect(rows.last.replaceAll('.', '').replaceAll('k', ''), isEmpty);
        final sprite = spritesVon(i).gross;
        expect(sprite.width, w);
        expect(sprite.height, rows.length);
      }
    });

    test('Mittlere Variante nur für Kopf, Gesicht, Hand, Daneben (≤ 9 px)', () {
      const mit = {
        ItemSlot.kopf,
        ItemSlot.gesicht,
        ItemSlot.hand,
        ItemSlot.daneben,
      };
      for (final i in alle) {
        final sp = spritesVon(i);
        if (mit.contains(i.slot)) {
          final rows = sp.mittelRows;
          expect(rows, isNotNull, reason: i.id);
          expect(rows!.join().replaceAll('.', '').replaceAll('k', ''),
              isNotEmpty, reason: '${i.id} mittel leer');
          expect(rows.first.length, lessThanOrEqualTo(itemMittelMax));
          expect(rows.length, lessThanOrEqualTo(itemMittelMax));
          expect(sp.mittel, isNotNull);
        } else {
          expect(sp.mittelRows, isNull, reason: i.id);
        }
      }
    });

    test('Kopf-Items haben ein 3 × 3-Farbsymbol, sonst gibt es keins', () {
      for (final i in alle) {
        final k = spritesVon(i).klein;
        if (i.slot == ItemSlot.kopf) {
          expect(k, isNotNull, reason: i.id);
          expect(k!.width, itemKleinMass);
          expect(k.height, itemKleinMass);
          expect(k.rows.join().replaceAll('.', ''), isNotEmpty);
        } else {
          expect(k, isNull, reason: i.id);
        }
      }
    });

    test('Paar-Items (Füße, Flügel) teilen sich in zwei gleich breite Hälften',
        () {
      for (final i in alle) {
        final sp = spritesVon(i);
        if (i.slot == ItemSlot.fuesse || i.id == 'feenfluegel') {
          expect(sp.paar, isTrue, reason: i.id);
          expect(sp.links.width, sp.rechts.width);
          expect(sp.links.width * 2, sp.gross.width);
        }
      }
    });

    test('Farben: Spielgrafik, kein Lila oder Blau als Hauptfarbe', () {
      // Palette durchsehen: kein Farbton im Bereich Blau/Lila (200–320°)
      // außer dem blassen Glas der Taucherbrille und der Seifenblasen.
      for (final i in alle) {
        final pal = spritesVon(i).gross.pal;
        final benutzt = spritesVon(i).grossRows.join().split('').toSet()
          ..remove('.');
        for (final z in benutzt) {
          final c = pal[z]!;
          final hsv = HSVColor.fromColor(c);
          final glas = i.id == 'taucherbrille' || i.id == 'seifenblasen';
          if (glas) continue;
          final lilaBlau = hsv.saturation > 0.25 &&
              hsv.hue >= 200 &&
              hsv.hue <= 320;
          expect(lilaBlau, isFalse, reason: '${i.id}: Farbe $z');
        }
      }
    });
  });

  group('Grummel trägt Items', () {
    testWidgets('jedes Item verändert Grummel (r 24, Stufe 0)', (tester) async {
      final leer = await _grummel(tester, 24, 0, const {});
      for (final i in alle) {
        final mit = await _grummel(tester, 24, 0, {i.slot: i.id});
        expect(
          _unterschiede(leer, mit),
          greaterThan(10),
          reason: '${i.id} (${i.slot.name}) ändert nichts',
        );
      }
    });

    testWidgets('jeder Slot verändert Grummel auch in Stufe 4', (tester) async {
      final leer = await _grummel(tester, 24, 4, const {});
      for (final slot in ItemSlot.values) {
        final i = itemsImSlot(slot).first;
        final mit = await _grummel(tester, 24, 4, {slot: i.id});
        expect(_unterschiede(leer, mit), greaterThan(10), reason: slot.name);
      }
    });

    testWidgets('Stufe 8 (B25): Hand-Item steht über dem Story-Nachtlicht', (
      tester,
    ) async {
      final leer = await _grummel(tester, 24, 8, const {});
      for (final id in ['eis', 'zauberstab']) {
        final hand = await _grummel(tester, 24, 8, {ItemSlot.hand: id});
        expect(_unterschiede(leer, hand), greaterThan(10), reason: '$id sichtbar');
        // Das Story-Nachtlicht bleibt unberührt: alles Neue liegt darüber
        // (Griff der Lampe bei cy − 2).
        final box = _box(leer, hand)!;
        expect(box.y1, lessThan(_cy - 2), reason: '$id über der Lampe');
      }
      // Ist das Hand-Item selbst das Nachtlicht, wird es nur einmal gezeichnet.
      final selbst = await _grummel(tester, 24, 8, {ItemSlot.hand: nachtlichtId});
      expect(_unterschiede(leer, selbst), 0, reason: 'Nachtlicht nur einmal');
      final kopf = await _grummel(tester, 24, 8, {ItemSlot.kopf: 'krone'});
      expect(_unterschiede(leer, kopf), greaterThan(10));
    });

    testWidgets('mittlere Größe (r 13): vier Slots sichtbar, drei nicht', (
      tester,
    ) async {
      final leer = await _grummel(tester, 13, 0, const {});
      for (final slot in ItemSlot.values) {
        final i = itemsImSlot(slot).first;
        final mit = await _grummel(tester, 13, 0, {slot: i.id});
        final sichtbar = itemSlotSichtbar(slot, ItemLod.mittel);
        expect(
          _unterschiede(leer, mit) > 0,
          sichtbar,
          reason: '${slot.name} bei r 13',
        );
      }
    });

    testWidgets('kleine Größe (r 6): nur das Kopf-Item', (tester) async {
      final leer = await _grummel(tester, 6, 0, const {});
      for (final slot in ItemSlot.values) {
        final i = itemsImSlot(slot).first;
        final mit = await _grummel(tester, 6, 0, {slot: i.id});
        expect(
          _unterschiede(leer, mit) > 0,
          slot == ItemSlot.kopf,
          reason: '${slot.name} bei r 6',
        );
      }
    });

    testWidgets('Kopf-Item sitzt über der Zipfelmütze (Hutturm, ab Stufe 6)', (
      tester,
    ) async {
      final ohne = await _grummel(tester, 24, 6, const {});
      final mit = await _grummel(tester, 24, 6, {ItemSlot.kopf: 'krone'});
      final ohne5 = await _grummel(tester, 24, 5, const {});
      final mit5 = await _grummel(tester, 24, 5, {ItemSlot.kopf: 'krone'});
      final b6 = _box(ohne, mit)!, b5 = _box(ohne5, mit5)!;
      expect(b6.y1, lessThan(b5.y1), reason: 'höher als ohne Mütze');
    });

    testWidgets('Items bleiben im Bild und werden nicht abgeschnitten', (
      tester,
    ) async {
      for (final st in [0, 4, 8]) {
        final leer = await _grummel(tester, 24, st, const {});
        for (final i in alle) {
          final mit = await _grummel(tester, 24, st, {i.slot: i.id});
          final box = _box(leer, mit);
          if (box == null) continue; // Story-Nachtlicht verdeckt die Hand
          expect(box.x0, greaterThan(0), reason: '${i.id} st $st links');
          expect(box.y0, greaterThan(0), reason: '${i.id} st $st oben');
          expect(box.x1, lessThan(_b - 1), reason: '${i.id} st $st rechts');
          expect(box.y1, lessThan(_h - 1), reason: '${i.id} st $st unten');
        }
      }
    });

    testWidgets('Hand-Item lässt das Stummel-Ärmchen wachsen (Stufe 0)', (
      tester,
    ) async {
      final leer = await _grummel(tester, 24, 0, const {});
      final mit = await _grummel(tester, 24, 0, {ItemSlot.hand: 'eis'});
      final box = _box(leer, mit)!;
      expect(box.x0, lessThanOrEqualTo(_cx + 24),
          reason: 'Ärmchen beginnt am rechten Körperrand');
    });

    test('Slot-Positionen: Kopf oben, Füße unten, Daneben links', () {
      for (var st = 0; st <= 8; st++) {
        final m = GrummelMass(_cx, _cy, 24, st);
        final bild = spritesVon(itemMitId('krone')!).gross;
        final kopf = itemPlatz(ItemSlot.kopf, bild, m);
        final hals = itemPlatz(ItemSlot.hals, bild, m);
        final fuss = itemPlatz(ItemSlot.fuesse, bild, m);
        final dan = itemPlatz(ItemSlot.daneben, bild, m);
        final hand = itemPlatz(ItemSlot.hand, bild, m);
        expect(kopf.dy, lessThan(hals.dy));
        expect(hals.dy, lessThan(fuss.dy));
        expect(dan.dx, lessThan(_cx - 24));
        expect(hand.dx, greaterThan(_cx), reason: "Hand rechts");
      }
      expect(itemLod(24), ItemLod.gross);
      expect(itemLod(20), ItemLod.gross);
      expect(itemLod(19), ItemLod.mittel);
      expect(itemLod(10), ItemLod.mittel);
      expect(itemLod(9), ItemLod.klein);
    });
  });
}
