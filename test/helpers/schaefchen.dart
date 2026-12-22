import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flame/components.dart';

/// Hilfen für die Tests der Schäfchen (UX-Spec 11.2).

/// Ende, einziger Nachbar und ob der Nachbar der Abzweig ist (Tiefe 1).
({Cell nachbar, bool tiefe1}) gang(Maze m, Cell ende) {
  final n = [
    for (final d in Direction.values)
      if (m.isOpen(ende, d)) m.neighbor(ende, d),
  ].single;
  return (
    nachbar: n,
    tiefe1: Direction.values.where((d) => m.isOpen(n, d)).length >= 3,
  );
}

/// Erreicht die Figur alle Schäfchen, ohne an Kristall oder Tor zu kommen?
bool freieSchafe(LevelPlan p, int anzahl) =>
    p.schaefchen.length == anzahl &&
    p.schaefchen.every((c) {
      final weg = p.maze.shortestPath(p.maze.start, c);
      return !weg.any(p.crystals.contains) && !weg.contains(p.maze.torOben);
    });

/// Pläne von [level] mit [anzahl] frei erreichbaren Schäfchen.
Iterable<LevelPlan> plaene(int level, int anzahl) sync* {
  for (var seed = 1; seed < 400; seed++) {
    final p = LevelPlan.generate(level: level, seed: seed);
    if (freieSchafe(p, anzahl)) yield p;
  }
}

Direction richtung(Cell a, Cell b) =>
    Direction.values.firstWhere((d) => d.dx == b.x - a.x && d.dy == b.y - a.y);

/// Nächster Wisch zum [ziel], wenn die Figur steht.
void wischeNach(LevelSession s, Cell ziel) {
  if (s.mover.isMoving || s.mover.cell == ziel) return;
  final weg = s.plan.maze.shortestPath(s.mover.cell, ziel);
  s.steer(richtung(weg[0], weg[1]));
}

/// Läuft nach [ziel], mit [dt] Sekunden je Bild. Rätsel gelten als gelöst,
/// der Nebel bleibt unten.
void laufeZu(
  LevelSession s,
  Cell ziel, {
  double dt = 0.016,
  void Function()? jeBild,
}) {
  for (var i = 0; i < 20000; i++) {
    if (s.mover.cell == ziel && !s.mover.isMoving) return;
    wischeNach(s, ziel);
    bild(s, dt);
    jeBild?.call();
    if (s.mover.cell == ziel) return;
  }
  throw StateError('$ziel nicht erreicht');
}

/// Ein Bild ohne Nebel und ohne Rätsel.
void bild(LevelSession s, double dt) {
  s.fog.elapsed = 0;
  s.update(dt);
  if (s.activePuzzle != null) s.solvePuzzle();
}

/// Weckt alle Schäfchen und wartet, bis sie folgen.
void weckeAlle(LevelSession s, {double dt = 0.016}) {
  for (final c in s.plan.schaefchen) {
    laufeZu(s, c, dt: dt);
    for (var t = 0.0; t < 0.8; t += dt) {
      bild(s, dt);
    }
  }
}

/// Unterstes Feld eines geraden, senkrechten Gangs über drei Felder, ohne
/// Kristall und unter dem Tor, `null`, wenn es keinen gibt. [anLaterne]: Das
/// oberste Feld ist die Kreuzung einer Laterne, sonst kann auf dieser Höhe
/// keine den Nebel halten.
Cell? senkrechterGang(LevelPlan p, {bool anLaterne = false}) {
  final m = p.maze;
  final kreuzungen = [for (final l in p.laternen) l.kreuzung];
  for (var y = 1; y + 2 <= (m.torReihe ?? m.height) - 1; y++) {
    if (!anLaterne && kreuzungen.any((k) => k.y >= y && k.y <= y + 2)) continue;
    for (var x = 0; x < m.width; x++) {
      final gang = [for (var i = 0; i < 3; i++) Cell(x, y + i)];
      if (m.isOpen(gang[0], Direction.up) &&
          m.isOpen(gang[1], Direction.up) &&
          !gang.any(p.crystals.contains) &&
          (!anLaterne || kreuzungen.contains(gang.last))) {
        return gang.first;
      }
    }
  }
  return null;
}

/// Weckt alle Schäfchen und stellt die Figur [hoch] Felder über [unten], die
/// Kette hängt senkrecht unter ihr.
void haengeSenkrecht(LevelSession s, Cell unten, {int hoch = 2}) {
  // Genau 1 px je Bild, damit die Figur nirgends über eine Mitte hinausläuft.
  const dt = 1 / 128;
  weckeAlle(s, dt: dt);
  laufeZu(s, unten, dt: dt);
  final oben = Cell(unten.x, unten.y + hoch);
  laufeZu(s, oben, dt: dt);
  s.mover
    ..cell = oben
    ..moving = null
    ..queued = null
    ..progress = 0;
  bild(s, 0.016);
}

/// Löst Rätsel 1 auf der Stelle, das Tor beginnt sich zu öffnen.
void loeseRaetsel1(LevelSession s) => s
  ..activePuzzle = s.plan.crystals.first
  ..solvePuzzle();

