// Stufe 3c: Tor sichtbar (UX-Spec 9.5). Kriterien L3-03 bis L3-06, L3-10,
// L3-11, L3-16 bis L3-19 als Rechen-, Pixel- und Spieltests. Die Bilder stehen
// in `labyrinth_s3c_screenshots_test.dart`.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/tor_ansicht.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/glitzerspur.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/game/world_tiles.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/tor_sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

/// Ein Bild bei 60 fps; „± 1 Bild“ im Zeitplan heißt ± 17 ms.
const _bild = 17.0;

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

TorComponent _tor(DreamfallGame g) =>
    g.world.children.whereType<TorComponent>().single;

Future<DreamfallGame> _starte(
  WidgetTester tester, {
  int level = 1,
  bool zumTor = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DreamfallApp(seed: 3, startLevel: level, setup: _kid),
  );
  await _frames(tester, 30);
  final g = _spiel(tester);
  if (!zumTor) return g;
  final plan = g.session.plan;
  g.session.mover
    ..cell = Cell(plan.torUnten.x, plan.torUnten.y - 1)
    ..moving = null;
  await _frames(tester, 5);
  return g;
}

void _loese(DreamfallGame g) {
  g.session.activePuzzle = g.session.plan.crystals.first;
  g.session.solvePuzzle();
}

/// Pixel eines Sprites als Bytes (RGBA), Breite, Höhe.
Future<(Uint8List, int, int)> _pixel(WidgetTester tester, ui.Image img) async {
  late Uint8List b;
  await tester.runAsync(() async {
    b = (await img.toByteData())!.buffer.asUint8List();
  });
  return (b, img.width, img.height);
}

int _rgba(Uint8List b, int w, int x, int y) {
  final i = (y * w + x) * 4;
  return (b[i + 3] << 24) | (b[i] << 16) | (b[i + 1] << 8) | b[i + 2];
}

int _farbe(String hexStr) => hex(hexStr).toARGB32();

