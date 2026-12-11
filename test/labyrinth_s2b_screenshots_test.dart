@Tags(['screenshot'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/sternchen.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stufe 2b: Bilder für Glitzerspur, Sternchen und HUD-Zähler.
/// Ausgabe nach `build/screenshots/s2b-*.png`.
///
/// Lokal/CI: `flutter test --tags screenshot test/labyrinth_s2b_screenshots_test.dart`

const _outDir = 'build/screenshots';
const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

Future<void> _loadFont() async {
  final bytes = File('assets/fonts/PressStart2P-Regular.ttf').readAsBytesSync();
  final loader = FontLoader('PressStart2P')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

Future<void> _png(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: tester.view.devicePixelRatio);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_outDir).createSync(recursive: true);
    File('$_outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Ort der noch liegenden Sternchen auf dem Bildschirm, in Spiel-Pixeln der
/// Bildschirmfläche (gleiche Rechnung wie `DreamfallGame._bildschirmOrt`).
List<Offset> _liegendeOrte(DreamfallGame game) {
  final zoom = game.camera.viewfinder.zoom;
  final pos = game.camera.viewfinder.position;
  return [
    for (final c in game.session.sichtbareSternchen)
      Offset(
        game.layout.cellCenter(c.x.toDouble(), c.y.toDouble()).dx -
            pos.x +
            game.size.x / (2 * zoom),
        game.layout.cellCenter(c.x.toDouble(), c.y.toDouble()).dy -
            pos.y +
            game.size.y / (2 * zoom),
      ),
  ];
}

/// Sucht das Stern-Bild (9 × 9, alle Pixel) im Bildschirmbild und prüft, dass
/// ein Stern zwischen Fundort und Zähler liegt. Der Zähler zeigt noch keinen
/// Stern (`sterne` = 0 bis zur Ankunft). Ein zweites, noch liegendes
/// Sternchen im Bild ist kein Flug (RT-02): Treffer in der Nähe eines
/// liegenden Sternchens ([liegend]) zählen nicht. Zeichnet `hud.dart` keinen
/// Flug, bleibt kein Treffer übrig und der Test wird rot.
Future<void> _sternZwischenFundUndZaehler(
  WidgetTester tester,
  GlobalKey key,
  DreamfallGame game,
  SternFlug flug,
  List<Offset> liegend,
) async {
  final dpr = tester.view.devicePixelRatio;
  final s = game.pixelScale.value;
  final k = s * dpr; // Bildpunkte je Spiel-Pixel
  late ui.Image img;
  late ByteData d;
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    img = await b.toImage(pixelRatio: dpr);
    d = (await img.toByteData())!;
  });
  final px = <(int, int, int)>[];
  for (var y = 0; y < sternchenRaster.length; y++) {
    for (var x = 0; x < sternchenRaster[y].length; x++) {
      final z = sternchenRaster[y][x];
      if (z == '.') continue;
      final c = int.parse(sternchenFarben[z]!.substring(1), radix: 16);
      px.add((x, y, c));
    }
  }
  bool passt(int ox, int oy) {
    for (final (x, y, c) in px) {
      final bx = (ox + (x + 0.5) * k).round();
      final by = (oy + (y + 0.5) * k).round();
      if (bx >= img.width || by >= img.height) return false;
      final i = (by * img.width + bx) * 4;
      final v =
          (d.getUint8(i) << 16) | (d.getUint8(i + 1) << 8) | d.getUint8(i + 2);
      if (v != c) return false;
    }
    return true;
  }

  // Alle Treffer sammeln, die liegenden Sternchen (±14 Spiel-Pixel, sie
  // schweben und wippen) aussortieren.
  // Ein Stern passt auch an den Nachbar-Bildpunkten (die Probe sitzt mitten
  // im Spiel-Pixel): Treffer näher als ein Spiel-Pixel gehören zusammen.
  final alle = <(int, int)>[];
  for (var oy = 0; oy < img.height - 9 * k; oy++) {
    for (var ox = 0; ox < img.width - 9 * k; ox++) {
      if (!passt(ox, oy)) continue;
      final dazu = alle.any(
        (t) => (t.$1 - ox).abs() < k && (t.$2 - oy).abs() < k,
      );
      if (!dazu) alle.add((ox, oy));
    }
  }
  bool liegt((int, int) t) {
    final m = Offset((t.$1 + 4.5 * k) / k, (t.$2 + 4.5 * k) / k);
    return liegend.any((o) => (o - m).distance < 14);
  }

  final fluege = [
    for (final t in alle)
      if (!liegt(t)) t,
  ];
  expect(
    alle.length - fluege.length,
    liegend.length,
    reason: 'jedes liegende Sternchen im Bild wird gefunden und aussortiert',
  );
  final treffer = fluege.isEmpty ? null : fluege.first;
  expect(treffer, isNotNull, reason: 'Stern im Flug im Bild gefunden');
  // Mitte des Sterns in Spiel-Pixeln der Bildschirmfläche.
  final mx = (treffer!.$1 + 4.5 * k) / k;
  final my = (treffer.$2 + 4.5 * k) / k;
  final breite = img.width / k;
  final zx = (breite * 0.52).floorToDouble() - 24 + 4.5; // Zähler-Stern
  const zy = 8 + 4.5;
  final fx = flug.startX + 4.5, fy = flug.startY + 4.5;
  expect(mx, inInclusiveRange(min(zx, fx) - 1, max(zx, fx) + 1));
  expect(my, inInclusiveRange(min(zy, fy) - 1, max(zy, fy) + 1));
  expect((Offset(mx, my) - Offset(zx, zy)).distance, greaterThan(6));
  expect((Offset(mx, my) - Offset(fx, fy)).distance, greaterThan(6));
}

void main() {
  setUpAll(_loadFont);
  setUp(() => Sfx.out = SilentAudio());

  // L2-17: Zähler und „Level 16“ überlappen bei 168 und 192 nicht.
  for (final breite in [168, 192]) {
    testWidgets('L2-17: Zähler „2“ neben „Level 16“ bei Bildbreite $breite', (
      tester,
    ) async {
      const s = 3.0;
      tester.view.physicalSize = Size(breite * s * 3, 330 * s * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final game = DreamfallGame(startLevel: 16, seed: 3);
      game.pixelScale.value = s;
      game.hud.value = const HudData(
        level: 16,
        seconds: 150,
        solved: 1,
        total: 2,
        started: true,
        sterne: 2,
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: const Color(0xff6aa977),
              body: Hud(game: game),
            ),
          ),
        ),
      );
      await _frames(tester, 5);

      final leftW = (breite * 0.52).floorToDouble();
      final text = tester.getRect(find.text('Level 16'));
      final zahl = tester.getRect(find.text('2'));
      final sternLinks = (leftW - 24) * s;
      // Ungeschrumpft: 8 Zeichen zu 6 px.
      expect(text.width, closeTo(48 * s, 1), reason: 'Text nicht geschrumpft');
      expect(
        text.right,
        lessThanOrEqualTo(sternLinks),
        reason:
            '„Level 16“ endet bei ${text.right / s}, Stern beginnt bei '
            '${sternLinks / s}',
      );
      if (breite == 168) {
        expect(
          text.right / s,
          closeTo(55, 1),
          reason: 'Spec: endet bei x = 55',
        );
        expect(sternLinks / s, 63, reason: 'Spec: Stern beginnt bei x = 63');
      }
      // Die Zahl sitzt rechts vom Stern, im Schild.
      expect(zahl.left, greaterThanOrEqualTo((leftW - 24 + 9) * s));
      expect(zahl.right, lessThanOrEqualTo(leftW * s));
      expect(find.text('von'), findsNothing);
      await _png(tester, key, 's2b-hud-zaehler-2-breite$breite');
    });
  }

  // Je Welt ein Bild mit Spur und einem Sternchen.
  for (final (level, tag) in [
    (1, 'wiese'),
    (5, 'spielzimmer'),
    (9, 'unterwasser'),
    (13, 'suesswald'),
  ]) {
    testWidgets('Level $level ($tag): Spur und ein Sternchen im Bild', (
      tester,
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
      final game = _spiel(tester);
      final sess = game.session;
      // Zwei Zellen vor ein Sternchen laufen: Spur hinter der Figur,
      // das Sternchen liegt voraus im Bild.
      final wege = {
        for (final c in sess.plan.sternchen)
          c: sess.plan.maze.shortestPath(sess.plan.maze.start, c),
      };
      // Das höchste Sternchen: Der Nebel steigt von unten, dort bleibt es sichtbar.
      final stern = wege.keys.reduce((a, b) => a.y >= b.y ? a : b);
      final weg = wege[stern]!;
      // Die Figur läuft Gänge von selbst bis zur nächsten Kreuzung: dort
      // anhalten, das Sternchen liegt dann in der Sackgasse voraus.
      final ziel = weg.reversed
          .skip(1)
          .firstWhere(
            (c) =>
                Direction.values
                    .where((d) => sess.plan.maze.isOpen(c, d))
                    .length >=
                3,
            orElse: () => weg.first,
          );
      for (var i = 0; i < 4000 && sess.mover.cell != ziel; i++) {
        if (game.currentPuzzle != null) game.puzzleSolved();
        // Stufe 3: Vor dem geschlossenen Tor wird Rätsel 1 abgekürzt gelöst.
        if (sess.mover.cell == sess.plan.torUnten &&
            !sess.torOffen &&
            sess.solved.isEmpty) {
          sess.activePuzzle = sess.plan.crystals.first;
          sess.solvePuzzle();
        }
        if (!sess.mover.isMoving && sess.activePuzzle == null) {
          final p = sess.plan.maze.shortestPath(sess.mover.cell, ziel);
          if (p.length > 1) game.steer(Maze.directionTo(p[0], p[1]));
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(sess.mover.cell, ziel);
      await _frames(tester, 40);
      expect(sess.spur, isNotEmpty);
      expect(sess.sichtbareSternchen, contains(stern));
      await _png(tester, key, 's2b-$tag-spur-sternchen');
    });
  }

  testWidgets('HUD-Zähler „2“ im Spiel nach zwei Funden', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: DreamfallApp(seed: 13, startLevel: 5, setup: _kid),
      ),
    );
    await _frames(tester, 30);
    final game = _spiel(tester);
    final stern = game.session.plan.sternchen;
    expect(stern.length, 2, reason: 'Testlevel mit zwei Sternchen');
    // Das Kind läuft selbst zum nächsten Sternchen, so wie im Spiel: Der Flug
    // beginnt dann im Bild (bei einem Fund aus der Ferne läge der Start
    // außerhalb des Bildes).
    final sess = game.session;
    final erstes = stern.reduce(
      (a, b) =>
          sess.plan.maze.shortestPath(sess.mover.cell, a).length <=
              sess.plan.maze.shortestPath(sess.mover.cell, b).length
          ? a
          : b,
    );
    for (var i = 0; i < 4000 && sess.sternchenGefunden == 0; i++) {
      if (game.currentPuzzle != null) game.puzzleSolved();
      if (!sess.mover.isMoving && sess.activePuzzle == null) {
        final p = sess.plan.maze.shortestPath(sess.mover.cell, erstes);
        if (p.length > 1) game.steer(Maze.directionTo(p[0], p[1]));
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(sess.sternchenGefunden, 1);
    // Phase 2 läuft von 200 bis 700 ms: bei etwa 450 ms ist der Stern
    // mitten auf dem Bogen.
    while (game.sternEffekte.aktiv.first.ms < 450) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final flug = game.hud.value.fluege;
    expect(flug, hasLength(1), reason: 'Phase 2: der Stern wird gezeichnet');
    await _png(tester, key, 's2b-zaehler-flug');
    final liegend = _liegendeOrte(game);
    expect(liegend, hasLength(1), reason: 'das zweite Sternchen liegt noch');
    await _sternZwischenFundUndZaehler(tester, key, game, flug.single, liegend);
    game.session.sammleSternchen(stern[1]);
    await _frames(tester, 70);
    expect(game.hud.value.sterne, 2);
    expect(find.text('2'), findsWidgets);
    await _png(tester, key, 's2b-zaehler-2');
  });
}
