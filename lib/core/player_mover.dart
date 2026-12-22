import 'dart:math';

import 'package:dreamfall/maze/maze.dart';

/// Bewegung der Figur von Zelle zu Zelle.
///
/// Kinderfreundlich: Ein Wisch reicht. Die Figur läuft Gängen samt Kurven
/// selbst nach und bleibt erst an Kreuzungen, Sackgassen oder [stopAt]-Zellen
/// stehen. Ein Wisch während des Laufens wird an der nächsten passenden
/// Abzweigung ausgeführt, ein Wisch in Gegenrichtung dreht sofort um.
class PlayerMover {
  PlayerMover(
    this.maze,
    Cell start, {
    this.speed = 4.0,
    this.passable,
    this.besetzt,
    this.onBesetzt,
  }) : cell = start;

  final Maze maze;

  /// Optionale Begehbarkeit (Stufe 3: das geschlossene Tor ist wie eine
  /// Wand). Ohne Angabe gilt [Maze.isOpen].
  final bool Function(Cell, Direction)? passable;

  /// Sitzt nebenan jemand im Weg? Dorthin läuft die Figur nicht. Anders als
  /// bei [passable] bleibt es für sie ein Ausgang: Eine Kreuzung ist weiter
  /// eine Kreuzung, an der sie anhält.
  final bool Function(Cell, Direction)? besetzt;

  /// Ein Wisch, sofort oder vorgemerkt, zeigt auf eine besetzte Zelle.
  final void Function(Cell, Direction)? onBesetzt;

  bool _ausgang(Cell c, Direction d) =>
      maze.isOpen(c, d) && (passable?.call(c, d) ?? true);

  bool _besetzt(Cell c, Direction d) =>
      _ausgang(c, d) && (besetzt?.call(c, d) ?? false);

  bool _offen(Cell c, Direction d) => _ausgang(c, d) && !_besetzt(c, d);

  /// Zellen pro Sekunde.
  final double speed;

  /// Letzte Zelle, die die Figur ganz erreicht hat.
  Cell cell;
  Direction? moving;
  double progress = 0;
  Direction? queued;

  /// Letzter Wisch, seit die Figur läuft, auch einer in Laufrichtung. Der ist
  /// nie vorgemerkt und zählt nur für eine besetzte Zelle geradeaus.
  Direction? _zuletzt;

  bool get isMoving => moving != null;

  double get x => cell.x + (moving?.dx ?? 0) * progress;
  double get y => cell.y + (moving?.dy ?? 0) * progress;

  void steer(Direction d) {
    final current = moving;
    _zuletzt = null;
    if (current == null) {
      if (_offen(cell, d)) {
        moving = d;
        progress = 0;
      } else if (_besetzt(cell, d)) {
        onBesetzt?.call(cell, d);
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
    _zuletzt = d;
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
        .where((d) => d != came.opposite && _ausgang(cell, d))
        .toList();
    if (exits.length == 1 && !_besetzt(cell, exits.first)) return exits.first;
    queued = null;
    final z = _zuletzt;
    if (z != null && _besetzt(cell, z)) onBesetzt?.call(cell, z);
    return null;
  }
}
