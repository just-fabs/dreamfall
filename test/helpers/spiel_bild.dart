import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ein Bild des laufenden Spiels, abfragbar in Welt-Pixeln.
class SpielBild {
  SpielBild._(this.g, this.img, this.daten, this.dpr);

  /// Nimmt die `RepaintBoundary` mit [key] in Gerätepixeln auf.
  static Future<SpielBild> von(
    WidgetTester tester,
    DreamfallGame g,
    GlobalKey key, {
    double dpr = 3,
  }) async {
    late SpielBild b;
    await tester.runAsync(() async {
      final img =
          await (key.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: dpr);
      b = SpielBild._(g, img, (await img.toByteData())!, dpr);
    });
    return b;
  }

  final DreamfallGame g;
  final ui.Image img;
  final ByteData daten;
  final double dpr;

  double get n => g.camera.viewfinder.zoom * dpr;

  Offset punkt(double wx, double wy) {
    final p = g.camera.viewfinder.position;
    return Offset(
      (wx - p.x) * n + g.size.x / 2 * dpr,
      (wy - p.y) * n + g.size.y / 2 * dpr,
    );
  }

  /// Farbe des Welt-Pixels ([wx], [wy]); er muss im Bild liegen.
  Color farbe(num wx, num wy) {
    final o = punkt(wx + 0.5, wy + 0.5);
    expect(o.dx, inInclusiveRange(0, img.width - 1), reason: 'im Bild');
    expect(o.dy, inInclusiveRange(0, img.height - 1), reason: 'im Bild');
    final v = daten.getUint32((o.dy.floor() * img.width + o.dx.floor()) * 4);
    return Color(((v & 0xFF) << 24) | (v >> 8));
  }

  /// Schreibt `<name>-phone.png` (ganzes Bild) und `<name>.png` (Ausschnitt
  /// [welt]) nach `build/screenshots/`.
  Future<void> speichere(WidgetTester tester, String name, Rect welt) async {
    await tester.runAsync(() async {
      const dir = 'build/screenshots';
      Directory(dir).createSync(recursive: true);
      Future<void> datei(ui.Image i, String n) async {
        final d = await i.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$n.png').writeAsBytesSync(d!.buffer.asUint8List());
      }

      await datei(img, '$name-phone');
      final r = Rect.fromPoints(
        punkt(welt.left, welt.top),
        punkt(welt.right, welt.bottom),
      );
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(
        img,
        r,
        Offset.zero & r.size,
        Paint()..filterQuality = FilterQuality.none,
      );
      await datei(
        await rec.endRecording().toImage(r.width.round(), r.height.round()),
        name,
      );
    });
  }
}
