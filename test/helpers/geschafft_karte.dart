import 'dart:io';
import 'dart:ui' as ui;

import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'profile_rig.dart';

/// Hilfen für die Tests von Geschafft-Karte, Mut-Buch und Summe 120
/// (UX-Spec 11.6).

/// Die echte Schrift: Ohne sie misst der Test Kästchen statt Buchstaben.
Future<void> ladeSchrift() async {
  final bytes = File('assets/fonts/PressStart2P-Regular.ttf').readAsBytesSync();
  final loader = FontLoader('PressStart2P')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

/// Bildschirm von [w] × [h] dp.
void setzeBildschirm(WidgetTester tester, double w, double h, double dpr) {
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = Size(w * dpr, h * dpr);
  addTearDown(tester.view.reset);
}

/// Alles geholt, was es gibt: 64 + 32 + 24 = 120 Mut-Sterne, längster Name.
Profil profil120({int naechstesLevel = 16, bool fertig = false}) =>
    testProfil(
      name: 'WWWWWWWWWW',
      naechstesLevel: naechstesLevel,
      sterne: List.filled(16, 4),
      geschafft: [for (var i = 0; i < 16; i++) fertig || i < 15],
      reisen: fertig ? 1 : 0,
    ).copyWith(
      fundeLevel: List.filled(16, 2),
      schaefchenLevel: [0, 0, 1, 1, 1, 1, ...List.filled(10, 2)],
    );

/// Zeigt nur die Karte, mit [s] dp je Karten-Pixel.
Future<void> zeigeKarte(
  WidgetTester tester, {
  required double s,
  required int r,
  required int f,
  required int schafe,
  bool hilfe = false,
  double textFaktor = 1,
}) async {
  final g = DreamfallGame(seed: 1)..pixelScale.value = s;
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textFaktor)),
        child: child!,
      ),
      home: Material(
        child: MessageCard(
          game: g,
          title: 'Guten Morgen!',
          text: 'Du hast es\ngeschafft!',
          sterne: (raetsel: r, gefunden: f, schaefchen: schafe),
          zusatzzeile: hilfe ? '+1 Hilfe zurück!' : null,
          button: 'Nächste Nacht',
          onPressed: () {},
          zweiterKnopf: 'Mut-Buch',
          onZweit: () {},
          sprechen: () {},
          aufwachen: true,
        ),
      ),
    ),
  );
}

/// Rechteck der Karte in dp.
Rect kartenRect(WidgetTester tester) => tester.getRect(
  find
      .ancestor(
        of: find.byKey(const ValueKey('karte-haupt')),
        matching: find.byType(Stack),
      )
      .first,
);

/// Rechteck von [finder] in Karten-Pixeln.
Rect inKarte(WidgetTester tester, Finder finder, double s) {
  final k = kartenRect(tester), r = tester.getRect(finder);
  return Rect.fromLTRB(
    (r.left - k.left) / s,
    (r.top - k.top) / s,
    (r.right - k.left) / s,
    (r.bottom - k.top) / s,
  );
}

/// Alle gezeichneten Texte mit ihrem Rechteck auf dem Bildschirm (dp) und dem
/// Faktor, um den sie geschrumpft sind.
List<({String text, Rect rect, double faktor})> gezeichneteTexte(
  WidgetTester tester,
) => [
  for (final e in find.byType(RichText).evaluate())
    if (e.renderObject case final RenderParagraph p)
      (
        text: p.text.toPlainText(),
        rect: MatrixUtils.transformRect(
          p.getTransformTo(null),
          Offset.zero & p.size,
        ),
        faktor: p.getTransformTo(null).entry(0, 0),
      ),
];

/// Aufnahme einer `RepaintBoundary` in Gerätepixeln.
class Aufnahme {
  Aufnahme._(this.img, this._daten, this.dpr);

  static Future<Aufnahme> von(WidgetTester tester, GlobalKey key) async {
    late Aufnahme a;
    await tester.runAsync(() async {
      final dpr = tester.view.devicePixelRatio;
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: dpr);
      a = Aufnahme._(img, (await img.toByteData())!, dpr);
    });
    return a;
  }

  final ui.Image img;
  final ByteData _daten;
  final double dpr;

  /// Farbe des Karten-Pixels ([x], [y]) einer Fläche ab [ecke] (dp).
  Color farbe(Offset ecke, double s, num x, num y) {
    final px = ((ecke.dx + (x + 0.5) * s) * dpr).floor();
    final py = ((ecke.dy + (y + 0.5) * s) * dpr).floor();
    final v = _daten.getUint32((py * img.width + px) * 4);
    return Color(((v & 0xFF) << 24) | (v >> 8));
  }

  /// Schreibt das Bild (oder [rect] in dp) nach `build/screenshots/`.
  Future<void> speichere(WidgetTester tester, String name, {Rect? rect}) async {
    await tester.runAsync(() async {
      var out = img;
      if (rect != null) {
        final r = Rect.fromLTRB(
          rect.left * dpr,
          rect.top * dpr,
          rect.right * dpr,
          rect.bottom * dpr,
        );
        final rec = ui.PictureRecorder();
        Canvas(rec).drawImageRect(
          img,
          r,
          Offset.zero & r.size,
          Paint()..filterQuality = FilterQuality.none,
        );
        out = await rec.endRecording().toImage(
          r.width.round(),
          r.height.round(),
        );
      }
      final d = await out.toByteData(format: ui.ImageByteFormat.png);
      Directory('build/screenshots').createSync(recursive: true);
      File('build/screenshots/$name.png')
          .writeAsBytesSync(d!.buffer.asUint8List());
    });
  }
}
