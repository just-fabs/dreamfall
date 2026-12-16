import 'dart:math';

import 'package:dreamfall/core/breathing.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/minigames/sudoku.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Einen Atemzug machen: [hold] Sekunden halten, dann loslassen und
/// das Wegpusten abwarten.
Future<void> breathe(WidgetTester tester, {double hold = 2.6}) async {
  final area = find.byKey(const ValueKey('atem-flaeche'));
  expect(area, findsOneWidget);
  final g = await tester.startGesture(tester.getCenter(area));
  await tester.pump(Duration(milliseconds: (hold * 1000).round()));
  await g.up();
  await tester.pump(const Duration(milliseconds: 2300));
}

/// Zeit in kleinen Schritten vorspulen (wie echte Frames).
Future<void> settle(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 20).round(); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('Atemübung (Logik)', () {
    test('halten, loslassen, pusten – zwei Atemzüge', () {
      final ex = BreathExercise();
      ex.press(0);
      expect(ex.phase, BreathPhase.inhaling);
      expect(ex.fill(1.75), closeTo(0.5, 1e-9));
      ex.release(2.5);
      expect(ex.phase, BreathPhase.exhaling);
      ex.update(4.6);
      expect(ex.completed, 1);
      expect(ex.phase, BreathPhase.ready);
      ex.press(5);
      ex.release(8);
      ex.update(10.1);
      expect(ex.done, isTrue);
    });

    test('zu kurz eingeatmet zählt nicht', () {
      final ex = BreathExercise();
      ex.press(0);
      ex.release(1);
      expect(ex.phase, BreathPhase.ready);
      expect(ex.tooShort, isTrue);
      expect(ex.completed, 0);
    });
  });

  group('Hilfe-Knopf (Logik)', () {
    test('eine Hilfe löst das ganze Rätsel, danach gibt es nichts zu helfen', () {
      final s = SudokuPuzzle.generate(1, Random(1));
      expect(s.canHint, isTrue);
      expect(s.loeseMitHilfe(), isTrue);
      expect(s.cells.contains(-1), isFalse);
      expect(s.mitHilfe, isTrue);
      expect(s.loeseMitHilfe(), isFalse);
      expect(s.canHint, isFalse);
    });

    test('pausierte Session: Nebel und Figur stehen', () {
      final plan = LevelPlan.generate(level: 1, seed: 3);
      final s = LevelSession(plan)
        ..started = true
        ..paused = true;
      s.steer(
        Direction.values.firstWhere(
          (d) => plan.maze.isOpen(plan.maze.start, d),
        ),
      );
      s.update(30);
      expect(s.fog.elapsed, 0);
      expect(s.mover.progress, 0);
      s.paused = false;
      s.update(1);
      expect(s.fog.elapsed, closeTo(1, 1e-9));
    });
  });

  group('Hilfe-Knopf (Oberfläche)', () {
    Future<(bool, List<bool>)> pump(
      WidgetTester tester,
      Puzzle p,
      Begleiter b,
    ) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      var solved = false;
      final pauses = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: minigameViewFor(
              p,
              scale: 2,
              buddy: b,
              onSolved: () => solved = true,
              onFailed: () {},
              onPause: pauses.add,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await dismissIntro(tester);
      pauses.clear(); // Pause der Erklärung zählt hier nicht
      return (solved, pauses);
    }

    for (final b in Begleiter.values) {
      testWidgets('Atmen → ${b.name} löst das Rätsel, Nebel pausiert', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        final p = SudokuPuzzle.generate(1, Random(2));
        final (_, pauses) = await pump(tester, p, b);
        final empty = p.cells.where((v) => v < 0).length;
        expect(empty, greaterThan(1));

        await tapKey(tester, 'hilfe');
        expect(pauses, [true]);
        expect(find.byKey(const ValueKey('atem-flaeche')), findsOneWidget);

        // Zu kurz: zählt nicht.
        await breathe(tester, hold: 0.8);
        expect(find.text('Etwas länger einatmen!'), findsOneWidget);

        await breathe(tester);
        await breathe(tester);
        await tester.pump(const Duration(milliseconds: 1000));
        expect(find.byKey(const ValueKey('atem-flaeche')), findsNothing);
        expect(
          p.cells.where((v) => v < 0).length,
          empty,
          reason: 'erst nach der Animation',
        );

        await tester.pump(const Duration(milliseconds: 1800));
        expect(p.mitHilfe, isTrue);
        expect(p.cells.where((v) => v < 0).length, 0);
        expect(p.solved, isTrue);
        // Atem-Pause endet, dann steht die Uhr wieder, weil das Rätsel
        // gelöst ist (RN1-03).
        expect(pauses, [true, false, true]);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      'Spieluhr: Hilfe gesperrt während sie vorspielt, danach löst die Hilfe das Rätsel',
      (tester) async {
        addTearDown(tester.view.reset);
        final p = SpieluhrPuzzle.generate(0, Random(1));
        await pump(tester, p, Begleiter.baeri);
        await tapKey(tester, 'hilfe');
        expect(find.byKey(const ValueKey('atem-flaeche')), findsNothing);
        await tester.pump(const Duration(seconds: 3));
        await tapKey(tester, 'hilfe');
        await breathe(tester);
        await breathe(tester);
        await settle(tester, 3);
        expect(p.solved, isTrue, reason: 'Hilfe spielt die ganze Melodie');
        expect(p.mistakes, 0);
      },
    );
  });

  group('Im Spiel', () {
    Future<DreamfallGame> start(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 8,
          setup: PlayerSetup(
            name: 'Mira',
            albtraumName: 'Puschel',
            begleiter: Begleiter.baeri,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      return tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
    }

    testWidgets('Atem-Pause: einmal pro Level, Nebel steht solange', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      final game = await start(tester);
      final s = game.session;
      s.steer(
        Direction.values.firstWhere(
          (d) => s.plan.maze.isOpen(s.plan.maze.start, d),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final before = s.fog.elapsed;

      await tapKey(tester, 'atem-pause');
      expect(s.paused, isTrue);
      for (var i = 0; i < 3; i++) {
        await breathe(tester);
      }
      expect(s.fog.elapsed, closeTo(before, 0.05), reason: 'Nebel stand still');
      await tester.pump(const Duration(seconds: 1));
      expect(s.paused, isFalse);
      expect(find.byKey(const ValueKey('atem-flaeche')), findsNothing);

      await tapKey(tester, 'atem-pause');
      expect(s.paused, isFalse, reason: 'nur einmal pro Level');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Mut-Sterne: ohne Hilfe 2, mit Hilfe 1', (tester) async {
      addTearDown(tester.view.reset);
      final game = await start(tester);
      for (var crystal = 0; crystal < 2; crystal++) {
        for (var f = 0; f < 6000 && game.currentPuzzle == null; f++) {
          final s = game.session;
          if (!s.mover.isMoving) {
            final target = s.plan.crystals
                .where((c) => !s.solved.contains(c))
                .first;
            final path = s.plan.maze.shortestPath(s.mover.cell, target);
            if (path.length > 1) game.steer(Maze.directionTo(path[0], path[1]));
          }
          await tester.pump(const Duration(milliseconds: 16));
        }
        final p = game.currentPuzzle!;
        await dismissIntro(tester);
        if (crystal == 1) {
          // Die Spieluhr spielt erst vor, solange ist die Hilfe gesperrt.
          // Welche Spiele dran sind, hängt vom Mischplan ab.
          if (p.type == MinigameType.spieluhr) {
            await tester.pump(const Duration(seconds: 8));
          }
          await tapKey(tester, 'hilfe');
          await breathe(tester);
          await breathe(tester);
          await settle(tester, 3);
          expect(p.mitHilfe, isTrue);
          expect(p.solved, isTrue);
        }
        if (!p.solved) await solveByTapping(tester, p);
        // Welche Spiele dran sind, hängt vom Mischplan ab: Nach der Hilfe
        // zeigen Schattenbilder (mit Wölkchen bis 2,9 s) und Spiegelbild
        // (Felder plus 1 s) die Lösung noch eine Weile, ehe das Rätsel
        // schließt und zählt: bis zum Schließen warten (höchstens 40 s).
        for (var k = 0; k < 40 && game.currentPuzzle != null; k++) {
          await tester.pump(const Duration(seconds: 1));
        }
      }
      expect(game.mutSterneLevel, 3);
      expect(tester.takeException(), isNull);
    });
  });
}
