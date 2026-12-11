import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/farben.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// R5-02 / B29: Hilfe-Punkte im Hilfe-Knopf. Vorhanden = voll gefüllt (dunkel),
/// verbraucht = nur Ring (innen Knopffarbe). Geprüft per Mittelpixel je Punkt
/// auf dem echten Knopf (`pixelButton` + `zeichneHilfePunkte`).

const _breite = 128;
const _hoehe = 244;
const _outDir = 'build/screenshots';

int _rgb(int r, int g, int b) => (r << 16) | (g << 8) | b;

Future<Uint8List> _zeichne(WidgetTester tester, int max, int rest) async {
  final bytes = await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final g = Px(ui.Canvas(rec));
    g.rect(0, 0, _breite, _hoehe, hex('#4a2f1b'));
    final (x, y, w, h) = helpRect;
    pixelButton(g, x, y, w, h, fill: KinderFarben.aktionHex);
    zeichneHilfePunkte(
      g,
      x: x + w - 12,
      y: y,
      max: max,
      rest: rest,
      innen: goldC,
    );
    g.flush();
    final img = await rec.endRecording().toImage(_breite, _hoehe);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  });
  return bytes!;
}

int _pixel(Uint8List d, int x, int y) {
  final i = (y * _breite + x) * 4;
  return _rgb(d[i], d[i + 1], d[i + 2]);
}

/// Mittelpixel (obere linke Innenzelle) je Punkt, in Zeichenreihenfolge.
List<int> _mitten(Uint8List d, int max) {
  final (x, y, w, _) = helpRect;
  return [
    for (var i = 0; i < max; i++)
      _pixel(
        d,
        (x + w - 12 + (max > 2 ? i % 2 : i) * 5).round() + 1,
        (y + (max > 2 ? 4 + (i ~/ 2) * 6 : 7)).round() + 1,
      ),
  ];
}

double _lum(int c) {
  double k(int v) {
    final s = v / 255;
    return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * k((c >> 16) & 255) +
      0.7152 * k((c >> 8) & 255) +
      0.0722 * k(c & 255);
}

double _kontrast(int a, int b) {
  final l1 = _lum(a), l2 = _lum(b);
  return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05);
}

Future<void> _png(WidgetTester tester, Uint8List rgba, String name) async {
  // Hilfe-Knopf-Ausschnitt, 8-fach vergrößert (Nearest, Pixel bleiben scharf).
  const s = 8, x0 = 20, y0 = 217, bw = 90, bh = 26;
  final out = Uint8List(bw * s * bh * s * 4);
  for (var y = 0; y < bh * s; y++) {
    for (var x = 0; x < bw * s; x++) {
      final src = ((y0 + y ~/ s) * _breite + x0 + x ~/ s) * 4;
      final dst = (y * bw * s + x) * 4;
      out.setRange(dst, dst + 4, rgba.sublist(src, src + 4));
    }
  }
  await tester.runAsync(() async {
    final buf = await ui.ImmutableBuffer.fromUint8List(out);
    final desc = ui.ImageDescriptor.raw(
      buf,
      width: bw * s,
      height: bh * s,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await desc.instantiateCodec();
    final img = (await codec.getNextFrame()).image;
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  final voll = _rgb(0x2b, 0x1c, 0x12); // inkC
  final knopf = _rgb(0xff, 0xd2, 0x5e); // Knopffarbe (goldC)

  testWidgets('1/4: genau 1 gefüllter Punkt, 3 Ringe', (tester) async {
    final d = await _zeichne(tester, 4, 1);
    expect(_mitten(d, 4), [voll, knopf, knopf, knopf]);
    await _png(tester, d, 'hilfe-punkte-1von4');
  });

  testWidgets('4/4: alle 4 gefüllt', (tester) async {
    final d = await _zeichne(tester, 4, 4);
    expect(_mitten(d, 4), [voll, voll, voll, voll]);
    await _png(tester, d, 'hilfe-punkte-4von4');
  });

  testWidgets('0/4: 4 Ringe', (tester) async {
    final d = await _zeichne(tester, 4, 0);
    expect(_mitten(d, 4), [knopf, knopf, knopf, knopf]);
  });

  testWidgets('2/2, 1/2 und 0/2 (ab 6 Jahren)', (tester) async {
    expect(_mitten(await _zeichne(tester, 2, 2), 2), [voll, voll]);
    final eins = await _zeichne(tester, 2, 1);
    expect(_mitten(eins, 2), [voll, knopf]);
    await _png(tester, eins, 'hilfe-punkte-1von2');
    final null0 = await _zeichne(tester, 2, 0);
    expect(_mitten(null0, 2), [knopf, knopf]);
    await _png(tester, null0, 'hilfe-punkte-0von2');
  });

  // R5-02a: Der Aufruf im echten Hilfe-Knopf (`MinigameView._helpBar`) bekommt
  // Höchstwert und Rest des Rätsels, nicht eines von beiden vertauscht.
  for (final (rest, max) in [(1, 4), (4, 4), (0, 4), (2, 2), (1, 2)]) {
    testWidgets('Hilfe-Knopf im Spiel zeichnet $rest von $max', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      letzteHilfePunkte = null;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: minigameViewFor(
              createPuzzle(MinigameType.sudoku, 1, Random(1)),
              scale: 2,
              onSolved: () {},
              onFailed: () {},
              hilfen: rest,
              hilfenMax: max,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await dismissIntro(tester);
      await tester.pump(const Duration(milliseconds: 50));
      expect(letzteHilfePunkte, (max: max, rest: rest));
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('Kontrast gefüllter Punkt gegen Knopf ≥ 3:1', () {
    expect(_kontrast(voll, knopf), greaterThanOrEqualTo(3));
  });
}
