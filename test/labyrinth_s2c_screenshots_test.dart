@Tags(['screenshot'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/wegweiser.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stufe 2c: Bilder für den Wegweiser. Ausgabe nach `build/screenshots/s2c-*.png`.
///
/// Lokal/CI: `flutter test --tags screenshot test/labyrinth_s2c_screenshots_test.dart`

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

/// Farbe eines Pixels im Bild (Bildpunkte).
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

/// Startet Level 5, Seed 3 (Maze 3 × 16) mit Bildbreite [breite] Welt-Pixel.
Future<(DreamfallGame, GlobalKey)> _starte(
  WidgetTester tester, {
  int breite = 180,
}) async {
  tester.view.physicalSize = Size(breite * 6.0, 2400);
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
  return (_spiel(tester), key);
}

/// Sammelbild: ein Wegweiser je Richtung, Kristall oben, Tür unten.
class _Blatt extends StatelessWidget {
  const _Blatt();

  @override
  Widget build(BuildContext context) {
    const s = 6.0;
    Widget zelle(Himmelsrichtung r, WegweiserArt art) => Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          Text(
            '${r.name} ${art == WegweiserArt.kristall ? "K" : "T"}',
            style: const TextStyle(
              fontFamily: 'PressStart2P',
              fontSize: 8,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          CustomPaint(
            size: const Size(30 * s, 30 * s),
            painter: _WegweiserMaler(r, art, s),
          ),
        ],
      ),
    );
    return Container(
      color: const Color(0xff6aa977),
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final art in [WegweiserArt.kristall, WegweiserArt.tuer])
            for (final reihe in [0, 4])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final r in Himmelsrichtung.values.skip(reihe).take(4))
                    zelle(r, art),
                ],
              ),
        ],
      ),
    );
  }
}

