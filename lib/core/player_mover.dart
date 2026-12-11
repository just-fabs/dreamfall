import 'dart:math';

import 'package:dreamfall/maze/maze.dart';

/// Bewegung der Figur von Zelle zu Zelle.
///
/// Kinderfreundlich: Ein Wisch reicht. Die Figur läuft Gängen samt Kurven
/// selbst nach und bleibt erst an Kreuzungen, Sackgassen oder [stopAt]-Zellen
/// stehen. Ein Wisch während des Laufens wird an der nächsten passenden
/// Abzweigung ausgeführt, ein Wisch in Gegenrichtung dreht sofort um.
class PlayerMover {
  PlayerMover(this.maze, Cell start, {this.speed = 4.0, this.passable})
    : cell = start;

  final Maze maze;

  /// Optionale Begehbarkeit (Stufe 3: das geschlossene Tor ist wie eine
  /// Wand). Ohne Angabe gilt [Maze.isOpen].
  final bool Function(Cell, Direction)? passable;

  bool _offen(Cell c, Direction d) =>
      maze.isOpen(c, d) && (passable?.call(c, d) ?? true);

  /// Zellen pro Sekunde.
  final double speed;

  /// Letzte Zelle, die die Figur ganz erreicht hat.
  Cell cell;
  Direction? moving;
  double progress = 0;
  Direction? queued;

  bool get isMoving => moving != null;

  double get x => cell.x + (moving?.dx ?? 0) * progress;
  double get y => cell.y + (moving?.dy ?? 0) * progress;

  void steer(Direction d) {
    final current = moving;
    if (current == null) {
      if (_offen(cell, d)) {
        moving = d;
        progress = 0;
      }
      return;
    }
    if (d == current.opposite) {
      cell = maze.neighbor(cell, current);
      progress = 1 - progress;
      moving = d;
      queued = null;
      return;
    }
    if (d != current) queued = d;
  }

  /// Bewegt die Figur um [dt] Sekunden. Gibt die dabei erreichten Zellen
  /// zurück. An Zellen, für die [stopAt] true liefert, bleibt sie stehen.
  List<Cell> update(double dt, {bool Function(Cell)? stopAt}) {
    final arrived = <Cell>[];
    var budget = dt * speed;
    while (moving != null && budget > 0) {
      final step = min(budget, 1 - progress);
      progress += step;
      budget -= step;
      if (progress >= 1 - 1e-9) {
        final came = moving!;
        cell = maze.neighbor(cell, came);
        progress = 0;
        arrived.add(cell);
        moving = _nextDirection(came, stop: stopAt?.call(cell) ?? false);
      }
    }
    return arrived;
  }

  Direction? _nextDirection(Direction came, {required bool stop}) {
    final q = queued;
    if (stop) {
      queued = null;
      return null;
    }
    if (q != null && _offen(cell, q)) {
      queued = null;
      return q;
    }
    final exits = Direction.values
        .where((d) => d != came.opposite && _offen(cell, d))
        .toList();
    if (exits.length == 1) return exits.first;
    queued = null;
    return null;
  }
}
