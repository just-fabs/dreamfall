@Tags(['screenshot'])
library;

// Stufe 3c: Bilder vom Tor (UX-Spec 9.5). Ausgabe nach
// `build/screenshots/s3c-*.png` und (Fix-Runde) `s3f-*.png`.
//
// Lokal/CI: `flutter test --tags screenshot test/labyrinth_s3c_screenshots_test.dart`

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/tor_ansicht.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _outDir = 'build/screenshots';
const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Bild des Spiels in Gerätepixeln.
Future<ui.Image> _bild(WidgetTester tester, GlobalKey key) async {
  late ui.Image img;
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    img = await b.toImage(pixelRatio: tester.view.devicePixelRatio);
  });
  return img;
}

/// Gerätepixel je Welt-Pixel.
double _px(DreamfallGame g, WidgetTester tester) =>
    g.camera.viewfinder.zoom * tester.view.devicePixelRatio;

/// Weltpunkt → Gerätepixel im Bild.
Offset _bildPunkt(DreamfallGame g, WidgetTester tester, double wx, double wy) {
  final z = g.camera.viewfinder.zoom;
  final p = g.camera.viewfinder.position;
  final d = tester.view.devicePixelRatio;
  return Offset(
    ((wx - p.x) * z + g.size.x / 2) * d,
    ((wy - p.y) * z + g.size.y / 2) * d,
  );
}

/// Ausschnitt um die Tor-Kachel (5 × 4 Kacheln), als PNG.
Future<ui.Image> _ausschnitt(
  WidgetTester tester,
  DreamfallGame g,
  ui.Image img, {
  int links = 2,
  int oben = 2,
  int breite = 5,
  int hoehe = 4,
}) async {
  final k = g.layout.torKachel!;
  final a = _bildPunkt(
    g,
    tester,
    g.layout.tileX(k.$2 - links),
    g.layout.tileY(k.$1 - oben),
  );
  final n = _px(g, tester);
  final w = breite * 16 * n, h = hoehe * 16 * n;
  late ui.Image out;
  await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawImageRect(
      img,
      Rect.fromLTWH(a.dx, a.dy, w, h),
      Rect.fromLTWH(0, 0, w, h),
      Paint()..filterQuality = FilterQuality.none,
    );
    out = await rec.endRecording().toImage(w.round(), h.round());
  });
  return out;
}

