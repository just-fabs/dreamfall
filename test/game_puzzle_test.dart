import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Spielt ein ganzes Level im echten Spiel: laufen, Kristall, Minigame per
/// Antippen lösen, weiter zur Tür.
Future<DreamfallGame> playLevel(
  WidgetTester tester, {
  required int level,
  required int seed,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  await tester.pumpWidget(
    DreamfallApp(
      seed: seed,
      startLevel: level,
      setup: const PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  final game = tester
      .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
      .game!;

  final seenTypes = <String>[];
  for (var frame = 0; frame < 20000; frame++) {
    final s = game.session;
    if (s.status != LevelStatus.playing) break;
    final puzzle = game.currentPuzzle;
    if (puzzle != null) {
      expect(find.text(puzzle.type.label), findsOneWidget);
      seenTypes.add(puzzle.type.label);
      await solveByTapping(tester, puzzle);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(
        game.currentPuzzle,
        isNull,
        reason: 'Minigame schließt nach Lösen',
      );
      continue;
    }
    if (!s.mover.isMoving && s.activePuzzle == null) {
      final target =
          s.plan.crystals.where((c) => !s.solved.contains(c)).firstOrNull ??
          s.plan.maze.exit;
      final path = s.plan.maze.shortestPath(s.mover.cell, target);
      if (path.length > 1) game.steer(Maze.directionTo(path[0], path[1]));
    }
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(seenTypes.length, 2, reason: 'zwei Minigames pro Level: $seenTypes');
  return game;
}

void main() {
  for (final (level, seed) in [(1, 11), (2, 12), (3, 13), (4, 14)]) {
    testWidgets('Level $level komplett mit echten Minigames (Kuscheltier)', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      final game = await playLevel(tester, level: level, seed: seed);
      expect(game.session.status, LevelStatus.won);
      // Neues Levelende (ux-spec 4.3/4.4): erst das gute Ende wählen.
      expect(find.text('Ein Geschenk!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Eingeholt während eines Minigames: Rätsel schließt sauber', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    await tester.pumpWidget(
      const DreamfallApp(
        seed: 5,
        setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final game = tester
        .widget<GameWidget<DreamfallGame>>(
          find.byType(GameWidget<DreamfallGame>),
        )
        .game!;
    // Bis zum ersten Kristall laufen.
    for (var f = 0; f < 5000 && game.currentPuzzle == null; f++) {
      final s = game.session;
      if (!s.mover.isMoving) {
        final path = s.plan.maze.shortestPath(
          s.mover.cell,
          s.plan.crystals.first,
        );
        if (path.length > 1) game.steer(Maze.directionTo(path[0], path[1]));
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.currentPuzzle, isNotNull);
    // Erklärung wegtippen (währenddessen steht der Nebel), dann nichts tun,
    // bis der Nebel kommt.
    await dismissIntro(tester);
    for (
      var f = 0;
      f < 60 * 400 && game.session.status == LevelStatus.playing;
      f++
    ) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(game.session.status, LevelStatus.caught);
    expect(game.currentPuzzle, isNull);
    expect(find.text('Hihi!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