/// Weckt die ersten [anzahl] Schäfchen (alle, wenn `null`) und stellt die
/// Figur mit der Kette vor das offene Tor, [vonOben] auf das Feld darüber.
void kommVorsTor(
  LevelSession s, {
  int? anzahl,
  bool vonOben = false,
  double dt = 0.016,
}) {
  final m = s.plan.maze;
  loeseRaetsel1(s);
  for (final c in s.plan.schaefchen.take(anzahl ?? 2)) {
    laufeZu(s, c, dt: dt);
    for (var t = 0.0; t < 0.8; t += dt) {
      bild(s, dt);
    }
  }
  while (!s.torOffen) {
    bild(s, dt);
  }
  void still(Cell c) => s.mover
    ..cell = c
    ..moving = null
    ..queued = null
    ..progress = 0;
  if (vonOben) {
    // Drei Felder entfernt absetzen, dann hängt die Kette sauber dahinter.
    final weit = m
        .distancesFrom(m.torOben!)
        .entries
        .firstWhere(
          (e) =>
              e.value == 3 &&
              e.key.y > m.torReihe! &&
              !m.shortestPath(e.key, m.torOben!).any(s.plan.crystals.contains),
        )
        .key;
    still(weit);
    laufeZu(s, m.torOben!, dt: dt);
    still(m.torOben!);
  } else {
    laufeZu(s, m.torUnten!, dt: dt);
    still(m.torUnten!);
  }
  bild(s, dt);
}

/// Eigene Rechnung für den Weg der Figur: Punkte je Bild, dazu die Ecke, wenn
/// sie zwischen zwei Bildern abgebogen ist.
class WegMesser {
  WegMesser(this.s) {
    merke();
  }

  final LevelSession s;
  final List<Point<double>> _p = [];

  void merke() {
    final jetzt = Point(s.mover.x, s.mover.y);
    if (_p.isNotEmpty) {
      final alt = _p.last;
      if ((alt.x - jetzt.x).abs() > 1e-9 && (alt.y - jetzt.y).abs() > 1e-9) {
        final c = s.mover.cell;
        _p.add(Point(c.x.toDouble(), c.y.toDouble()));
      }
    }
    _p.add(jetzt);
  }

  /// Weg in px seit Beginn.
  double get weg {
    var l = 0.0;
    for (var i = 1; i < _p.length; i++) {
      l += _p[i].distanceTo(_p[i - 1]);
    }
    return l * 32;
  }

  /// Stelle [px] hinter der Figur.
  Point<double>? hinter(double px) {
    var rest = px / 32;
    for (var i = _p.length - 1; i > 0; i--) {
      final l = _p[i].distanceTo(_p[i - 1]);
      if (l >= rest && l > 0) {
        final k = rest / l;
        return Point(
          _p[i].x + (_p[i - 1].x - _p[i].x) * k,
          _p[i].y + (_p[i - 1].y - _p[i].y) * k,
        );
      }
      rest -= l;
    }
    return null;
  }
}

/// Liegt das 16 × 10 px große Schäfchen mit der Mitte [ort] ganz auf Boden?
bool aufBoden(WorldLayout l, Point<double> ort) {
  final m = l.cellCenter(ort.x, ort.y);
  final x = m.dx.round(), y = m.dy.round();
  for (final px in [x - 8, x + 7]) {
    for (final py in [y - 5, y + 4]) {
      final r = ((py - l.tileY(0)) / 16).floor();
      final c = ((px - l.tileX(0)) / 16).floor();
      if (!l.isFloor(r, c)) return false;
    }
  }
  return true;
}

double abstandPx(Point<double> a, Point<double> b) => a.distanceTo(b) * 32;

/// Alle Orte der Kette hinter der Figur: Begleiter, dann Schäfchen.
List<Point<double>> kettenOrte(Schafherde h) => [
  h.begleiter!,
  for (final s in h.kette) s.ort,
];

/// Der Begleiter, wie er vor den Schäfchen gebaut war (unverändert
/// übernommen). Vergleichsmaß für „Pixel für Pixel wie vorher“.
class BegleiterVorher extends Component {
  BegleiterVorher(this.player, this.sprite, this.world) : super(priority: 3);

  final PlayerComponent player;
  final PixelSprite sprite;
  final DreamWorld world;
  final List<Offset> _trail = [];
  double t = 0;

  static const _distance = 15.0;

  @override
  void update(double dt) {
    t += dt;
    final head = Offset(player.position.x, player.position.y);
    if (_trail.isEmpty || (_trail.last - head).distance >= 1) _trail.add(head);
    if (_trail.length > 200) _trail.removeRange(0, _trail.length - 200);
  }

  Offset? _position() {
    if (_trail.length < 2) return null;
    var remaining = _distance;
    for (var i = _trail.length - 1; i > 0; i--) {
      final seg = _trail[i] - _trail[i - 1];
      final len = seg.distance;
      if (len >= remaining) {
        return _trail[i] - seg * (remaining / len);
      }
      remaining -= len;
    }
    return null;
  }

  @override
  void render(Canvas canvas) {
    final g = Px(canvas);
    final pos =
        _position() ?? Offset(player.position.x - 11, player.position.y + 2);
    final x = pos.dx.roundToDouble(), y = pos.dy.roundToDouble();
    g.rect(x - 4, y + 6, 8, 2, world.shadow);
    final bob = ((t * 3).floor() + 1) % 2;
    final faceLeft = pos.dx > player.position.x;
    g.image(sprite.image, x - 8, y - 9 - bob, flip: faceLeft);
    g.flush();
  }
}
