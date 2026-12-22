@Tags(['screenshot'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/geschafft_sterne.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Stufe 2d: Bilder der Geschafft-Karte (L2-21) und der Mut-Buch-Plättchen
/// (L2-24). Ausgabe nach `build/screenshots/s2d-*.png`.
///
/// Lokal/CI: `flutter test --tags screenshot test/labyrinth_s2d_screenshots_test.dart`

const _outDir = 'build/screenshots';
const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

Future<void> _loadFont() async {
  final bytes = File('assets/fonts/PressStart2P-Regular.ttf').readAsBytesSync();
  final loader = FontLoader('PressStart2P')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

Future<ui.Image> _bild(WidgetTester tester, GlobalKey key) async {
  late ui.Image img;
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    img = await b.toImage(pixelRatio: tester.view.devicePixelRatio);
  });
  return img;
}

/// Schneidet [rect] (Bildpunkte) aus [img] und schreibt es als PNG.
Future<void> _png(
  WidgetTester tester,
  ui.Image img,
  String name, {
  Rect? rect,
}) async {
  await tester.runAsync(() async {
    var out = img;
    if (rect != null) {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(
        img,
        rect,
        Rect.fromLTWH(0, 0, rect.width, rect.height),
        Paint()..filterQuality = FilterQuality.none,
      );
      out = await rec.endRecording().toImage(
        rect.width.round(),
        rect.height.round(),
      );
    }
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<Color> _farbe(WidgetTester tester, ui.Image img, int x, int y) async {
  late Color c;
  await tester.runAsync(() async {
    final d = (await img.toByteData())!;
    final i = (y * img.width + x) * 4;
    c = Color.fromARGB(
      d.getUint8(i + 3),
      d.getUint8(i),
      d.getUint8(i + 1),
      d.getUint8(i + 2),
    );
  });
  return c;
}

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Die Karte der Welt-Pixel-Größe [s] (dp je Pixel) und ihre linke obere Ecke.
class _Karte {
  _Karte(this.links, this.oben, this.s);
  final double links;
  final double oben;
  final double s;
}

Future<_Karte> _kartenMass(WidgetTester tester) async {
  final haupt = tester.getRect(find.byKey(const ValueKey('karte-haupt')));
  final zweit = tester.getRect(find.byKey(const ValueKey('karte-zweit')));
  final s = _spiel(tester).pixelScale.value;
  // Unterkante des Hauptknopfs: y 197 (205 − 8). Bei kleinem Maßstab werden
  // die Knöpfe höher (48 dp, 8.4), dann rückt nur ihre Oberkante nach oben.
  final oben = haupt.bottom - 197 * s;
  expect(
    zweit.bottom,
    closeTo(oben + 167 * s, 1.5),
    reason: 'Zweitknopf endet bei y 167',
  );
  return _Karte(zweit.center.dx - 70 * s, oben, s);
}

void main() {
  late SilentAudio audio;
  setUpAll(_loadFont);
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });
  tearDown(() {
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });

  Future<(DreamfallGame, GlobalKey)> karte(
    WidgetTester tester, {
    required int r,
    required int f,
    required bool hilfe,
    int breite = 180,
  }) async {
    tester.view.physicalSize = Size(breite * 6.0, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const DreamfallApp(seed: 3, startLevel: 5, setup: _kid),
      ),
    );
    await _frames(tester, 40);
    final g = _spiel(tester);
    for (final c in g.session.plan.sternchen.take(f)) {
      expect(g.session.sammleSternchen(c), isTrue);
    }
    expect(g.session.sternchenGefunden, f);
    g.mutSterneLevel = r;
    g.hilfeErstattet = hilfe;
    g.overlays.add(Overlays.won);
    await _frames(tester, 130); // 2,1 s: alle Sterne sind da
    return (g, key);
  }

  /// Rechteck des Textes in Karten-Pixeln (oben, unten).
  (double, double) zeilenRand(WidgetTester tester, _Karte k, String text) {
    final r = tester.getRect(find.text(text));
    return ((r.top - k.oben) / k.s, (r.bottom - k.oben) / k.s);
  }

  testWidgets('Geschafft-Karte r = 4, f = 2 mit „Hilfe zurück“', (
    tester,
  ) async {
    final (_, key) = await karte(tester, r: 4, f: 2, hilfe: true);
    final k = await _kartenMass(tester);
    final img = await _bild(tester, key);
    final dpr = tester.view.devicePixelRatio;

    // Karte 140 × 205.
    final zweit = tester.getRect(find.byKey(const ValueKey('karte-zweit')));
    expect(zweit.width / k.s, closeTo(112, 0.5));

    // Texte stehen auf ihren festen Plätzen, nichts überlappt.
    final summe = zeilenRand(tester, k, '+6 Mut-Sterne');
    final fund = zeilenRand(tester, k, '2 davon gefunden');
    final hilfe = zeilenRand(tester, k, '+1 Hilfe zurück!');
    expect(summe.$1, greaterThanOrEqualTo(97 - 0.5));
    expect(summe.$2, lessThanOrEqualTo(106 + 0.5));
    expect(fund.$1, greaterThanOrEqualTo(106 - 0.5));
    expect(fund.$2, lessThanOrEqualTo(115 + 0.5));
    expect(hilfe.$1, greaterThanOrEqualTo(124 - 0.5));
    expect(
      hilfe.$2,
      lessThanOrEqualTo(147 - 0.5),
      reason: 'vor dem Zweitknopf',
    );
    // Sternzeile (y 84 … 93) liegt über der Summe.
    expect(93, lessThanOrEqualTo(summe.$1 + 0.5));

    // Pixel: jeder Stern steht da; nur die gefundenen tragen das weiße
    // Funkel-Kreuz (Mitte bei +8, 0).
    Future<Color> pix(int x, int y) => _farbe(
      tester,
      img,
      ((k.links + x * k.s) * dpr + k.s * dpr / 2).round(),
      ((k.oben + y * k.s) * dpr + k.s * dpr / 2).round(),
    );
    final z = sternZeile(4, 2, 140);
    for (final p in z) {
      // Mitte des Sterns: Pixel (4, 4) des Sprites ist gelb (#ffd25e).
      expect(
        await pix(p.x + 5, p.y + 4),
        const Color(0xffffd25e),
        reason: '$p',
      );
      final kreuz = await pix(p.x + 8, p.y);
      if (p.gefunden) {
        expect(kreuz, const Color(0xffffffff), reason: 'Kreuz bei $p');
        expect(await pix(p.x + 9, p.y), const Color(0xfffff6c2));
      } else {
        expect(kreuz, isNot(const Color(0xffffffff)), reason: 'kein Kreuz $p');
      }
    }
    // In der Lücke und links/rechts der Zeile steht kein Stern.
    expect(await pix(z[3].x + 9 + 3, 88), isNot(const Color(0xffffd25e)));
    expect(await pix(z.first.x - 4, 88), isNot(const Color(0xffffd25e)));

    await _png(
      tester,
      img,
      's2d-karte-r4-f2',
      rect: Rect.fromLTWH(
        k.links * dpr,
        k.oben * dpr,
        140 * k.s * dpr,
        205 * k.s * dpr,
      ),
    );
  });

  testWidgets('Geschafft-Karte r = 2, f = 0: keine Zeile, nichts verrutscht', (
    tester,
  ) async {
    final (_, key) = await karte(tester, r: 2, f: 0, hilfe: false);
    final k = await _kartenMass(tester);
    final img = await _bild(tester, key);
    final dpr = tester.view.devicePixelRatio;

    expect(find.textContaining('davon gefunden'), findsNothing);
    final summe = zeilenRand(tester, k, '+2 Mut-Sterne');
    expect(summe.$1, greaterThanOrEqualTo(97 - 0.5));
    expect(summe.$2, lessThanOrEqualTo(106 + 0.5));
    // Knöpfe an denselben Plätzen wie bei r = 4, f = 2 (Prüfung in
    // _kartenMass: Hauptknopf y 171, Zweitknopf y 147).

    Future<Color> pix(int x, int y) => _farbe(
      tester,
      img,
      ((k.links + x * k.s) * dpr + k.s * dpr / 2).round(),
      ((k.oben + y * k.s) * dpr + k.s * dpr / 2).round(),
    );
    final z = sternZeile(2, 0, 140);
    expect(z.length, 2);
    for (final p in z) {
      expect(await pix(p.x + 5, p.y + 4), const Color(0xffffd25e));
      expect(await pix(p.x + 8, p.y), isNot(const Color(0xffffffff)));
    }
    // Rechts davon (wo bei f = 2 die gefundenen stünden): leer.
    final rechts = sternZeile(4, 2, 140).last;
    expect(
      await pix(rechts.x + 5, rechts.y + 4),
      isNot(const Color(0xffffd25e)),
    );
    // Zeilen unter der Summe: leer (Platz bleibt frei, nichts rückt nach).
    final leer = await pix(70, 110);
    expect(leer, isNot(const Color(0xff4a2f1b)));

    await _png(
      tester,
      img,
      's2d-karte-r2-f0',
      rect: Rect.fromLTWH(
        k.links * dpr,
        k.oben * dpr,
        140 * k.s * dpr,
        205 * k.s * dpr,
      ),
    );
  });

  testWidgets('Karte r = 3, f = 1 (ohne Hilfe) für den Vergleich', (
    tester,
  ) async {
    final (_, key) = await karte(tester, r: 3, f: 1, hilfe: false);
    final k = await _kartenMass(tester);
    expect(find.text('+4 Mut-Sterne'), findsOneWidget);
    expect(find.text('1 davon gefunden'), findsOneWidget);
    final img = await _bild(tester, key);
    final dpr = tester.view.devicePixelRatio;
    await _png(
      tester,
      img,
      's2d-karte-r3-f1',
      rect: Rect.fromLTWH(
        k.links * dpr,
        k.oben * dpr,
        140 * k.s * dpr,
        205 * k.s * dpr,
      ),
    );
  });

  Future<void> plaettchen(WidgetTester tester, int level, String name) async {
    tester.view.physicalSize = const Size(600, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = testProfil(naechstesLevel: 5).copyWith(
      geschafft: [for (var i = 0; i < 16; i++) i < 4],
      sterneLevel: [4, 4, 4, 3, ...List.filled(12, 0)],
      fundeLevel: [0, 2, 2, 0, ...List.filled(12, 0)],
    );
    final key = GlobalKey();
    const s = 10.0;
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          // Material als Vorfahr: ohne es zeichnet Flutter Text mit dem
          // gelben Debug-Strich (RS-10).
          home: Material(
            color: const Color(0xffcfae7a),
            child: Align(
              child: MutBuchPlaettchen(s: s, profil: p, level: level),
            ),
          ),
        ),
      ),
    );
    await _frames(tester, 3);
    final rect = tester.getRect(find.byType(MutBuchPlaettchen));
    final img = await _bild(tester, key);
    Future<Color> pix(int x, int y) => _farbe(
      tester,
      img,
      (rect.left + x * s + s / 2).round(),
      (rect.top + y * s + s / 2).round(),
    );
    const gold = Color(0xffffd25e);
    final n = level == 3 ? 6 : 3;
    // Block (19 × 9) bei (3, 8): Stern i hat sein Pixel (1, 1) bei
    // (3 + 5 · (i % 4) + 1, 8 + 5 · (i ~/ 4) + 1).
    for (var i = 0; i < 8; i++) {
      final x = 3 + 5 * (i % 4), y = 8 + 5 * (i ~/ 4);
      final da = await pix(x + 1, y + 1);
      if (i < n) {
        expect(da, gold, reason: 'Stern $i da');
        // 4 × 4: Ecke leer, Rand des Sterns gold.
        expect(await pix(x, y), isNot(gold));
        expect(await pix(x + 3, y + 1), gold);
        // 1 px Abstand zum nächsten Stern (Spalte hinter dem Stern). Nach dem
        // vierten kommt gleich der goldene Rahmen.
        if (i % 4 < 3) expect(await pix(x + 4, y + 1), isNot(gold));
      } else {
        expect(da, isNot(gold), reason: 'Stern $i leer');
      }
    }
    await _png(
      tester,
      img,
      name,
      rect: Rect.fromLTWH(
        rect.left - 20,
        rect.top - 20,
        24 * s + 40,
        20 * s + 40,
      ),
    );
  }

  testWidgets('Mut-Buch-Plättchen mit 6 Sternen (Level 3)', (tester) async {
    await plaettchen(tester, 3, 's2d-plaettchen-6');
  });

  testWidgets('Mut-Buch-Plättchen mit 3 Sternen (Level 4)', (tester) async {
    await plaettchen(tester, 4, 's2d-plaettchen-3');
  });
}
