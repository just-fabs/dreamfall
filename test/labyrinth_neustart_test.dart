import 'dart:math';

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// RS-01 (UX-Spec 9.3): Nach „eingeholt“ bleiben Labyrinth, Kristalle, Weg
/// und Sternchen gleich. Nur Rätselzeiten und Zeitlimit folgen dem Rang.

String _waende(Maze m) => [
  for (var y = 0; y < m.height; y++)
    for (var x = 0; x < m.width; x++)
      [
        for (final d in Direction.values)
          if (m.isOpen(Cell(x, y), d)) d.name,
      ].join(','),
].join('|');

/// Unabhängige Rechnung des Mindest-Zeitlimits (Nebelkante
/// `height * t / T - 1`, Rätselzeit je Kristall in Weg-Reihenfolge).
double _mindestZeit(LevelPlan p, List<double> secs, Balancing b) {
  var t = 0.0;
  var minT = 0.0;
  final gesehen = <Cell>{};
  for (var i = 0; i < p.route.length; i++) {
    final c = p.route[i];
    if (i > 0) t += 1 / b.playerCellsPerSecond;
    minT = max(minT, p.maze.height * t / (c.y + 1));
    final k = p.crystals.indexOf(c);
    if (k >= 0 && gesehen.add(c)) {
      t += secs[k];
      minT = max(minT, p.maze.height * t / (c.y + 1));
    }
  }
  return minT;
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

void main() {
  group('LevelPlan.mitRaetselzeiten', () {
    for (final level in [5, 11, 16]) {
      test(
        'Level $level: Labyrinth gleich, Zeitlimit passt zu den neuen Zeiten',
        () {
          const b = Balancing();
          for (var s = 1; s <= 20; s++) {
            final alt = LevelPlan.generate(level: level, seed: s * 7919);
            final neu = [for (final z in alt.puzzleSeconds) z * 1.6 + 3];
            final p = LevelPlan.mitRaetselzeiten(alt, puzzleSeconds: neu);
            expect(_waende(p.maze), _waende(alt.maze));
            expect(p.crystals, alt.crystals);
            expect(p.route, alt.route);
            expect(p.sternchen, alt.sternchen);
            expect(p.schaefchen, alt.schaefchen);
            expect(p.versteck, alt.versteck);
            expect(p.laternen, alt.laternen);
            expect(p.puzzleTypes, alt.puzzleTypes);
            expect(p.puzzleSeconds, neu);
            final erwartet =
                _mindestZeit(alt, neu, b) *
                b.bufferFor(level) /
                b.fogSpeedFor(Gruselstufe.kuscheltier);
            expect(p.timeLimit, closeTo(erwartet, 1e-9));
            expect(p.timeLimit, greaterThan(alt.timeLimit));
            // Gleiche Zeiten ergeben das alte Zeitlimit.
            final gleich = LevelPlan.mitRaetselzeiten(
              alt,
              puzzleSeconds: alt.puzzleSeconds,
            );
            expect(gleich.timeLimit, closeTo(alt.timeLimit, 1e-9));
          }
        },
      );
    }
  });

  group('restartLevel im Spiel', () {
    for (final level in [5, 11, 16]) {
      testWidgets(
        'Level $level, Seeds 1-20: Rätsel gelöst, eingeholt, gleiches Level',
        (tester) async {
          tester.view.physicalSize = const Size(1080, 2340);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          for (var seed = 1; seed <= 20; seed++) {
            await tester.pumpWidget(
              DreamfallApp(
                key: ValueKey('$level-$seed'),
                seed: seed,
                startLevel: level,
                setup: const PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
              ),
            );
            await tester.pump(const Duration(milliseconds: 100));
            final game = _spiel(tester);
            final vor = game.session.plan;
            game.puzzleOeffnen(vor.puzzleTypes.first);
            game.puzzleSolved();
            game.restartLevel();
            await tester.pump(const Duration(milliseconds: 16));
            final nach = game.session.plan;
            expect(identical(nach, vor), isFalse);
            expect(_waende(nach.maze), _waende(vor.maze), reason: 'Seed $seed');
            expect(nach.maze.start, vor.maze.start);
            expect(nach.maze.exit, vor.maze.exit);
            expect(nach.crystals, vor.crystals, reason: 'Seed $seed');
            expect(nach.route, vor.route, reason: 'Seed $seed');
            expect(nach.sternchen, vor.sternchen, reason: 'Seed $seed');
            expect(nach.schaefchen, vor.schaefchen, reason: 'Seed $seed');
            expect(nach.versteck, vor.versteck, reason: 'Seed $seed');
            expect(nach.laternen, vor.laternen, reason: 'Seed $seed');
            expect(
              game.session.fog.timeLimit,
              nach.timeLimit,
              reason: 'Seed $seed',
            );
          }
        },
      );
    }
  });
}
