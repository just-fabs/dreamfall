@Tags(['screenshot'])
library;

// Stufe 3d: Bilder vom Wegweiser mit Tor-Symbol (UX-Spec 9.4, 9.5). Ausgabe
// nach `build/screenshots/s3d-*.png`.
//
// Lokal/CI: `flutter test --tags screenshot test/labyrinth_s3d_screenshots_test.dart`

import 'dart:io';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/wegweiser.dart';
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

Future<ui.Image> _bild(WidgetTester tester, GlobalKey key) async {
  late ui.Image img;
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    img = await b.toImage(pixelRatio: tester.view.devicePixelRatio);
  });
  return img;
}

Future<void> _speichere(WidgetTester tester, ui.Image img, String name) async {
  await tester.runAsync(() async {
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// Ausschnitt um den Wegweiser (Schild, Pfeil, Funkeln), 8-fach vergrößert.
Future<ui.Image> _wegweiserNah(
  WidgetTester tester,
  DreamfallGame g,
  ui.Image img,
) async {
  final px = g.camera.viewfinder.zoom * tester.view.devicePixelRatio;
  final o = g.wegweiser.ort;
  const rand = 12.0;
  final a = Offset((o.dx - rand) * px, (o.dy - rand) * px);
  final b = 15 + 2 * rand;
  final w = b * px;
  const maszstab = 8.0;
  late ui.Image out;
  await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawImageRect(
      img,
      Rect.fromLTWH(a.dx, a.dy, w, w),
      Rect.fromLTWH(0, 0, b * maszstab, b * maszstab),
      Paint()..filterQuality = FilterQuality.none,
    );
    out = await rec.endRecording().toImage(
      (b * maszstab).round(),
      (b * maszstab).round(),
    );
  });
  return out;
}

/// Level 14 (Seed 3) auf 720 × 1280: Steht die Figur am Kristall 1, liegt die
/// Tor-Kachel oberhalb des freien Bereichs. Rätsel 1 ist gelöst, [ms] ms später
/// wird fotografiert.
Future<(DreamfallGame, GlobalKey)> _tor(WidgetTester tester, int ms) async {
  tester.view.physicalSize = const Size(720, 1280);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: DreamfallApp(seed: 3, startLevel: 14, setup: _kid),
    ),
  );
  await _frames(tester, 30);
  final g = _spiel(tester);
  g.session.mover
    ..cell = g.session.plan.crystals.first
    ..moving = null;
  g.session.started = true;
  await _frames(tester, 80);
  g.session.activePuzzle = g.session.plan.crystals.first;
  g.session.solvePuzzle();
  await _frames(tester, (ms / 16).round());
  return (g, key);
}

void main() {
  setUp(() {
    Sfx.out = SilentAudio();
    animationenAusOverride = null;
  });
  tearDown(() => animationenAusOverride = null);

  for (final (ms, name, offen) in [(640, 'zu', false), (1500, 'offen', true)]) {
    testWidgets('L3-15: Wegweiser mit Tor-Symbol ${offen ? "offen" : "zu"}', (
      tester,
    ) async {
      final (g, key) = await _tor(tester, ms);
      expect(g.wegweiser.ziel!.art, WegweiserArt.tor);
      expect(g.wegweiser.ziel!.torOffen, offen);
      expect(g.wegweiser.stufe, 2);
      final img = await _bild(tester, key);
      await _speichere(
        tester,
        await _wegweiserNah(tester, g, img),
        's3d-wegweiser-tor-$name',
      );
      await _speichere(tester, img, 's3d-wegweiser-tor-$name-ganz');
    });
  }

  testWidgets('L3-08: Blitz bei 750 ms (Schild weiß)', (tester) async {
    final (g, key) = await _tor(tester, 752);
    // Das Bild mit Blitz ist genau eines: so lange vor 770 ms nachsehen.
    expect(g.session.torOeffnenMs, inInclusiveRange(750, 770));
    expect(g.wegweiser.blitz, isTrue);
    final img = await _bild(tester, key);
    await _speichere(
      tester,
      await _wegweiserNah(tester, g, img),
      's3d-wegweiser-tor-blitz',
    );
  });

  testWidgets('L3-10: Stupser, Wegweiser sofort auf Kristall 1', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: DreamfallApp(seed: 3, startLevel: 5, setup: _kid),
      ),
    );
    await _frames(tester, 30);
    final g = _spiel(tester);
    g.session.mover
      ..cell = g.session.plan.torUnten
      ..moving = null;
    g.session.started = true;
    for (var i = 0; i < 40; i++) {
      g.sicherheitsRand = const EdgeInsets.only(bottom: 220);
      await tester.pump(const Duration(milliseconds: 16));
    }
    g.steer(Direction.up);
    for (var i = 0; i < 9; i++) {
      g.sicherheitsRand = const EdgeInsets.only(bottom: 220);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(g.wegweiser.ziel!.kristallNr, 1);
    expect(g.wegweiser.stufe, 2);
    final img = await _bild(tester, key);
    await _speichere(
      tester,
      await _wegweiserNah(tester, g, img),
      's3d-wegweiser-stupser',
    );
  });
}