Future<void> _speichere(WidgetTester tester, ui.Image img, String name) async {
  await tester.runAsync(() async {
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// Startet [level] mit der Figur eine Zelle unter dem Tor; die Kamera ist
/// eingeschwungen, das Tor ist im Bild.
Future<(DreamfallGame, GlobalKey)> _starte(
  WidgetTester tester,
  int level,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: DreamfallApp(seed: 3, startLevel: level, setup: _kid),
    ),
  );
  await _frames(tester, 30);
  final g = _spiel(tester);
  final plan = g.session.plan;
  g.session.mover
    ..cell = Cell(plan.torUnten.x, plan.torUnten.y - 1)
    ..moving = null;
  await _frames(tester, 80);
  return (g, key);
}

/// Löst Rätsel 1 und spielt [ms] (in 16-ms-Bildern) ab.
Future<void> _loese(WidgetTester tester, DreamfallGame g, int ms) async {
  g.session.activePuzzle = g.session.plan.crystals.first;
  g.session.solvePuzzle();
  await _frames(tester, (ms / 16).round());
}

const _welten = [
  (1, 'wiese'),
  (5, 'spielzimmer'),
  (9, 'unterwasser'),
  (13, 'suesswald'),
];

void main() {
  late SilentAudio audio;
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    animationenAusOverride = null;
  });
  tearDown(() => animationenAusOverride = null);

  for (final (level, tag) in _welten) {
    for (final offen in [false, true]) {
      testWidgets(
        'L3-03: Tor ${offen ? "offen" : "zu"} – $tag (Level $level)',
        (tester) async {
          final (g, key) = await _starte(tester, level);
          if (offen) await _loese(tester, g, 1600);
          expect(g.session.torOffen, offen);
          final img = await _bild(tester, key);
          await _speichere(
            tester,
            await _ausschnitt(tester, g, img),
            's3c-tor-$tag-${offen ? "offen" : "zu"}',
          );
        },
      );
    }
  }

  for (final ms in [400, 800, 1100, 1300, 1500]) {
    testWidgets('L3-06: Öffnen bei $ms ms (Wolkenwiese)', (tester) async {
      final (g, key) = await _starte(tester, 1);
      await _loese(tester, g, ms);
      final img = await _bild(tester, key);
      await _speichere(
        tester,
        await _ausschnitt(
          tester,
          g,
          img,
          oben: 3,
          hoehe: ms == 400 ? 11 : 5,
          breite: ms == 400 ? 6 : 5,
        ),
        's3c-oeffnen-$ms',
      );
    });
  }

  testWidgets('L3-10: Stupser (Wolkenwiese): Wackeln und Schloss gold', (
    tester,
  ) async {
    final (g, key) = await _starte(tester, 1);
    g.session.mover
      ..cell = g.session.plan.torUnten
      ..moving = null;
    await _frames(tester, 40);
    g.steer(Direction.up);
    await _frames(tester, 2); // 32 ms: erstes Wackelbild, Umriss gold
    expect(g.session.stupserAnzahl, 1);
    final img = await _bild(tester, key);
    await _speichere(
      tester,
      await _ausschnitt(tester, g, img, oben: 3, hoehe: 5),
      's3c-stupser',
    );
  });

  // ------------------------------------------------ Fix-Runde (s3f-*)

  // Bild 1 (1100 ms) und Bild 2 (1300 ms) des Öffnens in den drei Welten, in
  // denen sie bisher fehlten.
  for (final (level, tag) in _welten.skip(1)) {
    for (final (ms, bild) in [(1100, 1), (1300, 2)]) {
      testWidgets('Fix: Öffnen Bild $bild ($ms ms) – $tag', (tester) async {
        final (g, key) = await _starte(tester, level);
        await _loese(tester, g, ms);
        expect(g.session.torOffen, isFalse);
        expect(g.session.torOeffnenMs, inInclusiveRange(ms - 8, ms + 32));
        final img = await _bild(tester, key);
        await _speichere(
          tester,
          await _ausschnitt(tester, g, img, oben: 3, hoehe: 5),
          's3f-oeffnen-bild$bild-$tag',
        );
      });
    }
  }

  // Tor und Ausgangstür in einem Bild (ganzer Spielbereich, Figur vor dem
  // Tor): Beide müssen im Bild liegen.
  for (final (level, tag) in [_welten[0]]) {
    testWidgets('Fix: Tor und Ausgangstür zugleich – $tag', (tester) async {
      final (g, key) = await _starte(tester, level);
      g.session.mover
        ..cell = g.session.plan.torUnten
        ..moving = null;
      await _frames(tester, 80);
      final img = await _bild(tester, key);
      final k = g.layout.torKachel!;
      final tor = _bildPunkt(
        g,
        tester,
        g.layout.tileX(k.$2),
        g.layout.tileY(k.$1),
      );
      final tuer = _bildPunkt(
        g,
        tester,
        g.layout.tileX(g.layout.doorCol),
        g.layout.tileY(0),
      );
      for (final (name, o) in [('Tor', tor), ('Tür', tuer)]) {
        expect(o.dx, inInclusiveRange(0, img.width - 16), reason: name);
        expect(o.dy, inInclusiveRange(0, img.height - 16), reason: name);
      }
      final n = _px(g, tester);
      // Von der Tür bis unter das Tor, über die ganze Breite des Labyrinths.
      final oben = tuer.dy - 2 * 16 * n;
      final unten = tor.dy + 5 * 16 * n;
      final links = _bildPunkt(g, tester, g.layout.mazeLeft, 0).dx;
      final rechts = _bildPunkt(g, tester, g.layout.mazeRight, 0).dx;
      late ui.Image out;
      await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        final r = Rect.fromLTRB(links, max(0, oben), rechts, unten);
        Canvas(rec).drawImageRect(
          img,
          r,
          Rect.fromLTWH(0, 0, r.width, r.height),
          Paint()..filterQuality = FilterQuality.none,
        );
        out = await rec.endRecording().toImage(
          r.width.round(),
          r.height.round(),
        );
      });
      await _speichere(tester, out, 's3f-tor-und-tuer-$tag');
    });
  }

  // „Animationen entfernen“: Endzustand bei 1100 ms (offen seit 1000).
  testWidgets('Fix: Animationen entfernen – offen bei 1100 ms', (tester) async {
    animationenAusOverride = true;
    final (g, key) = await _starte(tester, 1);
    await _loese(tester, g, 1100);
    expect(g.session.animationenAus, isTrue);
    expect(g.session.torOffen, isTrue);
    final img = await _bild(tester, key);
    await _speichere(
      tester,
      await _ausschnitt(tester, g, img, oben: 3, hoehe: 5),
      's3f-ruhig-1100',
    );
  });

  // Lichtfaden bei 500 ms: fünf Kreuze unterwegs (p = 0,80 … 0,40). Das
  // zweite Bild zeigt dieselbe Stelle mit Ringen um die Kreuze.
  testWidgets('Fix: Lichtfaden bei 500 ms', (tester) async {
    final (g, key) = await _starte(tester, 1);
    await _loese(tester, g, 500);
    final ms = g.session.torOeffnenMs!;
    final ans = TorAnsicht.von(ms: ms, ruhig: false);
    expect(ans.faden, hasLength(5));
    final faden = g.world.children.whereType<TorFadenComponent>().single;
    final (von, nach) = faden.linie()!;
    final img = await _bild(tester, key);
    final a = _bildPunkt(g, tester, von.dx, von.dy);
    final b = _bildPunkt(g, tester, nach.dx, nach.dy);
    final n = _px(g, tester);
    final rand = 3 * 16 * n;
    final r = Rect.fromPoints(a, b).inflate(rand);
    for (final markiert in [false, true]) {
      late ui.Image out;
      await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        c.drawImageRect(
          img,
          r,
          Rect.fromLTWH(0, 0, r.width, r.height),
          Paint()..filterQuality = FilterQuality.none,
        );
        if (markiert) {
          for (final p in ans.faden) {
            final o = Offset.lerp(a, b, p)! - r.topLeft;
            c.drawCircle(
              o,
              5 * n,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = n
                ..color = const Color(0xFFFF2D6F),
            );
          }
        }
        out = await rec.endRecording().toImage(
          r.width.round(),
          r.height.round(),
        );
      });
      await _speichere(
        tester,
        out,
        's3f-lichtfaden-500${markiert ? "-markiert" : ""}',
      );
    }
  });
}
