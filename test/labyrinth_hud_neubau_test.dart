// RS-03: Der Ort des Wegweisers löst nur dann einen HUD-Neubau aus, wenn sich
// die Ansage (Ziel oder Richtung) ändert.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

void main() {
  setUp(() => Sfx.out = SilentAudio());

  for (final (level, grenze) in [(5, 28), (16, 50)]) {
    testWidgets('Level $level: HUD-Meldungen beim Laufen höchstens $grenze', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        DreamfallApp(seed: 3, startLevel: level, setup: _kid),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final game = _spiel(tester);
      final s = game.session;
      s.started = true;
      var meldungen = 0;
      void zaehle() => meldungen++;
      game.hud.addListener(zaehle);
      addTearDown(() => game.hud.removeListener(zaehle));
      final ziel = s.plan.maze.exit;
      var bewegt = 0;
      for (var i = 0; i < 1200; i++) {
        s.fog.elapsed = 0; // Nebel steht, nur die Figur läuft
        if (s.activePuzzle != null) s.solvePuzzle();
        // Stufe 3: Vor dem geschlossenen Tor wird Rätsel 1 abgekürzt gelöst.
        if (s.mover.cell == s.plan.torUnten &&
            !s.torOffen &&
            s.solved.isEmpty) {
          s.activePuzzle = s.plan.crystals.first;
          s.solvePuzzle();
        }
        if (!s.mover.isMoving && s.mover.cell != ziel) {
          final w = s.plan.maze.shortestPath(s.mover.cell, ziel);
          s.steer(Maze.directionTo(w[0], w[1]));
        }
        if (s.mover.isMoving) bewegt++;
        await tester.pump(const Duration(milliseconds: 16));
      }
      // ignore: avoid_print
      print(
        'HUD Level $level: $meldungen Meldungen, $bewegt Bilder in Bewegung',
      );
      expect(bewegt, greaterThan(300), reason: 'die Figur lief wirklich');
      expect(meldungen, lessThanOrEqualTo(grenze));
    });
  }
}
