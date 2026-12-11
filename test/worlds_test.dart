import 'dart:collection';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/game/world_tiles.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG-Kontrast zweier Farben.
double _kontrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

Color _hex(String s) => Color(int.parse('FF${s.substring(1)}', radix: 16));

void main() {
  late SilentAudio audio;
  setUp(() => Sfx.out = audio = SilentAudio());

  group('Weltzuordnung (Spec 5.3)', () {
    test('alle 16 Level: je 4 pro Welt, kein Wechsel mehr', () {
      const erwartet = {
        1: DreamWorld.wolkenwiese, 2: DreamWorld.wolkenwiese, //
        3: DreamWorld.wolkenwiese, 4: DreamWorld.wolkenwiese,
        5: DreamWorld.spielzimmer, 6: DreamWorld.spielzimmer,
        7: DreamWorld.spielzimmer, 8: DreamWorld.spielzimmer,
        9: DreamWorld.unterwasser, 10: DreamWorld.unterwasser,
        11: DreamWorld.unterwasser, 12: DreamWorld.unterwasser,
        13: DreamWorld.suesswald, 14: DreamWorld.suesswald,
        15: DreamWorld.suesswald, 16: DreamWorld.suesswald,
      };
      for (final e in erwartet.entries) {
        expect(DreamWorld.forLevel(e.key), e.value, reason: 'Level ${e.key}');
      }
    });

    test('Musik je Welt und Weltnamen', () {
      expect(DreamWorld.wolkenwiese.music, Music.wiese);
      expect(DreamWorld.spielzimmer.music, Music.spielzimmer);
      expect(DreamWorld.unterwasser.music, Music.unterwasser);
      expect(DreamWorld.suesswald.music, Music.suesswald);
      expect(DreamWorld.unterwasser.label, 'Unterwasser-Traum');
      expect(DreamWorld.suesswald.label, 'Süßigkeitenwald');
    });
  });

  group('Deko-Platzierung', () {
    test('Deko steht nur auf Boden, nie auf Start, Tür, Kristall; Wege frei', () {
      for (var level = 1; level <= 16; level++) {
        for (var seed = 0; seed < 15; seed++) {
          final plan = LevelPlan.generate(level: level, seed: seed);
          final l = WorldLayout(plan.maze);
          final world = DreamWorld.forLevel(level);
          final decor = placeDecor(l, plan, world);
          final verboten = {
            l.cellTile(plan.maze.start),
            l.cellTile(plan.maze.exit),
            for (final c in plan.crystals) l.cellTile(c),
          };
          final belegt = <(int, int)>{};
          for (final d in decor) {
            final reason = 'Level $level Seed $seed ${d.type} (${d.r},${d.c})';
            expect(l.isFloor(d.r, d.c), isTrue, reason: reason);
            expect(verboten.contains((d.r, d.c)), isFalse, reason: reason);
            expect(belegt.add((d.r, d.c)), isTrue, reason: 'doppelt: $reason');
          }
          // Deko ist rein visuell (keine Kollision): jede Bodenkachel bleibt
          // vom Start aus erreichbar, auch die mit Deko.
          final erreicht = _flut(l, l.cellTile(plan.maze.start));
          for (var r = 0; r < l.rows; r++) {
            for (var c = 0; c < l.cols; c++) {
              if (l.isFloor(r, c)) {
                expect(erreicht.contains((r, c)), isTrue, reason: '$r,$c');
              }
            }
          }
        }
      }
    });

    test('Welt 3 und 4: Sackgassen-Deko steht in Sackgassen, Mischung wechselt', () {
      const sackgassen = {'muschel', 'amphore', 'lollipop', 'teich'};
      const erlaubt = {
        DreamWorld.unterwasser: {
          'seegras', 'muschel', 'seestern', 'blasen', 'amphore', 'faecher', //
        },
        DreamWorld.suesswald: {
          'zuckerstange', 'gummi', 'lollipop', 'bonbons', 'teich', //
          'marshmallow',
        },
      };
      for (final world in erlaubt.keys) {
        final level = world == DreamWorld.unterwasser ? 10 : 14;
        final typen = <String>{};
        final mischungen = <String>{};
        for (var seed = 0; seed < 15; seed++) {
          final plan = LevelPlan.generate(level: level, seed: seed);
          final l = WorldLayout(plan.maze);
          final decor = placeDecor(l, plan, world);
          expect(decor, isNotEmpty);
          mischungen.add(decor.map((d) => '${d.type}${d.r}${d.c}').join());
          for (final d in decor) {
            expect(erlaubt[world], contains(d.type));
            typen.add(d.type);
            if (sackgassen.contains(d.type)) {
              var n = 0;
              for (final (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)]) {
                if (l.isFloor(d.r + dr, d.c + dc)) n++;
              }
              expect(n, 1, reason: '${d.type} muss in einer Sackgasse stehen');
            }
          }
        }
        expect(typen.length, greaterThanOrEqualTo(5), reason: '$world: $typen');
        expect(mischungen.length, greaterThan(10));
      }
    });
  });

  group('Wand und Boden (Spec 5.1/5.2, Design-Regeln)', () {
    test('Akzent-Wand: nie nebeneinander, höchstens 1 von 8', () {
      var kacheln = 0, akzente = 0;
      for (var r = 0; r < 60; r++) {
        for (var c = 0; c < 60; c++) {
          kacheln++;
          if (!istAkzentWand(r, c)) continue;
          akzente++;
          expect(istAkzentWand(r, c + 1), isFalse);
          expect(istAkzentWand(r + 1, c), isFalse);
        }
      }
      expect(akzente, greaterThan(0));
      expect(akzente / kacheln, lessThanOrEqualTo(1 / 8));
    });

    test('Boden ruhig (Schachbrett ≤ 1,1 : 1), Wand klar heller/dunkler', () {
      final welten = {
        'Unterwasser': (sandA, sandB, korallenWand, seetangWand),
        'Süßigkeitenwald': (zuckerA, zuckerB, lebkuchenWand, gummiWand),
      };
      for (final e in welten.entries) {
        final (a, b, wand, akzent) = e.value;
        final boden = [_hex(a), _hex(b)];
        expect(_kontrast(boden[0], boden[1]), lessThanOrEqualTo(1.1));
        for (final w in [wand, akzent]) {
          for (final bo in boden) {
            // Deckfläche klar anders als Boden, Vorderkante dunkler als beide
            expect(
              _kontrast(w.top, bo),
              greaterThanOrEqualTo(2.0),
              reason: '${e.key}: Deckfläche vs Boden',
            );
            expect(
              _kontrast(w.front, bo),
              greaterThanOrEqualTo(4.0),
              reason: '${e.key}: Vorderkante vs Boden',
            );
          }
          expect(w.front.computeLuminance(), lessThan(w.top.computeLuminance()));
          expect(w.frontLo.computeLuminance(), lessThan(w.front.computeLuminance()));
        }
      }
    });

    test('Grummel #2e3550 und Nebel heben sich von beiden neuen Böden ab', () {
      final grummel = _hex('#2e3550'), nebel = _hex('#0e0c12');
      for (final boden in [sandA, sandB, zuckerA, zuckerB, sandSchatten, zuckerSchatten]) {
        expect(_kontrast(grummel, _hex(boden)), greaterThanOrEqualTo(4.5), reason: boden);
        expect(_kontrast(nebel, _hex(boden)), greaterThanOrEqualTo(7), reason: boden);
      }
    });
  });

  group('Render-Smoke', () {
    for (final (level, world, musik) in [
      (9, DreamWorld.unterwasser, Music.unterwasser),
      (13, DreamWorld.suesswald, Music.suesswald),
    ]) {
      testWidgets('Level $level ($world): 60 Frames ohne Exception, Musik passt', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1080, 2340);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          DreamfallApp(
            seed: 5,
            startLevel: level,
            setup: const PlayerSetup(name: 'Finn', albtraumName: 'Grummel'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        final game = tester
            .widget<GameWidget<DreamfallGame>>(
              find.byType(GameWidget<DreamfallGame>),
            )
            .game!;
        expect(game.dreamWorld, world);
        expect(audio.current, musik);
        expect(find.text('Level $level'), findsOneWidget);

        // losfahren, damit Nebel und Bewohner laufen
        final s = game.session;
        final weg = s.plan.maze.shortestPath(s.mover.cell, s.plan.maze.exit);
        game.steer(Maze.directionTo(weg[0], weg[1]));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// Alle vom Start aus begehbaren Bodenkacheln (Flutfüllung auf dem Raster).
Set<(int, int)> _flut(WorldLayout l, (int, int) start) {
  final gesehen = <(int, int)>{start};
  final queue = Queue<(int, int)>()..add(start);
  while (queue.isNotEmpty) {
    final (r, c) = queue.removeFirst();
    for (final (dr, dc) in [(0, 1), (1, 0), (0, -1), (-1, 0)]) {
      final n = (r + dr, c + dc);
      if (l.isFloor(n.$1, n.$2) && gesehen.add(n)) queue.add(n);
    }
  }
  return gesehen;
}
