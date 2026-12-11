import 'dart:collection';
import 'dart:math';

/// Eine Zelle im Labyrinth. [x] läuft nach rechts, [y] nach oben
/// (Level wird von unten nach oben durchquert, Start ist y = 0).
class Cell {
  const Cell(this.x, this.y);

  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is Cell && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Cell($x, $y)';
}

enum Direction {
  up(0, 1),
  down(0, -1),
  left(-1, 0),
  right(1, 0);

  const Direction(this.dx, this.dy);

  final int dx;
  final int dy;

  Direction get opposite => switch (this) {
    Direction.up => Direction.down,
    Direction.down => Direction.up,
    Direction.left => Direction.right,
    Direction.right => Direction.left,
  };
}

/// Rechteckiges Labyrinth mit Durchgängen zwischen Zellen.
class Maze {
  Maze._(this.width, this.height)
    : _open = List.generate(width * height, (_) => <Direction>{});

  final int width;
  final int height;
  final List<Set<Direction>> _open;

  /// Start: untere Mitte. Ziel (Ausgangstür): obere Reihe.
  Cell get start => Cell(width ~/ 2, 0);
  Cell exit = const Cell(0, 0);

  /// Tor-Reihe (Stufe 3): die Grenze zwischen den Zellreihen [torReihe] und
  /// `torReihe + 1`. Über sie führt genau eine senkrechte Verbindung, die
  /// zwischen [torUnten] und [torOben]. Ohne Tor-Reihe: `null`.
  int? torReihe;
  Cell? torUnten;
  Cell? torOben;

  /// Darf von [c] aus nach [d] gegraben werden? Der Nachbar liegt im
  /// Labyrinth, und die Grenze der Tor-Reihe wird nicht überquert (die eine
  /// Tor-Verbindung liegt schon im Hauptweg).
  bool _darf(Cell c, Direction d) {
    final n = neighbor(c, d);
    if (!contains(n)) return false;
    final g = torReihe;
    return g == null || d.dy == 0 || min(c.y, n.y) != g;
  }

  int _index(Cell c) => c.y * width + c.x;

  bool contains(Cell c) => c.x >= 0 && c.y >= 0 && c.x < width && c.y < height;

  /// Ist von [c] aus ein Durchgang in Richtung [d] offen?
  bool isOpen(Cell c, Direction d) => _open[_index(c)].contains(d);

  Cell neighbor(Cell c, Direction d) => Cell(c.x + d.dx, c.y + d.dy);

  void _carve(Cell from, Direction d) {
    final to = neighbor(from, d);
    _open[_index(from)].add(d);
    _open[_index(to)].add(d.opposite);
  }

  /// Höchstens so viele Felder darf eine Sackgasse vom direkten Weg
  /// Start → Ausgang entfernt sein. Bei 5 Feldern Breite 4, sonst 3.
  static int maxAbseitsFor(int width) => width >= 5 ? 4 : 3;

  /// Wahrscheinlichkeit, dass ein weiterer Abzweig an einem vorhandenen
  /// Abzweig (statt am Hauptweg) ansetzt: weniger Kreuzungen auf dem Weg.
  static const _abzweigAmAbzweig = 0.65;

  /// Wahrscheinlichkeit, dass ein Abzweig nach einer Sackgasse am Ast davor
  /// noch einmal abzweigt.
  static const _zurueckAnteil = 0.45;

  /// Wahrscheinlichkeit je Feld (ab Tiefe 2), dass ein Abzweig endet.
  static const _endeAnteil = 0.12;

  /// Anzahl Durchgänge im ganzen Labyrinth.
  int get passageCount {
    var n = 0;
    for (final o in _open) {
      n += o.length;
    }
    return n ~/ 2;
  }

  /// Erzeugt ein Labyrinth: zuerst ein gewundener Hauptweg von unten nach
  /// oben (waagrechte Strecken über mehrere Felder, Seite wechselnd), dann
  /// werden die übrigen Zellen als wenige, kurze, teils abknickende Abzweige
  /// angehängt. Es gibt keine Rundwege: genau „Zellen − 1“ Durchgänge.
  /// Gleicher [seed] ergibt immer dasselbe Labyrinth.
  ///
  /// Mit [torReihe] `g` (2 ≤ g ≤ Höhe − 4) hat das Labyrinth zwei Räume: Der
  /// Hauptweg läuft nie abwärts und überquert die Grenze zwischen den Reihen
  /// g und g + 1 darum genau einmal; Abzweige überqueren sie nicht.
  factory Maze.generate({
    required int width,
    required int height,
    int? seed,
    int? torReihe,
  }) {
    if (width < 2 || height < 2) {
      throw ArgumentError('Labyrinth muss mindestens 2x2 groß sein.');
    }
    if (torReihe != null && (torReihe < 2 || torReihe > height - 4)) {
      throw ArgumentError('Tor-Reihe $torReihe passt nicht in Höhe $height.');
    }
    final maze = Maze._(width, height)..torReihe = torReihe;
    final rng = Random(seed);
    final path = maze._windingPath(rng);
    maze.exit = path.last;
    if (torReihe != null) {
      for (var i = 1; i < path.length; i++) {
        if (path[i - 1].y == torReihe && path[i].y == torReihe + 1) {
          maze.torUnten = path[i - 1];
          maze.torOben = path[i];
        }
      }
    }

    final depth = List<int>.filled(width * height, -1);
    for (var i = 0; i < path.length; i++) {
      depth[maze._index(path[i])] = 0;
      if (i > 0) maze._carve(path[i - 1], directionTo(path[i - 1], path[i]));
    }
    maze._growBranches(rng, depth);
    maze._attachRest(depth);
    return maze;
  }