class _WegweiserMaler extends CustomPainter {
  _WegweiserMaler(this.r, this.art, this.s);
  final Himmelsrichtung r;
  final WegweiserArt art;
  final double s;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(s, s);
    final g = Px(canvas);
    final p = wegweiserPixel(
      art: art,
      richtung: r,
      kreuzPaar: 0,
      pfeilVersatz: 0,
    );
    // Schild bei (8, 8): Platz für Pfeile in allen Richtungen.
    p.forEach((k, c) => g.px(k.$1 + 8, k.$2 + 8, c));
    g.flush();
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

void main() {
  setUpAll(_loadFont);
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('Sammelbild: alle 8 Richtungen, Kristall und Tür', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Color(0xff6aa977),
            body: Align(alignment: Alignment.topLeft, child: _Blatt()),
          ),
        ),
      ),
    );
    await _frames(tester, 3);
    await _png(tester, key, 's2c-richtungen');
  });

  testWidgets('Bild: Wegweiser mit Symbol Kristall', (tester) async {
    final (game, key) = await _starte(tester);
    game.session.started = true;
    await _frames(tester, 110);
    expect(game.wegweiser.stufe, 2);
    expect(game.wegweiser.ziel!.art, WegweiserArt.kristall);
    // Gerade Phase, damit das Bild nicht vom Zufall der Taktung abhängt.
    await _png(tester, key, 's2c-wegweiser-kristall');
  });

  testWidgets('Bild: Wegweiser mit Symbol Tür', (tester) async {
    final (game, key) = await _starte(tester);
    final plan = game.session.plan;
    game.session.solved.addAll(plan.crystals);
    game.session.started = true;
    await _frames(tester, 110);
    expect(game.wegweiser.stufe, 2);
    expect(game.wegweiser.ziel!.art, WegweiserArt.tuer);
    await _png(tester, key, 's2c-wegweiser-tuer');
  });

  testWidgets('Bild: Bildbreite 168, Wegweiser nahe am oberen HUD (L2-29)', (
    tester,
  ) async {
    final (game, key) = await _starte(tester, breite: 168);
    game.session.started = true;
    await _frames(tester, 110);
    final w = game.wegweiser;
    expect(w.stufe, 2);
    expect(game.freierBereich.width, 168);
    final frei = game.freierBereich;
    // Abstand der sichtbaren Pixel zum freien Bereich (HUD und Bildrand).
    final px = w.pixel()!.keys;
    final minY = px.map((k) => k.$2).reduce((a, b) => a < b ? a : b);
    final minX = px.map((k) => k.$1).reduce((a, b) => a < b ? a : b);
    final maxX = px.map((k) => k.$1).reduce((a, b) => a > b ? a : b);
    expect(minY - frei.top, greaterThanOrEqualTo(4));
    expect(minX - frei.left, greaterThanOrEqualTo(4));
    expect(frei.right - (maxX + 1), greaterThanOrEqualTo(4));
    await _png(tester, key, 's2c-wegweiser-breite168');
  });

  testWidgets('Bild: über dem Nebel, unten am Rand, Ziel liegt unten', (
    tester,
  ) async {
    final (game, key) = await _starte(tester);
    final s = game.session;
    // Figur oben im Labyrinth, Nebel steigt bis Zeile 9: das Ziel (Kristall 1,
    // Zeile 7) liegt unter dem Nebel. Der Wegweiser sitzt unten im Nebel.
    s.mover.cell = const Cell(1, 14);
    s.fog.elapsed = (9 + 1) * s.fog.timeLimit / s.plan.maze.height;
    s.started = true;
    // Kamera zur Figur
    await _frames(tester, 110);
    expect(s.status.name, 'playing');
    final w = game.wegweiser;
    expect(w.stufe, 2);
    expect(w.richtung, Himmelsrichtung.sued);
    final img = await _bild(tester, key);
    // Pergament-Pixel im Schild (Zeile 2, Spalte 2 des Schilds); 1 Welt-Pixel
    // = 6 Bildpunkte (Zoom 2 · Pixelverhältnis 3).
    final x = ((w.ort.dx + 2) * 6 + 3).round();
    final y = ((w.ort.dy + 2) * 6 + 3).round();
    final c = await _farbe(tester, img, x, y);
    expect(c, const Color(0xfff7e9c6), reason: 'Schild nicht vom Nebel verdeckt');
    await _png(tester, key, 's2c-wegweiser-ueber-nebel');
  });

  testWidgets('Bild: Randfall, Figur rechts unten, Ziel weit oben links', (
    tester,
  ) async {
    // Nachgestellt mit dem Zustand allein (im Spiel sind die Labyrinthe zu
    // schmal): freier Bereich 168 breit, die vier Ecken, die Ränder gestrichelt.
    tester.view.physicalSize = const Size(168 * 4, 330 * 4);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const frei = Rect.fromLTRB(0, 30, 168, 290);
    final key = GlobalKey();
    final fall = [
      (const Offset(160, 280), const Offset(-300, -300)), // NW
      (const Offset(8, 280), const Offset(500, -300)), // NO
      (const Offset(160, 40), const Offset(500, 700)), // SO
      (const Offset(8, 40), const Offset(-400, 500)), // SW
    ];
    final bilder = <Map<(int, int), Color>>[];
    for (final (fig, ziel) in fall) {
      final a = WegweiserAnsicht();
      for (var i = 0; i < 12; i++) {
        a.update(
          100,
          aktiv: true,
          ruhig: true,
          ziel: const WegweiserZiel.tuer(Cell(0, 0)),
          zielKachel: Rect.fromCenter(center: ziel, width: 16, height: 16),
          frei: frei,
          figur: fig,
          zielMitte: ziel,
        );
      }
      bilder.add(a.pixel()!);
    }
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CustomPaint(
          size: const Size(168 * 4, 330 * 4),
          painter: _RandfallMaler(frei, bilder),
        ),
      ),
    );
    await _png(tester, key, 's2c-wegweiser-randfall');
  });
}

class _RandfallMaler extends CustomPainter {
  _RandfallMaler(this.frei, this.bilder);
  final Rect frei;
  final List<Map<(int, int), Color>> bilder;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(4, 4);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, 168, 330),
      Paint()..color = const Color(0xff6aa977),
    );
    // HUD oben (bis y = 30) und unten (ab 290).
    final holz = Paint()..color = const Color(0xff8a5a32);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 168, 30), holz);
    canvas.drawRect(const Rect.fromLTWH(0, 290, 168, 40), holz);
    // Erlaubte Zone: 4 px Abstand.
    canvas.drawRect(
      frei.deflate(4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = const Color(0x88ffffff),
    );
    final g = Px(canvas);
    for (final b in bilder) {
      b.forEach((k, c) => g.px(k.$1, k.$2, c));
    }
    g.flush();
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
