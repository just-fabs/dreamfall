import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/descriptions.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

void main() {
  late SilentAudio audio;
  setUp(() => Sfx.out = audio = SilentAudio());

  test('Erklärungen: für alle Spiele und Stufen, höchstens 4 kurze Zeilen', () {
    for (final t in MinigameType.values) {
      for (var s = 0; s < 3; s++) {
        final lines = minigameIntro(t, s).split('\n');
        expect(lines.length, inInclusiveRange(2, 4), reason: '$t');
        for (final l in lines) {
          expect(l.length, lessThanOrEqualTo(20), reason: '$t: „$l“ (ux-spec 2.4, Review R1-05)');
        }
      }
    }
    expect(minigameIntro(MinigameType.codeKnacker, 1), contains('Schwarz'));
    expect(minigameIntro(MinigameType.codeKnacker, 1), contains('Weiß'));
  });

  testWidgets('Spieluhr spielt erst nach „Los!“ vor', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final p = SpieluhrPuzzle.generate(0, Random(1));
    final pauses = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: minigameViewFor(
            p,
            scale: 2,
            onSolved: () {},
            onFailed: () {},
            onPause: pauses.add,
          ),
        ),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Hör gut zu. Schau,'), findsOneWidget);
    expect(audio.played.where((s) => s.name.startsWith('note')), isEmpty);
    expect(pauses, [true]);
    await dismissIntro(tester);
    expect(pauses, [true, false]);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(audio.played, contains(Sfx.note(p.sequence[0])));
  });

  testWidgets(
    'Im Spiel: Nebel steht während der Erklärung, Sounds in Reihenfolge',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 31,
          setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
      expect(audio.current, Music.wiese);

      var checkedPause = false;
      for (
        var frame = 0;
        frame < 20000 && game.session.status == LevelStatus.playing;
        frame++
      ) {
        final s = game.session;
        final p = game.currentPuzzle;
        if (p != null) {
          if (!checkedPause) {
            await tester.pump(const Duration(milliseconds: 50));
            final before = s.fog.elapsed;
            for (var i = 0; i < 40; i++) {
              await tester.pump(const Duration(milliseconds: 50));
            }
            expect(s.paused, isTrue, reason: 'Erklärung pausiert');
            expect(s.fog.elapsed, closeTo(before, 1e-9));
            checkedPause = true;
          }
          await solveByTapping(tester, p);
          // RN1-03: Ab dem Lösen steht die Uhr, bis das Rätsel schließt.
          expect(s.paused, isTrue, reason: 'gelöst: Uhr steht');
          await tester.pump(const Duration(milliseconds: 1000));
          continue;
        }
        if (!s.mover.isMoving) {
          final target =
              s.plan.crystals.where((c) => !s.solved.contains(c)).firstOrNull ??
              s.plan.maze.exit;
          final path = s.plan.maze.shortestPath(s.mover.cell, target);
          if (path.length > 1) game.steer(Maze.directionTo(path[0], path[1]));
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.session.status, LevelStatus.won);
      final order = [
        Sound.grummelGluckser,
        Sound.crystal,
        Sound.open,
        Sound.start,
        Sound.solved,
        Sound.light,
        Sound.door,
        Sound.win,
      ];
      var i = 0;
      for (final s in audio.played) {
        if (i < order.length && s == order[i]) i++;
      }
      expect(
        i,
        order.length,
        reason: 'gespielt: ${audio.played.map((s) => s.name).join(', ')}',
      );
    },
  );
}