  /// Hauptweg Start → Ausgang (oberste Reihe): in jeder Reihe meist eine
  /// waagrechte Strecke von mindestens 2 Feldern, dann 1 oder 2 Reihen hoch.
  /// Der Weg führt nie abwärts und läuft nie zweimal hintereinander gerade.
  List<Cell> _windingPath(Random rng) {
    final path = <Cell>[start];
    var x = start.x;
    var y = 0;
    var lastDir = 0;
    var lastRun = 1;
    final pUp2 = width <= 3 ? 0.5 : (width == 4 ? 0.55 : 0.45);
    while (true) {
      final ziele = <int>[];
      final gewicht = <double>[];
      for (var tx = 0; tx < width; tx++) {
        final run = (tx - x).abs();
        if (run < (width <= 3 ? 1 : 2)) continue;
        final dir = tx > x ? 1 : -1;
        ziele.add(tx);
        // Lange Strecken und ein Seitenwechsel sind wahrscheinlicher.
        gewicht.add(run * run * (dir == -lastDir ? 2.0 : 1.0));
      }
      final bleiben = lastRun == 0 || ziele.isEmpty || rng.nextDouble() >= 0.1;
      if (bleiben && ziele.isNotEmpty) {
        var r = rng.nextDouble() * gewicht.reduce((a, b) => a + b);
        var k = 0;
        while (k < ziele.length - 1 && r >= gewicht[k]) {
          r -= gewicht[k];
          k++;
        }
        final tx = ziele[k];
        lastDir = tx > x ? 1 : -1;
        lastRun = (tx - x).abs();
        while (x != tx) {
          x += lastDir;
          path.add(Cell(x, y));
        }
      } else {
        lastRun = 0;
      }
      final up = (y + 2 <= height - 1 && rng.nextDouble() < pUp2) ? 2 : 1;
      for (var i = 0; i < up; i++) {
        y++;
        path.add(Cell(x, y));
      }
      if (y >= height - 1) return path;
    }
  }

  int _freeDegree(Cell c, List<int> depth) {
    var n = 0;
    for (final d in Direction.values) {
      final m = neighbor(c, d);
      if (_darf(c, d) && depth[_index(m)] < 0) n++;
    }
    return n;
  }

