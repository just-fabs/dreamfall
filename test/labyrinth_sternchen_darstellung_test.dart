import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/sternchen.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stufe 2b, Sternchen (UX-Spec 9.3): Sprite, Schweben, Wippen, Phasen,
/// Zähler im HUD.

const _spec = [
  '....o....',
  '...oho...',
  'ooohhyooo',
  'ohhhhyyyo',
  '.ohhyyyo.',
  '..oyyyo..',
  '.oyyyddo.',
  '.oyo.odo.',
  '.oo...oo.',
];

Future<List<int>> _pixel(void Function(ui.Canvas) zeichne, int w, int h) async {
  final rec = ui.PictureRecorder();
  zeichne(ui.Canvas(rec));
  final img = await rec.endRecording().toImage(w, h);
  return (await img.toByteData())!.buffer.asUint8List().toList();
}

int _at(List<int> b, int w, int x, int y) {
  final i = (y * w + x) * 4;
  return (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
}

int _rgba(String h) {
  final c = hex(h);
  return (c.r * 255).round() << 24 |
      (c.g * 255).round() << 16 |
      (c.b * 255).round() << 8 |
      255;
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<DreamfallGame> _starte(WidgetTester tester, {int level = 5}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DreamfallApp(
      seed: 13,
      startLevel: level,
      setup: const PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  return _spiel(tester);
}

/// Stellt die Figur neben das erste Sternchen und schickt sie hinein.
void _laufeInsSternchen(DreamfallGame game) {
  final s = game.session;
  final stern = s.plan.sternchen.first;
  final nachbar = Direction.values
      .where((d) => s.plan.maze.isOpen(stern, d))
      .map((d) => (d, s.plan.maze.neighbor(stern, d)))
      .first;
  s.mover
    ..cell = nachbar.$2
    ..moving = null;
  game.steer(nachbar.$1.opposite);
}

void main() {
  late SilentAudio audio;
  setUp(() => Sfx.out = audio = SilentAudio());
  tearDown(() => animationenAusOverride = null);

  group('L2-12: Sprite und Schweben', () {
    test('Raster und Farben wie in der Spec', () {
      expect(sternchenRaster, _spec);
      expect(sternchenRaster.every((z) => z.length == 9), isTrue);
      expect(sternchenSprite.width, 9);
      expect(sternchenSprite.height, 9);
      expect(sternchenFarben, {
        'o': '#2b1c12',
        'h': '#fff6c2',
        'y': '#ffd25e',
        'd': '#d99a2b',
      });
    });

    testWidgets('Pixel: Umriss, Sitz (−4/−8), Schatten 3 px darunter', (
      tester,
    ) async {
      await tester.runAsync(() async {
        const schatten = '#6aa977';
        final b = await _pixel(
          (c) {
            final g = Px(c);
            zeichneSternchen(g, 0, 0, schatten: hex(schatten));
            g.flush();
          },
          24,
          24,
        );
        // Sprite sitzt bei (Kachelmitte − 4, Kachelmitte − 8) = (4, 0).
        for (var y = 0; y < 9; y++) {
          for (var x = 0; x < 9; x++) {
            final z = _spec[y][x];
            if (z == 'o') {
              expect(_at(b, 24, 4 + x, y), _rgba('#2b1c12'), reason: 'Umriss');
            }
            if (z == 'y' && x == 5 && y == 4) {
              expect(_at(b, 24, 4 + x, y), _rgba('#ffd25e'));
            }
          }
        }
        // Unterkante des Sterns: Zeile 9; 3 px Luft (9, 10, 11); Schatten 12/13.
        int breite(int y) {
          var n = 0;
          for (var x = 0; x < 24; x++) {
            if (_at(b, 24, x, y) == _rgba(schatten)) n++;
          }
          return n;
        }

        for (final y in [9, 10, 11]) {
          expect(breite(y), 0, reason: 'Zeile $y bleibt frei');
        }
        expect(breite(12), 7, reason: 'Schatten 7 × 1');
        expect(breite(13), 5, reason: 'darunter 5 × 1');
        expect(breite(14), 0);
      });
    });

    testWidgets('Schatten in der Weltfarbe: vier Welten, vier Farben', (
      tester,
    ) async {
      // Die Farben stehen in DreamWorld.shadow; die Spec nennt sie.
      const soll = ['#6aa977', '#c4935c', '#bfa56c', '#d3b88a'];
      expect([
        for (final w in DreamWorld.values)
          '#${(w.shadow.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}',
      ], soll);
    });
  });

  group('L2-13: Wippen und Funkeln', () {
    test('Wippen 2 Bilder zu je 600 ms, Funkel-Kreuze alle 300 ms', () {
      (int, int) b(double t) => SternchenComponent.bilder(t, ruhig: false);
      expect(b(0.0), (0, 0));
      expect(b(0.299), (0, 0));
      expect(b(0.3), (0, 1));
      expect(b(0.599), (0, 1));
      expect(b(0.6), (1, 0));
      expect(b(1.199), (1, 1));
      expect(b(1.2), (0, 0));
    });

    test('„Animationen entfernen“: alles steht still', () {
      for (final t in [0.0, 0.31, 0.7, 5.0]) {
        expect(SternchenComponent.bilder(t, ruhig: true), (0, 0));
      }
    });

    testWidgets('wippt 1 px: Bild 2 liegt um 1 px höher', (tester) async {
      await tester.runAsync(() async {
        final b = await _pixel(
          (c) {
            final g = Px(c);
            zeichneSternchen(g, 0, 4, schatten: hex('#6aa977'), wippen: 1);
            g.flush();
          },
          24,
          24,
        );
        // Spitze des Sterns (Zeile 0, Spalte 4) sitzt bei y = 4 − 1.
        expect(_at(b, 24, 8, 3), _rgba('#2b1c12'));
        expect(_at(b, 24, 8, 4), isNot(_rgba('#2b1c12')));
      });
    });
  });

  group('L2-15: Phasen 0–200, 200–700, 700–900 ms', () {
    test('Zahl springt bei 700 ms, Animation endet bei 900 ms', () {
      final e = SternchenEffekte()..start(const Cell(1, 1), ruhig: false);
      expect(e.angezeigt, 0);
      var ms = 0.0;
      double? zahlBei, endeBei;
      for (var i = 0; i < 80; i++) {
        e.update(1 / 60);
        ms += 1000 / 60;
        if (zahlBei == null && e.angezeigt == 1) zahlBei = ms;
        if (endeBei == null && e.aktiv.isEmpty) endeBei = ms;
      }
      expect(zahlBei, inInclusiveRange(700, 700 + 17));
      expect(endeBei, inInclusiveRange(900, 900 + 17));
      expect(e.angezeigt, 1, reason: 'genau einmal');
    });

    test('Phase 3: Hüpfer 0–200 ms, dann ruhig', () {
      final e = SternchenEffekte()..start(const Cell(1, 1), ruhig: false);
      for (var i = 0; i < 43; i++) {
        e.update(1 / 60);
      }
      expect(e.angezeigt, 1);
      expect(e.ankunftMs, isNotNull);
      for (var i = 0; i < 14; i++) {
        e.update(1 / 60);
      }
      expect(e.ankunftMs, isNull);
    });

    test('„Animationen entfernen“: Zahl springt sofort, nichts fliegt', () {
      final e = SternchenEffekte()..start(const Cell(1, 1), ruhig: true);
      expect(e.angezeigt, 1);
      expect(e.aktiv, isEmpty);
    });
  });

  group('Im Spiel', () {
    testWidgets(
      'L2-14/15/16: Einsammeln im Lauf, pling einmal bei 0 ms, Zähler erst ab dem Fund',
      (tester) async {
        final game = await _starte(tester);
        final s = game.session;
        expect(game.hud.value.sterne, 0, reason: 'vorher unsichtbar');
        expect(s.sternchenGefunden, 0);
        // Abstand Figurmitte–Kachelmitte im Moment des Callbacks messen. Die
        // Logik löst beim Erreichen der Kachelmitte aus (0 px), die Spec
        // erlaubt ≤ 6 px: Die Animation startet höchstens 6 px (≈ 47 ms bei
        // 128 px/s) später als nach dem Wortlaut möglich.
        double? abstand;
        final alt = s.onSternchenGefunden!;
        s.onSternchenGefunden = (c) {
          final m = s.mover;
          abstand =
              (game.layout.cellCenter(m.x, m.y) -
                      game.layout.cellCenter(c.x.toDouble(), c.y.toDouble()))
                  .distance;
          alt(c);
        };
        _laufeInsSternchen(game);
        var plingBeiFrame = -1, zahlBeiMs = -1;
        var ms = 0;
        for (var i = 0; i < 90; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (plingBeiFrame < 0 && audio.played.contains(Sound.pling)) {
            plingBeiFrame = i;
            ms = 0;
          }
          if (plingBeiFrame >= 0) ms += 16;
          if (zahlBeiMs < 0 && game.hud.value.sterne == 1) zahlBeiMs = ms;
        }
        expect(s.sternchenGefunden, 1);
        expect(abstand, isNotNull);
        expect(abstand, lessThanOrEqualTo(6), reason: 'L2-14: Abstand ≤ 6 px');
        expect(audio.played.where((x) => x == Sound.pling).length, 1);
        expect(zahlBeiMs, inInclusiveRange(700 - 16, 700 + 32));
        expect(game.hud.value.sterne, 1);
        // Spiel bleibt bedienbar, Status unverändert.
        expect(s.status, LevelStatus.playing);
      },
    );

    testWidgets('L2-16: Zähler zeigt nur die Zahl, Semantik „Sternchen gefunden: 1“', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final game = await _starte(tester);
      expect(find.bySemanticsLabel(RegExp('Sternchen gefunden')), findsNothing);
      _laufeInsSternchen(game);
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.bySemanticsLabel('Sternchen gefunden: 1'), findsOneWidget);
      expect(find.textContaining('von'), findsNothing);
      handle.dispose();
    });

    testWidgets('L2-18: unter dem Nebel unsichtbar, ohne Ton; nach Lichtstoß wieder da', (
      tester,
    ) async {
      final game = await _starte(tester);
      final s = game.session;
      final stern = s.plan.sternchen.first;
      // Figur oben beim Ausgang, damit der Nebel sie nicht einholt.
      s.mover
        ..cell = s.plan.maze.exit
        ..moving = null;
      expect(stern.y, lessThan(s.plan.maze.exit.y));
      s.started = true;
      s.fog.elapsed =
          (stern.y + 1) * s.plan.timeLimit / s.plan.maze.height;
      await tester.pump(const Duration(milliseconds: 16));
      expect(s.sichtbareSternchen, isNot(contains(stern)));
      expect(s.sammleSternchen(stern), isFalse);
      expect(audio.played.where((x) => x == Sound.pling), isEmpty);
      expect(game.sternEffekte.aktiv, isEmpty);
      s.fog.pushBack(s.balancing.flashlightPushSeconds * 20);
      await tester.pump(const Duration(milliseconds: 16));
      expect(s.sichtbareSternchen, contains(stern));
      expect(s.sammleSternchen(stern), isTrue);
      expect(audio.played.where((x) => x == Sound.pling).length, 1);
    });

    testWidgets('L2-19: nach Neustart ist der Zähler weg', (tester) async {
      final game = await _starte(tester);
      _laufeInsSternchen(game);
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.hud.value.sterne, 1);
      game.restartLevel();
      await tester.pump(const Duration(milliseconds: 16));
      expect(game.hud.value.sterne, 0);
      expect(game.sternEffekte.aktiv, isEmpty);
      expect(game.session.sternchenGefunden, 0);
      expect(
        game.session.sichtbareSternchen.length,
        game.session.plan.sternchen.length,
      );
    });

    testWidgets('Phase 2: der Stern fliegt auf der HUD-Ebene, vom Fundort aus', (
      tester,
    ) async {
      final game = await _starte(tester);
      _laufeInsSternchen(game);
      var i = 0;
      while (game.sternEffekte.aktiv.isEmpty && i++ < 200) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.hud.value.fluege, isEmpty, reason: 'Phase 1: Hüpfer im Level');
      while (game.sternEffekte.aktiv.single.ms < 250) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final flug = game.hud.value.fluege;
      expect(flug.length, 1, reason: 'Phase 2');
      // Start liegt auf dem Bildschirm (in Welt-Pixeln der Bildfläche).
      final breite = game.size.x / game.pixelScale.value;
      final hoehe = game.size.y / game.pixelScale.value;
      expect(flug.single.startX, inInclusiveRange(0, breite));
      expect(flug.single.startY, inInclusiveRange(0, hoehe));
      expect(game.hud.value.sterne, 0, reason: 'Zahl springt erst bei 700 ms');
      for (var k = 0; k < 50; k++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.hud.value.fluege, isEmpty);
      expect(game.hud.value.sterne, 1);
    });

    for (final ende in [LevelStatus.won, LevelStatus.caught]) {
      testWidgets(
        'RS-05: Level endet im Flug ($ende), kein Stern hängt im HUD',
        (tester) async {
          final game = await _starte(tester);
          _laufeInsSternchen(game);
          var i = 0;
          while (game.sternEffekte.aktiv.isEmpty && i++ < 200) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          while (game.sternEffekte.aktiv.single.ms < 350) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(game.hud.value.fluege, hasLength(1), reason: 'er fliegt noch');
          expect(game.hud.value.sterne, 0);
          game.session.status = ende;
          for (var k = 0; k < 5; k++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(game.hud.value.fluege, isEmpty, reason: 'nichts hängt im HUD');
          expect(game.sternEffekte.aktiv, isEmpty);
          expect(game.hud.value.sterne, 1, reason: 'Der Fund steht im Zähler');
          expect(game.session.sternchenGefunden, 1, reason: 'und zählt');
          // Auch lange danach bleibt das HUD ruhig.
          for (var k = 0; k < 60; k++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(game.hud.value.fluege, isEmpty);
          expect(game.hud.value.sterne, 1);
        },
      );
    }

    testWidgets('Pause und Minigame: die Animation steht still', (tester) async {
      final game = await _starte(tester);
      game.session.sammleSternchen(game.session.plan.sternchen.first);
      await tester.pump(const Duration(milliseconds: 160));
      final davor = game.sternEffekte.aktiv.single.ms;
      game.pausieren();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.sternEffekte.aktiv.single.ms, davor);
      game.weiterTraeumen();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.sternEffekte.aktiv.single.ms, greaterThan(davor));
    });

    testWidgets('„Animationen entfernen“: Zahl springt direkt, pling bleibt', (
      tester,
    ) async {
      animationenAusOverride = true;
      final game = await _starte(tester);
      game.session.sammleSternchen(game.session.plan.sternchen.first);
      await tester.pump(const Duration(milliseconds: 16));
      expect(game.hud.value.sterne, 1);
      expect(game.sternEffekte.aktiv, isEmpty);
      expect(audio.played, contains(Sound.pling));
    });
  });
}
