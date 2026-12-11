import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/fog.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/player_mover.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

const dt = 1 / 60;

/// Spielt ein Level wie ein Kind, das den kürzesten Weg kennt: läuft mit
/// Nenngeschwindigkeit, braucht an jedem Kristall [puzzleSeconds].
LevelStatus autopilot(LevelSession s, {double? puzzleSeconds}) {
  var puzzleTimer = 0.0;
  for (var frame = 0; frame < 60 * 60 * 10; frame++) {
    if (s.status != LevelStatus.playing) return s.status;
    if (s.activePuzzle != null) {
      puzzleTimer += dt;
      final k = s.plan.crystals.indexOf(s.activePuzzle!);
      if (puzzleTimer >= (puzzleSeconds ?? s.plan.puzzleSeconds[k])) {
        puzzleTimer = 0;
        s.solvePuzzle();
      }
    } else if (!s.mover.isMoving) {
      final target =
          s.plan.crystals.where((c) => !s.solved.contains(c)).firstOrNull ??
          s.plan.maze.exit;
      final path = s.plan.maze.shortestPath(s.mover.cell, target);
      if (path.length > 1) s.steer(Maze.directionTo(path[0], path[1]));
    }
    s.update(dt);
  }
  return s.status;
}

void main() {
  group('Fog', () {
    test(
      'startet unter Reihe 0 und erreicht nach dem Zeitlimit die oberste',
      () {
        final fog = Fog(timeLimit: 30, height: 10);
        expect(fog.edge, -1);
        expect(fog.covers(0), isFalse);
        fog.update(30);
        expect(fog.edge, closeTo(9, 1e-9));
        expect(fog.covers(9), isTrue);
        expect(fog.remainingSeconds, 0);
      },
    );

    test('Lichtstoß schiebt zurück, aber nie unter den Start', () {
      final fog = Fog(timeLimit: 30, height: 10)..update(5);
      fog.pushBack(3);
      expect(fog.elapsed, closeTo(2, 1e-9));
      fog.pushBack(10);
      expect(fog.elapsed, 0);
    });
  });

  group('PlayerMover', () {
    test('läuft Gängen bis zur Kreuzung oder Sackgasse nach', () {
      final maze = Maze.generate(width: 6, height: 10, seed: 3);
      final mover = PlayerMover(maze, maze.start);
      final first = Direction.values.firstWhere(
        (d) => maze.isOpen(maze.start, d),
      );
      mover.steer(first);
      mover.update(100);
      expect(mover.isMoving, isFalse);
      final c = mover.cell;
      final openings = Direction.values.where((d) => maze.isOpen(c, d));
      expect(
        openings.length,
        isNot(2),
        reason: 'stoppt nur an Kreuzung oder Sackgasse',
      );
    });

    test('ignoriert Richtung in eine Wand', () {
      final maze = Maze.generate(width: 6, height: 10, seed: 1);
      final mover = PlayerMover(maze, maze.start);
      final blocked = Direction.values.firstWhere(
        (d) => !maze.isOpen(maze.start, d),
      );
      mover.steer(blocked);
      expect(mover.isMoving, isFalse);
    });

    test('Gegenrichtung dreht sofort um, Position bleibt gleich', () {
      // Der Start soll nur einen Gang haben (sonst läuft die Figur nach dem
      // Umdrehen durch den Start weiter); mit Abzweigen am Start nicht
      // mehr für jeden Seed der Fall.
      var seed = 5;
      late Maze maze;
      var gefunden = false;
      for (; seed < 1000; seed++) {
        maze = Maze.generate(width: 6, height: 10, seed: seed);
        final offen = Direction.values.where((d) => maze.isOpen(maze.start, d));
        if (offen.length == 1) {
          gefunden = true;
          break;
        }
      }
      if (!gefunden) fail('kein Seed < 1000 mit nur einem Gang am Start');
      final mover = PlayerMover(maze, maze.start);
      final d = Direction.values.firstWhere((d) => maze.isOpen(maze.start, d));
      mover.steer(d);
      mover.update(0.1);
      final (x, y) = (mover.x, mover.y);
      mover.steer(d.opposite);
      expect(mover.x, closeTo(x, 1e-9));
      expect(mover.y, closeTo(y, 1e-9));
      mover.update(10);
      expect(mover.cell, maze.start);
    });
  });

  group('LevelPlan', () {
    test('Kristalle sind verschieden, nicht Start oder Ausgang', () {
      for (var seed = 0; seed < 100; seed++) {
        final plan = LevelPlan.generate(level: 1, seed: seed);
        expect(plan.crystals.toSet().length, 2);
        expect(plan.crystals, isNot(contains(plan.maze.start)));
        expect(plan.crystals, isNot(contains(plan.maze.exit)));
      }
    });

    test('Kuscheltier > Abenteuer > spooky beim Zeitlimit (F28)', () {
      double t(Gruselstufe g) =>
          LevelPlan.generate(level: 4, seed: 9, gruselstufe: g).timeLimit;
      expect(t(Gruselstufe.kuscheltier), greaterThan(t(Gruselstufe.abenteuer)));
      expect(t(Gruselstufe.abenteuer), greaterThan(t(Gruselstufe.spooky)));
    });

    test('Labyrinth wächst mit dem Level', () {
      final l1 = LevelPlan.generate(level: 1, seed: 1);
      final l16 = LevelPlan.generate(level: 16, seed: 1);
      expect(l16.maze.height, greaterThan(l1.maze.height));
    });
  });

  group('LevelSession (Kernschleife)', () {
    const balancing = Balancing();

    test(
      'jedes Level ist mit Nenngeschwindigkeit und Rätselzeit schaffbar',
      () {
        for (final stufe in Gruselstufe.values) {
          for (var level = 1; level <= 16; level++) {
            for (var seed = 0; seed < 15; seed++) {
              final plan = LevelPlan.generate(
                level: level,
                seed: seed,
                gruselstufe: stufe,
              );
              // Rätselzeit je Kristall = eingeplante Mindestzeit des Typs.
              final status = autopilot(LevelSession(plan));
              expect(
                status,
                LevelStatus.won,
                reason: 'Level $level, Seed $seed, $stufe',
              );
            }
          }
        }
      },
    );

    test('Nebel wartet bis zum ersten Wisch (F27)', () {
      final plan = LevelPlan.generate(level: 1, seed: 2);
      final s = LevelSession(plan);
      s.update(600);
      expect(s.status, LevelStatus.playing);
      expect(s.fog.elapsed, 0);
      expect(s.started, isFalse);

      // Wisch in eine Wand startet nichts.
      final wall = Direction.values.firstWhere(
        (d) => !plan.maze.isOpen(plan.maze.start, d),
      );
      s.steer(wall);
      expect(s.started, isFalse);

      final open = Direction.values.firstWhere(
        (d) => plan.maze.isOpen(plan.maze.start, d),
      );
      s.steer(open);
      expect(s.started, isTrue);
      s.update(1);
      expect(s.fog.elapsed, closeTo(1, 1e-9));
    });

    test('wer nach dem Loslaufen stehen bleibt, wird harmlos eingeholt', () {
      final plan = LevelPlan.generate(level: 1, seed: 2);
      final s = LevelSession(plan);
      s.steer(
        Direction.values.firstWhere(
          (d) => plan.maze.isOpen(plan.maze.start, d),
        ),
      );
      for (var i = 0; i < 60 * 600 && s.status == LevelStatus.playing; i++) {
        s.update(dt);
      }
      expect(s.status, LevelStatus.caught);
    });

    test('Tür bleibt zu, bis alle Rätsel gelöst sind', () {
      final plan = LevelPlan.generate(level: 1, seed: 4);
      final s = LevelSession(plan);
      expect(s.doorOpen, isFalse);
      s.activePuzzle = plan.crystals[0];
      s.solvePuzzle();
      expect(s.doorOpen, isFalse);
      s.activePuzzle = plan.crystals[1];
      s.solvePuzzle();
      expect(s.doorOpen, isTrue);
    });

    test('während eines Rätsels läuft der Nebel weiter, die Figur nicht', () {
      final plan = LevelPlan.generate(level: 1, seed: 6);
      final s = LevelSession(plan)
        ..started = true
        ..activePuzzle = plan.crystals.first;
      s.steer(Direction.up);
      s.update(1);
      expect(s.mover.isMoving, isFalse);
      expect(s.fog.elapsed, closeTo(1, 1e-9));
    });

    test('Lösen schiebt den Nebel zurück', () {
      final plan = LevelPlan.generate(level: 1, seed: 6);
      final s = LevelSession(plan)
        ..started = true
        ..activePuzzle = plan.crystals.first;
      s.update(10);
      s.solvePuzzle();
      expect(
        s.fog.elapsed,
        closeTo(10 - balancing.flashlightPushSeconds, 1e-9),
      );
    });
  });
}
