import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/maze/maze.dart';

/// Hilfen für die Tests der Wege-Laternen (UX-Spec 11.3).

/// Plan mit allen Laternen, die [level] haben soll.
LevelPlan planMitLaternen(int level, int anzahl) {
  for (var seed = 1; seed < 200; seed++) {
    final p = LevelPlan.generate(level: level, seed: seed);
    if (p.laternen.length == anzahl) return p;
  }
  throw StateError('kein Plan mit $anzahl Laternen in Level $level');
}

/// Stellt die Nebelkante auf [kante] (Zellen-Einheiten).
void nebelAuf(LevelSession s, double kante) =>
    s.fog.elapsed = (kante + 1) * s.fog.timeLimit / s.fog.height;

/// Setzt die Figur still auf [c].
void stelle(LevelSession s, Cell c) => s.mover
  ..cell = c
  ..moving = null
  ..queued = null
  ..progress = 0;

/// Richtung von einem offenen Nachbarn auf die Kreuzung von [l] und dieser
/// Nachbar. Er liegt nie hinter dem Tor.
(Cell, Direction) zugang(LevelSession s, LaternenStand l) {
  final m = s.plan.maze, k = l.laterne.kreuzung;
  for (final d in [Direction.left, Direction.right, Direction.down]) {
    if (m.isOpen(k, d) &&
        !s.plan.crystals.contains(m.neighbor(k, d)) &&
        m.neighbor(k, d) != m.torOben) {
      return (m.neighbor(k, d), d.opposite);
    }
  }
  throw StateError('kein Zugang zu $k');
}

/// Lässt die Figur auf die Kreuzung von [l] laufen und stellt sie danach
/// wieder an den Ausgang, weit weg vom Nebel. Die Nebel-Uhr bleibt stehen.
void zuendeAn(LevelSession s, LaternenStand l) {
  final (von, richtung) = zugang(s, l);
  final nebel = s.fog.elapsed;
  stelle(s, von);
  s.steer(richtung);
  for (var i = 0; i < 40 && s.mover.isMoving; i++) {
    s.update(0.01);
    if (s.mover.cell == l.laterne.kreuzung) break;
  }
  s.fog.elapsed = nebel;
  stelle(s, s.plan.maze.exit);
}
