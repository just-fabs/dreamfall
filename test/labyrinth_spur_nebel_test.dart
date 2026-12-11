import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/glitzerspur.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

/// LS-02 (L2-06): Was einmal ganz unter dem Nebel lag, hat keine Spur mehr,
/// auch nicht nach einem Lichtstoß.

const _dt = 1 / 60;

/// Läuft das ganze Labyrinth ab (Tiefensuche), Nebel eingefroren, Rätsel
/// sofort gelöst. Endet am Start.
void _ablaufen(LevelSession session, GlitzerSpur spur) {
  final maze = session.plan.maze;
  final gesehen = <Cell>{maze.start};
  final reihenfolge = <Cell>[];
  void tiefe(Cell c) {
    reihenfolge.add(c);
    for (final d in Direction.values) {
      if (!maze.isOpen(c, d)) continue;
      final n = maze.neighbor(c, d);
      if (gesehen.add(n)) {
        tiefe(n);
        reihenfolge.add(c);
      }
    }
  }

  tiefe(maze.start);
  for (final ziel in reihenfolge) {
    var schutz = 0;
    while (session.mover.cell != ziel && schutz++ < 5000) {
      if (session.activePuzzle != null) session.solvePuzzle();
      // Die Tür zählt hier nicht: weiter ablaufen, auch nach dem Ausgang.
      session.status = LevelStatus.playing;
      if (!session.mover.isMoving) {
        final weg = maze.shortestPath(session.mover.cell, ziel);
        session.steer(Maze.directionTo(weg[0], weg[1]));
      }
      session.fog.elapsed = 0;
      session.update(_dt);
      spur.update(_dt);
    }
  }
}

Set<(int, int)> _sichtbar(GlitzerSpur s) => {
  for (final k in s.sichtbar) (k.x, k.y),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final level in [3, 8, 14]) {
    test('Level $level: nach dem Lichtstoß taucht kein Korn wieder auf', () {
      var verdeckt = 0;
      var wiederda = 0;
      for (var s = 0; s < 4; s++) {
        final plan = LevelPlan.generate(level: level, seed: s * 15485863 + 3);
        final session = LevelSession(plan);
        final layout = WorldLayout(plan.maze);
        final spur = GlitzerSpur(session, layout);
        _ablaufen(session, spur);
        // Figur oben beim Ausgang, damit der Nebel sie nicht einholt.
        session.mover
          ..cell = plan.maze.exit
          ..moving = null;
        session.started = true;
        // Der Nebel steigt Stück für Stück, nach jedem Stück ein Lichtstoß.
        // Verdeckt = ganz unter der Nebelkante (wie sie gezeichnet wird).
        final verdecktSeit = <(int, int)>{};
        for (final kante in [0.2, 0.9, 1.2, 1.5, 2.4, 3.3]) {
          session.fog.elapsed = (kante + 1) * plan.timeLimit / plan.maze.height;
          final nebelOben = layout.cellCenter(0, session.fog.edge).dy + 4;
          for (final k in _sichtbar(spur)) {
            if (k.$2 >= nebelOben) verdecktSeit.add(k);
          }
          session.update(0);
          spur.update(_dt);
          verdeckt += verdecktSeit.length;
          session.fog.pushBack(session.balancing.flashlightPushSeconds * 5);
          for (var i = 0; i < 3; i++) {
            session.update(0);
            spur.update(_dt);
          }
          wiederda += _sichtbar(spur).intersection(verdecktSeit).length;
        }
      }
      expect(verdeckt, greaterThan(0), reason: 'der Nebel hat Körner verdeckt');
      expect(wiederda, 0);
    });
  }
}
