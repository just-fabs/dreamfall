import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter_test/flutter_test.dart';

/// Grummel freundlicher (ux-spec 8.3.2): neue Farben, Schmollmund/Lächeln,
/// nie Zähne, Stufen unterscheidbar, Ankerpunkte für die Items (Strang C).
const _b = 64, _cx = 32, _cy = 36, _r = 14;

/// Zeichnet mit [male] auf 64 × 64 px und liefert die RGBA-Bytes.
Future<Uint8List> _rendern(
  WidgetTester tester,
  void Function(Px g) male, {
  int breite = _b,
}) async {
  final bytes = await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    final g = Px(canvas);
    // heller Hintergrund, damit „kein Pixel“ von „Farbe“ zu trennen ist
    g.rect(0, 0, breite, _b, hex('#a0a0a0'));
    male(g);
    g.flush();
    final img = await rec.endRecording().toImage(breite, _b);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

Future<Uint8List> _stufe(
  WidgetTester tester,
  int stufe, {
  double t = 1.0,
  ui.Color? nebel,
}) => _rendern(
  tester,
  (g) => drawGrummelStufe(g, _cx, _cy, _r, stufe, t, nebel: nebel == null ? null : (_, _) => nebel),
);

int _unterschiede(Uint8List a, Uint8List b) {
  var n = 0;
  for (var i = 0; i < a.length; i += 4) {
    if (a[i] != b[i] || a[i + 1] != b[i + 1] || a[i + 2] != b[i + 2]) n++;
  }
  return n;
}

({int r, int g, int b}) _pixel(Uint8List d, int x, int y, {int breite = _b}) {
  final i = (y * breite + x) * 4;
  return (r: d[i], g: d[i + 1], b: d[i + 2]);
}

void main() {
  testWidgets('Stufen 0 bis 8 sind paarweise unterscheidbar', (tester) async {
    final bilder = [for (var s = 0; s <= 8; s++) await _stufe(tester, s)];
    for (var a = 0; a <= 8; a++) {
      for (var b = a + 1; b <= 8; b++) {
        expect(
          _unterschiede(bilder[a], bilder[b]),
          greaterThan(0),
          reason: 'Stufe $a und $b sehen gleich aus',
        );
      }
    }
    // Stufe 0 (Schmollmund + Brauen) und 1 (Lächeln) unterscheiden sich
    // deutlich im Gesicht.
    expect(_unterschiede(bilder[0], bilder[1]), greaterThan(8));
  });

  testWidgets('nie Zähne: kein weißes Pixel im Mundbereich, Stufen 0–8', (
    tester,
  ) async {
    for (var s = 0; s <= 8; s++) {
      final d = await _stufe(tester, s);
      for (var y = _cy + 4; y <= _cy + 9; y++) {
        for (var x = _cx - 6; x <= _cx + 6; x++) {
          final p = _pixel(d, x, y);
          expect(
            p.r >= 0xf0 && p.g >= 0xf0 && p.b >= 0xe0,
            isFalse,
            reason: 'Stufe $s: helles Zahn-Pixel bei ($x, $y)',
          );
        }
      }
    }
  });

  testWidgets('Körper #6b7599 mit Umriss #2b2420, gelbe Iris, rosa Wangen', (
    tester,
  ) async {
    final d = await _stufe(tester, 1);
    final farben = <int>{};
    for (var y = 0; y < _b; y++) {
      for (var x = 0; x < _b; x++) {
        final p = _pixel(d, x, y);
        farben.add((p.r << 16) | (p.g << 8) | p.b);
      }
    }
    expect(farben, contains(0x6b7599), reason: 'Körper');
    expect(farben, contains(0x2b2420), reason: 'Umriss');
    expect(farben, contains(0xffd25e), reason: 'gelbe Iris (Stufe < 4)');
    expect(farben, contains(0xff9f9f), reason: 'rosa Wangen ab Stufe 0');
    expect(farben, isNot(contains(0x2e3550)), reason: 'alter dunkler Körper');
    expect(farben, isNot(contains(0x0e0c12)), reason: 'alter Umriss');
  });

  testWidgets('Stufe 0 hat Brauen, Stufe 1 nicht (Pixel über dem Auge)', (
    tester,
  ) async {
    final s0 = await _stufe(tester, 0);
    final s1 = await _stufe(tester, 1);
    // Brauenzeile liegt über den Augen (er + 2 über ey, ey = cy − 3).
    const ey = _cy - 3;
    final er = (_r * 0.26 + 0.6).round();
    var dunkel0 = 0, dunkel1 = 0;
    for (var x = _cx - 12; x <= _cx + 12; x++) {
      for (var y = ey - er - 4; y <= ey - er - 2; y++) {
        final a = _pixel(s0, x, y), b = _pixel(s1, x, y);
        if (a.r == 0x2b && a.g == 0x24) dunkel0++;
        if (b.r == 0x2b && b.g == 0x24) dunkel1++;
      }
    }
    expect(dunkel0, greaterThan(dunkel1), reason: 'Brauen nur in Stufe 0');
  });

  testWidgets('Nebel-Saum: Pixel in der Farbe der Nebelphase am Saum', (
    tester,
  ) async {
    final nebel = nebelPhasen[nebelMint].fuellung;
    final mit = await _stufe(tester, 1, nebel: nebel);
    final ohne = await _stufe(tester, 1);
    expect(_unterschiede(mit, ohne), greaterThan(5));
    var treffer = 0;
    for (var y = _cy + 5; y < _b; y++) {
      for (var x = 0; x < _b; x++) {
        final p = _pixel(mit, x, y);
        if (p.r == 0x8f && p.g == 0xe3 && p.b == 0xb0) treffer++;
      }
    }
    expect(treffer, greaterThan(0));
  });

  testWidgets('Mini-Grummel: alle neun Stufen unterscheidbar, Stufe 0 ≠ 1', (
    tester,
  ) async {
    final bilder = <Uint8List>[];
    for (var s = 0; s <= 8; s++) {
      bilder.add(await _rendern(tester, (g) => drawGrummelMini(g, 24, 28, s)));
    }
    for (var a = 0; a <= 8; a++) {
      for (var b = a + 1; b <= 8; b++) {
        expect(_unterschiede(bilder[a], bilder[b]), greaterThan(0));
      }
    }
  });

  test('Ankerpunkte für die sieben Item-Slots (Strang C)', () {
    for (var st = 0; st <= 8; st++) {
      final a = grummelAnker(_cx, _cy, _r, st);
      expect(a.keys.toSet(), GrummelSlot.values.toSet());
      expect(GrummelSlot.values, hasLength(7));
      expect(a[GrummelSlot.kopf]!.dy, lessThan(a[GrummelSlot.gesicht]!.dy));
      expect(a[GrummelSlot.gesicht]!.dy, lessThan(a[GrummelSlot.hals]!.dy));
      expect(a[GrummelSlot.hals]!.dy, lessThan(a[GrummelSlot.fuesse]!.dy));
      expect(a[GrummelSlot.hand]!.dx, greaterThanOrEqualTo(_cx + _r));
      // Daneben steht links (8.5.1), die Hand rechts.
      expect(a[GrummelSlot.daneben]!.dx, lessThan(_cx - _r));
    }
    // Mit Zipfelmütze (ab Stufe 6) sitzt der Kopf-Anker höher.
    expect(
      grummelAnker(_cx, _cy, _r, 6)[GrummelSlot.kopf]!.dy,
      lessThan(grummelAnker(_cx, _cy, _r, 5)[GrummelSlot.kopf]!.dy),
    );
  });
}