void main() {
  late SilentAudio audio;
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    animationenAusOverride = null;
  });
  tearDown(() => animationenAusOverride = null);

  group('L3-03: Raster je Welt', () {
    // Anzahl der nicht durchsichtigen Pixel je Raster, gezählt im Raster der
    // Spec (labyrinth-mockup.html, GATES.<welt>).
    const erwartet = {
      DreamWorld.wolkenwiese: (232, 154, 92),
      DreamWorld.spielzimmer: (224, 144, 64),
      DreamWorld.unterwasser: (136, 136, 60),
      DreamWorld.suesswald: (202, 140, 124),
    };

    for (final w in DreamWorld.values) {
      test('${w.label}: vier Bilder, 16 × 16, Zählung nach Spec', () {
        final r = torRaster[w]!;
        expect(r.keys, TorBild.values);
        for (final b in TorBild.values) {
          expect(r[b], hasLength(16), reason: '$w $b');
          for (final z in r[b]!) {
            expect(z.length, 16, reason: '$w $b "$z"');
            for (final ch in z.split('')) {
              expect(
                ch == '.' || torFarben[w]!.containsKey(ch),
                isTrue,
                reason: '$w $b: Zeichen "$ch" fehlt in der Palette',
              );
            }
          }
        }
        int n(TorBild b) =>
            r[b]!.join().split('').where((c) => c != '.').length;
        final (zu, halb, offen) = erwartet[w]!;
        expect(n(TorBild.zu), zu);
        expect(n(TorBild.bild2), halb);
        expect(n(TorBild.offen), offen);
        // Bild 1 liegt zwischen „zu“ und „Bild 2“ (rückt zu den Pfosten).
        expect(r[TorBild.bild1], isNot(r[TorBild.zu]));
        expect(r[TorBild.bild1], isNot(r[TorBild.bild2]));
      });

      test('${w.label}: Tor ist ein Gatter, durch das man den Boden sieht', () {
        final zu = torRaster[w]![TorBild.zu]!.join();
        final luecken = zu.split('').where((c) => c == '.').length;
        expect(luecken, greaterThan(20), reason: 'zu: genug durchsichtig');
        // Offen: die Mitte (Spalten 5–10) ist in jeder Zeile frei.
        for (final z in torRaster[w]![TorBild.offen]!) {
          if (w == DreamWorld.spielzimmer) {
            expect(z.substring(0, 8), '........');
          } else {
            expect(z.substring(5, 11), '......');
          }
        }
      });
    }

    test('Eckpunkte der Raster stimmen mit der Spec', () {
      // Wolkenwiese zu: obere Zeile und Riegel.
      expect(
        torRaster[DreamWorld.wolkenwiese]![TorBild.zu]![0],
        '.oo.oo....oo.oo.',
      );
      expect(
        torRaster[DreamWorld.wolkenwiese]![TorBild.bild2]![5],
        'oaaao......oaaao',
      );
      expect(
        torRaster[DreamWorld.spielzimmer]![TorBild.zu]![4],
        '.orRo.orRo.orRo.',
      );
      expect(
        torRaster[DreamWorld.spielzimmer]![TorBild.bild2]![0],
        '......oooooooooo',
      );
      expect(
        torRaster[DreamWorld.unterwasser]![TorBild.zu]![5],
        '..wp..wp.wp..wp.',
      );
      expect(
        torRaster[DreamWorld.unterwasser]![TorBild.offen]![0],
        'ooo..........ooo',
      );
      expect(
        torRaster[DreamWorld.suesswald]![TorBild.zu]![6],
        'oooooooooooooooo',
      );
      expect(
        torRaster[DreamWorld.suesswald]![TorBild.bild2]![6],
        'oooooo....oooooo',
      );
      expect(torFarben[DreamWorld.wolkenwiese], {
        'o': '#4d5a78',
        'a': '#fdf8ef',
        'c': '#c9d2e6',
      });
      expect(torFarben[DreamWorld.spielzimmer]!['y'], '#f2c14e');
      expect(torFarben[DreamWorld.unterwasser]!['t'], '#7d2d25');
      expect(torFarben[DreamWorld.suesswald]!['b'], '#a8643a');
    });

    testWidgets('gerenderte Sprites: durchsichtig bleibt durchsichtig', (
      tester,
    ) async {
      for (final w in DreamWorld.values) {
        for (final b in TorBild.values) {
          final (bytes, bw, bh) = await _pixel(tester, torSprite(w, b).image);
          expect((bw, bh), (16, 16));
          final rows = torRaster[w]![b]!;
          for (var y = 0; y < 16; y++) {
            for (var x = 0; x < 16; x++) {
              final c = rows[y][x];
              final p = _rgba(bytes, 16, x, y);
              if (c == '.') {
                expect(p >>> 24, 0, reason: '$w $b ($x,$y)');
              } else {
                expect(p, _farbe(torFarben[w]![c]!), reason: '$w $b ($x,$y)');
              }
            }
          }
        }
      }
    });

    testWidgets('die Ausgangstür bleibt eine volle Holztür', (tester) async {
      final (bytes, w, _) = await _pixel(tester, doorClosed.image);
      var luecken = 0;
      // Türblatt (Zeilen 1–14) ohne Ecken: kein Loch.
      for (var y = 1; y < 15; y++) {
        for (var x = 3; x < 13; x++) {
          if (_rgba(bytes, w, x, y) >>> 24 == 0) luecken++;
        }
      }
      expect(luecken, 0);
    });
  });

  group('L3-04: Kristall-Schloss 6 × 6', () {
    test('Raster und Farben', () {
      expect(schlossRaster, hasLength(6));
      expect(schlossRaster.every((z) => z.length == 6), isTrue);
      expect(schlossRaster, [
        '..oo..',
        '.owco.',
        'owcCdo',
        'ocCCdo',
        '.oCdo.',
        '..oo..',
      ]);
      final grau = schlossFarben(SchlossFarbe.grau);
      for (final k in 'owcCd'.split('')) {
        expect(grau[k], crystalGrey.pal[k]);
      }
      final gruen = schlossFarben(SchlossFarbe.gruen);
      for (final k in 'owcCd'.split('')) {
        expect(gruen[k], crystalDone.pal[k]);
      }
      final weiss = schlossFarben(SchlossFarbe.weiss);
      for (final k in 'wcCd'.split('')) {
        expect(weiss[k], hex('#ffffff'));
      }
      expect(
        schlossFarben(SchlossFarbe.grau, umriss: true)['o'],
        hex('#ffd25e'),
      );
      expect(schlossFarben(SchlossFarbe.grau, umriss: true)['C'], grau['C']);
    });

    testWidgets('im Spiel bei (5,4) der Tor-Kachel, grau; nach Rätsel 1 grün', (
      tester,
    ) async {
      final g = await _starte(tester);
      final k = g.layout.torKachel!;
      final x = g.layout.tileX(k.$2).round(), y = g.layout.tileY(k.$1).round();
      final tor = _tor(g);
      expect(tor.ansicht.schlossFarbe, SchlossFarbe.grau);
      expect(tor.ansicht.schlossSichtbar, isTrue);

      // Zeichnen in ein Bild und das 6 × 6-Feld bei (5,4) prüfen.
      Future<(Uint8List, int)> zeichne() async {
        late ui.Image img;
        await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final c = Canvas(rec);
          c.translate(-g.layout.tileX(k.$2), -g.layout.tileY(k.$1));
          tor.render(c);
          img = await rec.endRecording().toImage(16, 16);
        });
        final (b, w, _) = await _pixel(tester, img);
        return (b, w);
      }

      var (b, w) = await zeichne();
      expect(x, greaterThan(0));
      expect(y, greaterThan(0));
      for (var yy = 0; yy < 6; yy++) {
        for (var xx = 0; xx < 6; xx++) {
          final c = schlossRaster[yy][xx];
          if (c == '.') continue;
          expect(
            _rgba(b, w, 5 + xx, 4 + yy),
            crystalGrey.pal[c]!.toARGB32(),
            reason: 'grau ($xx,$yy)',
          );
        }
      }
      _loese(g);
      await _frames(tester, 56); // ≈ 900 ms
      expect(tor.ansicht.schlossFarbe, SchlossFarbe.gruen);
      (b, w) = await zeichne();
      expect(_rgba(b, w, 5 + 3, 4 + 3), crystalDone.pal['C']!.toARGB32());
    });
  });

  group('L3-05: Pfosten und Laternen', () {
    test('Laterne 6 × 5, aus grau, an gold', () {
      expect(laterneRaster, ['.oooo.', 'oyyyyo', 'oyhhyo', 'oyyyyo', '.oooo.']);
      final aus = laternenFarben(false), an = laternenFarben(true);
      expect(aus['y'], hex('#8f857a'));
      expect(aus['h'], hex('#bdb3a7'));
      expect(an['y'], hex('#ffd25e'));
      expect(an['h'], hex('#fff6c2'));
      expect(aus['o'], hex('#2b1c12'));
      expect(an['o'], hex('#2b1c12'));
    });

    testWidgets('Laternen bei (5,1) beider Pfosten: aus, nach dem Öffnen an', (
      tester,
    ) async {
      final g = await _starte(tester);
      final tor = _tor(g);
      Future<(Uint8List, int, int)> zeichne() async {
        final l = g.layout;
        final k = l.torKachel!;
        late ui.Image img;
        await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final c = Canvas(rec);
          c.translate(-l.tileX(k.$2 - 1), -l.tileY(k.$1));
          tor.render(c);
          img = await rec.endRecording().toImage(48, 16);
        });
        return _pixel(tester, img);
      }

      // Mitte der Laterne (y = h) bei (5 + 2, 1 + 2) in Pfosten links
      // (Spalte 0) und rechts (Spalte 2).
      var (b, w, _) = await zeichne();
      for (final px0 in [0, 32]) {
        expect(_rgba(b, w, px0 + 7, 3), _farbe('#bdb3a7'), reason: 'aus');
        expect(_rgba(b, w, px0 + 6, 3), _farbe('#8f857a'));
        expect(_rgba(b, w, px0 + 5, 1) >>> 24, 0, reason: 'Ecke durchsichtig');
      }
      expect(tor.ansicht.laternenAn, isFalse);
      _loese(g);
      await _frames(tester, 95); // ≈ 1,5 s
      expect(tor.ansicht.laternenAn, isTrue);
      (b, w, _) = await zeichne();
      for (final px0 in [0, 32]) {
        expect(_rgba(b, w, px0 + 7, 3), _farbe('#fff6c2'), reason: 'an');
        expect(_rgba(b, w, px0 + 6, 3), _farbe('#ffd25e'));
      }
    });

    test('Pfosten sind nie Akzent-Wände', () {
      // Suche Level/Seeds, in denen ein Pfosten nach der Hash-Regel eine
      // Akzent-Wand wäre (Unterwasser, Süßigkeitenwald): dort muss die
      // gezeichnete Kachel der normalen Wand gleichen.
      var gefunden = 0;
      for (final level in [9, 10, 13, 14]) {
        for (var seed = 1; seed <= 400 && gefunden < 3; seed++) {
          final plan = LevelPlan.generate(level: level, seed: seed);
          final l = WorldLayout(plan.maze);
          for (final (r, c) in l.pfosten) {
            if (istAkzentWand(r, c)) gefunden++;
          }
        }
      }
      expect(gefunden, greaterThan(0), reason: 'Suche muss einen Fall finden');
    });

    testWidgets('gezeichneter Pfosten gleicht der normalen Wand', (
      tester,
    ) async {
      var geprueft = 0;
      for (final level in [9, 13]) {
        for (var seed = 1; seed <= 400 && geprueft < 2; seed++) {
          final plan = LevelPlan.generate(level: level, seed: seed);
          final l = WorldLayout(plan.maze);
          final welt = DreamWorld.forLevel(level);
          for (final (r, c) in l.pfosten) {
            if (!istAkzentWand(r, c)) continue;
            final down = l.isFloor(r + 1, c);
            late Uint8List soll, ist;
            await tester.runAsync(() async {
              final ebenen = renderStaticLayers(l, plan, welt, const []);
              final bild = ebenen.oben;
              final all = (await bild.toByteData())!.buffer.asUint8List();
              final x0 = l.tileX(c).round(), y0 = l.tileY(r).round();
              ist = Uint8List(16 * 16 * 4);
              for (var y = 0; y < 16; y++) {
                for (var x = 0; x < 16; x++) {
                  final i = ((y0 + y) * bild.width + x0 + x) * 4;
                  ist.setRange((y * 16 + x) * 4, (y * 16 + x) * 4 + 4, all, i);
                }
              }
              final rec = ui.PictureRecorder();
              final g = Px(Canvas(rec));
              if (welt == DreamWorld.unterwasser) {
                wallKoralle(g, 0, 0, down, r, c, akzentErlaubt: false);
              } else {
                wallLebkuchen(g, 0, 0, down, r, c, akzentErlaubt: false);
              }
              g.flush();
              final img = await rec.endRecording().toImage(16, 16);
              soll = (await img.toByteData())!.buffer.asUint8List();
            });
            expect(
              ist,
              soll,
              reason: 'Level $level Seed $seed Pfosten ($r,$c)',
            );
            geprueft++;
          }
        }
      }
      expect(geprueft, greaterThan(0));
    });
  });

  group('Lichtfaden: Kreuze verschwinden erst am Ziel', () {
    test('kein Kreuz verschwindet vor seinem Ziel', () {
      TorAnsicht a(double ms) => TorAnsicht.von(ms: ms, ruhig: false);
      final ankunft = [for (var k = 0; k < 5; k++) 590.0 + 40 * k];
      expect(ankunft, [590, 630, 670, 710, 750]);
      // Zu jeder Zeit fliegt genau so viele Kreuze, wie gestartet und noch
      // nicht angekommen sind.
      for (var t = 150.0; t < 750; t += 1) {
        var soll = 0;
        for (var k = 0; k < 5; k++) {
          if (t >= 150 + 40.0 * k && t < ankunft[k]) soll++;
        }
        expect(a(t).faden.length, soll, reason: 't = $t');
      }
      // Kurz vor der Ankunft ist das Kreuz (fast) am Ziel, danach weg.
      for (final z in ankunft) {
        expect(
          a(z - 1).faden.reduce((x, y) => x > y ? x : y),
          greaterThan(0.99),
        );
        final davor = a(z - 1).faden.length;
        expect(a(z).faden.length, davor - 1, reason: 'bei $z ms genau eines');
      }
      expect(a(750).faden, isEmpty);
    });
  });

  group('L3-06: Zeitplan', () {
    test('Zustände an den Grenzen (± 1 Bild)', () {
      TorAnsicht a(double ms) => TorAnsicht.von(ms: ms, ruhig: false);
      // Vor 750: Schloss grau, Tor zu, Laternen aus.
      expect(a(0).schlossFarbe, SchlossFarbe.grau);
      expect(a(749 - _bild).bild, TorBild.zu);
      // Lichtfaden 150–750.
      expect(a(100).faden, isEmpty);
      expect(a(160).faden, isNotEmpty);
      expect(a(740).faden, isNotEmpty);
      expect(a(750 + _bild).faden, isEmpty);
      expect(a(160).faden, hasLength(1));
      // Fünf Kreuze im Abstand von 40 ms (Start 150 + 40·k, Flug 440 ms):
      // sie kommen bei 590, 630, 670, 710 und 750 ms an.
      final alle = <int>{};
      for (var t = 150.0; t < 750; t += 1) {
        alle.add(a(t).faden.length);
      }
      expect(alle.reduce((x, y) => x > y ? x : y), 5);
      // Blitz 750–850.
      expect(a(750 + _bild).schlossFarbe, SchlossFarbe.weiss);
      expect(a(850 - _bild).schlossFarbe, SchlossFarbe.weiss);
      expect(a(850 + _bild).schlossFarbe, SchlossFarbe.gruen);
      expect(a(850 + _bild).schlossSichtbar, isTrue);
      // 1000: Bild 1, Schloss noch zu sehen.
      expect(a(1000 - _bild).bild, TorBild.zu);
      expect(a(1000 + _bild).bild, TorBild.bild1);
      expect(a(1100).schlossSichtbar, isTrue);
      // 1200: Bild 2, kein Schloss mehr.
      expect(a(1200 - _bild).bild, TorBild.bild1);
      expect(a(1200 + _bild).bild, TorBild.bild2);
      expect(a(1300).schlossSichtbar, isFalse);
      // 1400: offen, Laternen an.
      expect(a(1400 - _bild).bild, TorBild.bild2);
      expect(a(1400 - _bild).laternenAn, isFalse);
      expect(a(1400).bild, TorBild.offen);
      expect(a(1400).laternenAn, isTrue);
    });

    test('Funkeln 1400–1900: drei Kreuze steigen 8 px auf und vergehen', () {
      TorAnsicht a(double offenMs) =>
          TorAnsicht.von(ms: 1400, offenMs: offenMs, ruhig: false);
      expect(a(0).funkeln.keys, [0]);
      expect(a(150).funkeln.keys, containsAll([0, 1]));
      expect(a(350).funkeln.keys, containsAll([1, 2]));
      expect(a(500 + _bild).funkeln, isEmpty);
      // Höhe: Fortschritt 0 → 1 entspricht 8 px.
      expect(TorZeiten.funkelHub, 8);
      // Alles ist spätestens bei 1900 ms (500 ms nach 1400) vorbei.
      expect(
        TorZeiten.offen +
            (TorZeiten.funkelAnzahl - 1) * TorZeiten.funkelStaffel +
            TorZeiten.funkelDauer,
        lessThanOrEqualTo(TorZeiten.funkelEnde),
      );
    });

    test('Töne: pling einmal bei 750, door einmal bei 1000, nie wrong', () {
      final alle = <Sound>[];
      double? vorher;
      final zeiten = <double>[];
      for (var t = 0.0; t <= 2000; t += 16) {
        final jetzt = t > 1400 ? 1400.0 : t;
        final s = torToene(vorher, jetzt);
        for (final x in s) {
          zeiten.add(t);
          alle.add(x);
        }
        vorher = jetzt;
      }
      expect(alle, [Sound.pling, Sound.door]);
      expect(zeiten[0], inInclusiveRange(750, 750 + _bild));
      expect(zeiten[1], inInclusiveRange(1000, 1000 + _bild));
      expect(alle, isNot(contains(Sound.wrong)));
      expect(torToene(null, null), isEmpty);
      expect(torToene(null, 0), isEmpty);
    });

    testWidgets('im Spiel: Start mit dem Lichtstoß, Töne und Zustände', (
      tester,
    ) async {
      final g = await _starte(tester);
      final tor = _tor(g);
      audio.played.clear();
      expect(tor.ansicht.bild, TorBild.zu);
      _loese(g);
      expect(g.session.torOeffnenMs, 0);
      var plingMs = -1.0, doorMs = -1.0;
      final bilder = <TorBild>[];
      var gruenAb = -1.0, offenAb = -1.0, laterneAb = -1.0, faden = 0;
      for (var i = 0; i < 130; i++) {
        await _frames(tester, 1);
        final ms = g.session.torOeffnenMs!;
        final a = tor.ansicht;
        if (a.faden.length > faden) {
          faden = a.faden.length;
        }
        if (plingMs < 0 && audio.played.contains(Sound.pling)) plingMs = ms;
        if (doorMs < 0 && audio.played.contains(Sound.door)) doorMs = ms;
        if (gruenAb < 0 && a.schlossFarbe == SchlossFarbe.gruen) gruenAb = ms;
        if (offenAb < 0 && a.bild == TorBild.offen) offenAb = ms;
        if (laterneAb < 0 && a.laternenAn) laterneAb = ms;
        if (bilder.isEmpty || bilder.last != a.bild) bilder.add(a.bild);
      }
      expect(plingMs, inInclusiveRange(750, 750 + _bild));
      expect(gruenAb, inInclusiveRange(850, 850 + _bild + 16));
      expect(doorMs, inInclusiveRange(1000, 1000 + _bild));
      expect(offenAb, inInclusiveRange(1400, 1400 + _bild));
      expect(laterneAb, offenAb);
      expect(bilder, TorBild.values);
      expect(faden, greaterThanOrEqualTo(5));
      expect(audio.played.where((s) => s == Sound.pling), hasLength(1));
      expect(audio.played.where((s) => s == Sound.door), hasLength(1));
      expect(audio.played, isNot(contains(Sound.wrong)));
      expect(audio.played, contains(Sound.light));
    });

    testWidgets('Lichtfaden: Funkel-Kreuze auf der Linie Kristall → Schloss', (
      tester,
    ) async {
      final g = await _starte(tester);
      final faden = g.world.children.whereType<TorFadenComponent>().single;
      _loese(g);
      await _frames(tester, 25); // ≈ 400 ms
      final ms = g.session.torOeffnenMs!;
      final ans = TorAnsicht.von(ms: ms, ruhig: false);
      expect(ans.faden, hasLength(5));
      final (von, nach) = faden.linie()!;
      late Uint8List bytes;
      late int breite;
      await tester.runAsync(() async {
        final rec = ui.PictureRecorder();
        faden.render(Canvas(rec));
        final img = await rec.endRecording().toImage(
          g.layout.width.ceil(),
          g.layout.height.ceil(),
        );
        breite = img.width;
        bytes = (await img.toByteData())!.buffer.asUint8List();
      });
      for (final p in ans.faden) {
        final o = Offset.lerp(von, nach, p)!;
        final x = o.dx.round(), y = o.dy.round();
        expect(_rgba(bytes, breite, x, y), _farbe('#ffffff'), reason: 'Mitte');
        for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          expect(
            _rgba(bytes, breite, x + dx, y + dy),
            _farbe('#fff6c2'),
            reason: 'Arm $dx,$dy',
          );
        }
      }
      // Das Ende liegt auf dem Schloss (Tor im Bild: nicht abgeschnitten).
      final k = g.layout.torKachel!;
      expect(nach.dx, g.layout.tileX(k.$2) + 8);
      expect(nach.dy, g.layout.tileY(k.$1) + 7);
    });

    test('Lichtfaden endet am Bildrand, wenn das Tor außerhalb liegt', () {
      const fenster = Rect.fromLTRB(0, 100, 200, 300);
      // Ende im Bild: unverändert.
      expect(
        TorFadenComponent.begrenze(
          const Offset(100, 250),
          const Offset(100, 150),
          fenster,
        ),
        const Offset(100, 150),
      );
      // Tor oben außerhalb: der Faden endet an der Oberkante.
      final e = TorFadenComponent.begrenze(
        const Offset(100, 250),
        const Offset(100, 0),
        fenster,
      );
      expect(e.dx, closeTo(100, 1e-9));
      expect(e.dy, closeTo(100, 1e-9));
      // Schräg.
      final s = TorFadenComponent.begrenze(
        const Offset(100, 250),
        const Offset(300, 50),
        fenster,
      );
      expect(fenster.inflate(1e-6).contains(s), isTrue);
      expect(s.dx > 100 && s.dy < 250, isTrue);
    });
  });

  group('L3-10 / L3-11: Stupser', () {
    testWidgets(
      'Wackeln ±1 px in 4 Bildern zu 60 ms, Schloss leuchtet 2 × 200',
      (tester) async {
        final g = await _starte(tester);
        final tor = _tor(g);
        g.session.mover
          ..cell = g.session.plan.torUnten
          ..moving = null;
        await _frames(tester, 3);
        audio.played.clear();
        g.steer(Direction.up);
        expect(tor.stupserMs, 0);
        // Die Komponente steht still bis zum nächsten Bild; dann pro 20 ms.
        final dx = <int>[];
        final leucht = <bool>[];
        for (var i = 0; i < 28; i++) {
          final a = tor.ansicht;
          dx.add(a.wackelDx);
          leucht.add(a.schlossUmriss);
          await _frames(tester, 1, 20);
        }
        // 0–240 ms: ±1 in vier Bildern zu 60 ms (je 3 Messungen à 20 ms).
        expect(dx.sublist(0, 3).toSet(), {-1});
        expect(dx.sublist(3, 6).toSet(), {1});
        expect(dx.sublist(6, 9).toSet(), {-1});
        expect(dx.sublist(9, 12).toSet(), {1});
        expect(dx.sublist(13).toSet(), {0});
        // Leuchten: 0–200, Pause, 300–500.
        expect(leucht.sublist(0, 9).every((x) => x), isTrue);
        expect(leucht.sublist(11, 14).every((x) => !x), isTrue);
        expect(leucht.sublist(16, 24).every((x) => x), isTrue);
        expect(leucht.last, isFalse);
        // Kein Effekt-Ton, auch nicht wrong (L3-11).
        expect(audio.played, isEmpty);
        expect(tor.stupserMs, isNull);
      },
    );

    testWidgets('Stehen ≥ 800 ms stupst von selbst, ebenfalls ohne Ton', (
      tester,
    ) async {
      final g = await _starte(tester);
      g.session.mover
        ..cell = g.session.plan.torUnten
        ..moving = null;
      audio.played.clear();
      await _frames(tester, 40); // 640 ms
      expect(g.session.stupserAnzahl, 0);
      await _frames(tester, 15);
      expect(g.session.stupserAnzahl, 1);
      expect(_tor(g).stupserMs, isNotNull);
      expect(audio.played, isEmpty);
    });

    testWidgets('Pause: Wackeln steht still', (tester) async {
      final g = await _starte(tester);
      g.session.mover
        ..cell = g.session.plan.torUnten
        ..moving = null;
      await _frames(tester, 3);
      g.steer(Direction.up);
      await _frames(tester, 2, 20);
      final ms = _tor(g).stupserMs;
      g.session.paused = true;
      await _frames(tester, 10, 20);
      expect(_tor(g).stupserMs, ms);
    });
  });

  group('L3-17: „Animationen entfernen“', () {
    test('ein einziger Schritt bei 1000 ms', () {
      TorAnsicht a(double ms, {double? s}) =>
          TorAnsicht.von(ms: ms, stupserMs: s, ruhig: true);
      for (var t = 0.0; t < 1000; t += 16) {
        final x = a(t);
        expect(x.faden, isEmpty, reason: '$t: kein Lichtfaden');
        expect(x.bild, TorBild.zu, reason: '$t: keine Zwischenbilder');
        expect(x.schlossFarbe, SchlossFarbe.grau);
        expect(x.laternenAn, isFalse);
        expect(x.funkeln, isEmpty);
      }
      final x = a(1000);
      expect(x.bild, TorBild.offen);
      expect(x.schlossFarbe, SchlossFarbe.gruen);
      expect(x.laternenAn, isTrue);
      expect(x.faden, isEmpty);
      expect(a(1000, s: 0).funkeln, isEmpty);
      // Stupser: kein Wackeln, Schloss leuchtet ruhig 400 ms.
      for (var s = 0.0; s < 400; s += 10) {
        final y = a(0, s: s);
        expect(y.wackelDx, 0);
        expect(y.schlossUmriss, isTrue, reason: 's=$s');
      }
      expect(a(0, s: 400).schlossUmriss, isFalse);
    });

    testWidgets('im Spiel: door bleibt, nichts wackelt, alles bei 1000 ms', (
      tester,
    ) async {
      animationenAusOverride = true;
      final g = await _starte(tester);
      final tor = _tor(g);
      audio.played.clear();
      _loese(g);
      var gleich = -1.0;
      for (var i = 0; i < 90; i++) {
        await _frames(tester, 1);
        final a = tor.ansicht;
        final ms = g.session.torOeffnenMs!;
        expect(a.faden, isEmpty);
        expect(a.funkeln, isEmpty);
        expect(a.bild == TorBild.offen, a.laternenAn);
        expect(a.bild == TorBild.offen, a.schlossFarbe == SchlossFarbe.gruen);
        if (ms < 1000 - _bild) {
          expect(a.bild, TorBild.zu);
          expect(a.schlossFarbe, SchlossFarbe.grau);
        }
        if (gleich < 0 && a.bild == TorBild.offen) gleich = ms;
      }
      expect(gleich, inInclusiveRange(1000, 1000 + _bild));
      expect(audio.played.where((s) => s == Sound.door), hasLength(1));
      expect(audio.played, isNot(contains(Sound.wrong)));
    });
  });

  group('L3-16: Neustart', () {
    testWidgets('Tor zu, Schloss grau, Laternen aus', (tester) async {
      final g = await _starte(tester);
      _loese(g);
      await _frames(tester, 95);
      expect(_tor(g).ansicht.bild, TorBild.offen);
      expect(_tor(g).ansicht.laternenAn, isTrue);
      g.restartLevel();
      await _frames(tester, 5);
      final a = _tor(g).ansicht;
      expect(a.bild, TorBild.zu);
      expect(a.schlossFarbe, SchlossFarbe.grau);
      expect(a.schlossSichtbar, isTrue);
      expect(a.laternenAn, isFalse);
      expect(a.funkeln, isEmpty);
    });
  });

  group('L3-18: Semantik', () {
    testWidgets('„Tor, zu“ wechselt zu „Tor, offen“, Ansage nur beim Wechsel', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final g = await _starte(tester);
      final texte = <String?>[];
      void merke() {
        final t = g.hud.value.tor;
        if (texte.isEmpty || texte.last != t) texte.add(t);
      }

      g.hud.addListener(merke);
      merke();
      expect(find.bySemanticsLabel('Tor, zu'), findsOneWidget);
      expect(find.bySemanticsLabel('Tor, offen'), findsNothing);
      await _frames(tester, 20);
      _loese(g);
      await _frames(tester, 110);
      expect(find.bySemanticsLabel('Tor, offen'), findsOneWidget);
      expect(find.bySemanticsLabel('Tor, zu'), findsNothing);
      // Genau ein Wechsel; kein Flackern in den Zwischenbildern.
      expect(texte, ['Tor, zu', 'Tor, offen']);
      g.hud.removeListener(merke);
      handle.dispose();
    });
  });

  group('L3-19: Spur und Sternchen in beiden Räumen', () {
    testWidgets('Spur geht durch die offene Tor-Kachel', (tester) async {
      final g = await _starte(tester, zumTor: false);
      final s = g.session, plan = s.plan;
      // Die Figur läuft den echten Weg vom Start durch das Tor (Rätsel 1
      // wird abgekürzt gelöst, am geschlossenen Tor wartet sie).
      for (var i = 0; i < 6000 && s.mover.cell != plan.torOben; i++) {
        if (g.currentPuzzle != null) g.puzzleSolved();
        if (!s.mover.isMoving && s.activePuzzle == null) {
          final ziel = s.solved.isEmpty ? plan.crystals.first : plan.torOben;
          final p = plan.maze.shortestPath(s.mover.cell, ziel);
          if (p.length > 1) g.steer(Maze.directionTo(p[0], p[1]));
        }
        await _frames(tester, 1);
      }
      expect(s.status, LevelStatus.playing);
      expect(s.mover.cell, plan.torOben);
      expect(s.torOffen, isTrue);
      final tor = Strecke(plan.torUnten, plan.torOben);
      expect(s.spur, contains(tor));
      // Spur in beiden Räumen: Strecken unterhalb und oberhalb der Tor-Reihe
      // (soweit der Nebel sie nicht verweht hat, zählt die Tor-Strecke).
      final k = g.layout.torKachel!;
      final y0 = g.layout.tileY(k.$1), x0 = g.layout.tileX(k.$2);
      final koerner = GlitzerSpur(s, g.layout).koerner(tor);
      expect(
        koerner.where(
          (p) => p.$2 >= y0 && p.$2 < y0 + 16 && p.$1 >= x0 && p.$1 < x0 + 16,
        ),
        isNotEmpty,
        reason: 'mindestens ein Korn auf der Tor-Kachel',
      );
    });

    test('ein Sternchen im unteren, eines im oberen Raum', () {
      for (var level = 1; level <= 16; level++) {
        final plan = LevelPlan.generate(level: level, seed: 3);
        final unten = plan.sternchen.where(plan.imUnterenRaum).length;
        expect(unten, 1, reason: 'Level $level unten');
        expect(plan.sternchen.length - unten, 1, reason: 'Level $level oben');
      }
    });

    testWidgets('Sternchen im Spiel: beide Räume haben ein Sternchen im Plan', (
      tester,
    ) async {
      final g = await _starte(tester);
      final plan = g.session.plan;
      expect(plan.sternchen.where(plan.imUnterenRaum), hasLength(1));
      expect(plan.sternchen.where((c) => !plan.imUnterenRaum(c)), hasLength(1));
      expect(g.session.sichtbareSternchen, isNotEmpty);
    });
  });
}