  /// Hängt die Zellen neben dem Hauptweg als Abzweige an: ein Abzweig wird am
  /// Stück gewachsen (meist ein Gang, selten mit Gabel) und endet nach
  /// [maxAbseitsFor] Feldern. Startpunkt ist am liebsten ein Ende einer
  /// freien Fläche, damit Nischen gleich mitgenommen werden.
  void _growBranches(Random rng, List<int> depth) {
    final cap = maxAbseitsFor(width);
    while (true) {
      final starts = <(Cell, Direction)>[];
      final forks = <(Cell, Direction)>[];
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final c = Cell(x, y);
          final dc = depth[_index(c)];
          if (dc < 0 || dc >= cap) continue;
          for (final d in Direction.values) {
            final n = neighbor(c, d);
            if (!_darf(c, d) || depth[_index(n)] >= 0) continue;
            (dc == 0 ? starts : forks).add((c, d));
          }
        }
      }
      if (starts.isEmpty && forks.isEmpty) return;
      final fork =
          forks.isNotEmpty &&
          (starts.isEmpty || rng.nextDouble() < _abzweigAmAbzweig);
      final pool = fork ? forks : starts;
      // Bevorzugt Enden freier Flächen und Wegzellen, die schon eine
      // Kreuzung sind.
      (Cell, Direction)? best;
      var bestScore = 1 << 30;
      for (final (c, d) in pool) {
        final n = neighbor(c, d);
        final kreuzung = _open[_index(c)].length >= 3 ? 0 : 3;
        final score = _freeDegree(n, depth) * 4 + kreuzung + rng.nextInt(4);
        if (score < bestScore) {
          bestScore = score;
          best = (c, d);
        }
      }
      final (c, d) = best!;
      _carve(c, d);
      final first = neighbor(c, d);
      depth[_index(first)] = depth[_index(c)] + 1;
      _growOneBranch(rng, depth, first, cap);
    }
  }

  void _growOneBranch(Random rng, List<int> depth, Cell first, int cap) {
    final stack = <Cell>[first];
    while (stack.isNotEmpty) {
      final c = stack.last;
      final dc = depth[_index(c)];
      final options = dc >= cap
          ? <Direction>[]
          : Direction.values.where((d) {
              return _darf(c, d) && depth[_index(neighbor(c, d))] < 0;
            }).toList();
      if (options.isEmpty) {
        stack.removeLast();
        if (rng.nextDouble() >= _zurueckAnteil) return;
        continue;
      }
      if (dc >= 2 && rng.nextDouble() < _endeAnteil) return;
      Direction d;
      if (rng.nextDouble() < 0.7) {
        // Warnsdorff: zum Nachbarn mit den wenigsten freien Nachbarn, so
        // werden enge Nischen mitgenommen.
        options.shuffle(rng);
        d = options.reduce(
          (a, b) =>
              _freeDegree(neighbor(c, a), depth) <=
                  _freeDegree(neighbor(c, b), depth)
              ? a
              : b,
        );
      } else {
        d = options[rng.nextInt(options.length)];
      }
      _carve(c, d);
      final n = neighbor(c, d);
      depth[_index(n)] = dc + 1;
      stack.add(n);
    }
  }

  /// Zellen, die nur an zu tiefen Gängen liegen (Nischen): an den flachsten
  /// Nachbarn hängen; sie hängen damit evtl. tiefer als [maxAbseitsFor].
  void _attachRest(List<int> depth) {
    for (;;) {
      Cell? bestCell;
      Direction? bestDir;
      var bestDepth = 1 << 30;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final u = Cell(x, y);
          if (depth[_index(u)] >= 0) continue;
          for (final d in Direction.values) {
            final n = neighbor(u, d);
            if (!_darf(u, d) || depth[_index(n)] < 0) continue;
            if (depth[_index(n)] < bestDepth) {
              bestDepth = depth[_index(n)];
              bestCell = u;
              bestDir = d;
            }
          }
        }
      }
      if (bestCell == null) return;
      _carve(bestCell, bestDir!);
      depth[_index(bestCell)] = bestDepth + 1;
    }
  }

  /// Abstand jeder Zelle zum kürzesten Weg Start → Ausgang.
  Map<Cell, int> distancesFromMainPath() {
    final path = shortestPath(start, exit);
    final dist = <Cell, int>{for (final c in path) c: 0};
    final queue = Queue<Cell>()..addAll(path);
    while (queue.isNotEmpty) {
      final c = queue.removeFirst();
      for (final d in Direction.values) {
        if (!isOpen(c, d)) continue;
        final n = neighbor(c, d);
        if (dist.containsKey(n)) continue;
        dist[n] = dist[c]! + 1;
        queue.add(n);
      }
    }
    return dist;
  }

  /// Kürzeste Schrittzahl von [from] zu jeder erreichbaren Zelle (BFS).
  Map<Cell, int> distancesFrom(Cell from) {
    final dist = <Cell, int>{from: 0};
    final queue = Queue<Cell>()..add(from);
    while (queue.isNotEmpty) {
      final c = queue.removeFirst();
      for (final d in Direction.values) {
        if (!isOpen(c, d)) continue;
        final n = neighbor(c, d);
        if (dist.containsKey(n)) continue;
        dist[n] = dist[c]! + 1;
        queue.add(n);
      }
    }
    return dist;
  }

  /// Solvability-Check: Ist [to] von [from] aus erreichbar?
  bool isReachable(Cell from, Cell to) => distancesFrom(from).containsKey(to);

  /// Kürzester Weg von [from] nach [to], beide Zellen eingeschlossen.
  List<Cell> shortestPath(Cell from, Cell to) {
    final parent = <Cell, Cell?>{from: null};
    final queue = Queue<Cell>()..add(from);
    while (queue.isNotEmpty) {
      final c = queue.removeFirst();
      if (c == to) break;
      for (final d in Direction.values) {
        if (!isOpen(c, d)) continue;
        final n = neighbor(c, d);
        if (parent.containsKey(n)) continue;
        parent[n] = c;
        queue.add(n);
      }
    }
    if (!parent.containsKey(to)) {
      throw StateError('$to ist von $from aus nicht erreichbar.');
    }
    final path = <Cell>[];
    Cell? c = to;
    while (c != null) {
      path.add(c);
      c = parent[c];
    }
    return path.reversed.toList();
  }

  /// Richtung von [from] zum direkten Nachbarn [to].
  static Direction directionTo(Cell from, Cell to) => Direction.values
      .firstWhere((d) => from.x + d.dx == to.x && from.y + d.dy == to.y);
}
