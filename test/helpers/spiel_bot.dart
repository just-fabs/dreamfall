import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/maze/maze.dart';

/// Spiel-Bot für die Kennzahlen aus UX-Spec 11.10. Er spielt die echte
/// [LevelSession]: läuft mit Nenngeschwindigkeit, wischt ohne Bedenkzeit und
/// braucht für jedes Rätsel die geplante Zeit. Alles, was die Session selbst
/// rechnet (Nebel, Lichtstoß, später Halt an Laternen), ist damit enthalten.

/// Was im Labyrinth zu holen ist.
enum DingArt { sternchen, schaefchen, laterne, versteck }

/// Ein Ding und die Zelle, zu der der Bot dafür läuft.
class Ding {
  const Ding(this.art, this.zelle);

  final DingArt art;
  final Cell zelle;

  /// Das Versteck gilt nur bis Rätsel 2 (11.4).
  bool get vorKristall2 => art == DingArt.versteck;
}

/// Die Dinge, die der gebaute [LevelPlan] enthält. **Nach dem Bau von Teil 11
/// hier Schäfchen, Laternen und Versteck aus dem Plan ergänzen**, dann misst
/// derselbe Bot mit Teil 11.
List<Ding> dingeImPlan(LevelPlan plan) => [
  for (final c in plan.sternchen) Ding(DingArt.sternchen, c),
];

/// Ergebnis eines Durchgangs.
class BotErgebnis {
  BotErgebnis(this.plan);

  final LevelPlan plan;
  LevelStatus status = LevelStatus.playing;
  int wische = 0;

  /// Zeit im Labyrinth in Sekunden, einschließlich [warten].
  double laufzeit = 0;

  /// Zeit in Rätseln in Sekunden.
  double raetselzeit = 0;

  /// Davon gewartet, bis das Tor offen ist.
  double warten = 0;

  /// Höchster Stand der Nebelkante in Zellreihen.
  double nebelMax = -1;

  /// Kleinster Abstand Figur zu Nebelkante in Zellreihen.
  double kleinsterAbstand = double.infinity;

  /// Zeitpunkt, zu dem die Nebelkante zum ersten Mal eine halbe Reihe unter
  /// der Zellreihe stand (Haltelinie einer Laterne dort).
  final Map<int, double> haltelinieAb = {};

  /// Höhe der Figur über die Zeit, nur beim Laufen (nicht im Rätsel).
  final List<(double, double)> lauf = [];

  /// Bekäme das Kind einen Halt in Zellreihe [y] zu sehen? Der Halt dauert
  /// eine halbe Reihenzeit; gezählt wird, wenn die Figur darin läuft und
  /// höchstens [reihen] Reihen über der Laterne ist. Überschlag: Der Halt
  /// selbst verschiebt den Nebel hier nicht.
  bool haltZuSehen(int y, {double reihen = 5}) {
    final ab = haltelinieAb[y];
    if (ab == null) return false;
    final bis = ab + 0.5 * plan.timeLimit / plan.maze.height;
    return lauf.any((p) => p.$1 >= ab && p.$1 <= bis && p.$2 - y <= reihen);
  }

  /// Eingesammelte Sternchen laut Session.
  int sternchen = 0;

  bool get eingeholt => status == LevelStatus.caught;

  /// K1: Anteil des Labyrinths an der Level-Zeit.
  double get anteilLabyrinth => laufzeit / (laufzeit + raetselzeit);
}

/// Weg „nimmt alles mit“: je Raum die kürzeste Reihenfolge der Dinge und des
/// Kristalls, dann weiter zum Tor bzw. zum Ausgang.
List<Cell> wegMitAllem(LevelPlan plan, List<Ding> dinge) {
  final maze = plan.maze;
  final abstaende = <Cell, Map<Cell, int>>{};
  int abstand(Cell a, Cell b) =>
      abstaende.putIfAbsent(a, () => maze.distancesFrom(a))[b]!;

  List<Cell> reihenfolge(Cell von, Cell nach, List<Ding> hier, Cell kristall) {
    List<Cell>? beste;
    var besteLaenge = 1 << 30;
    void suche(Cell jetzt, List<Cell> bisher, List<Ding?> offen, int laenge) {
      if (laenge >= besteLaenge) return;
      if (offen.isEmpty) {
        final gesamt = laenge + abstand(jetzt, nach);
        if (gesamt < besteLaenge) {
          besteLaenge = gesamt;
          beste = bisher;
        }
        return;
      }
      for (var i = 0; i < offen.length; i++) {
        final ding = offen[i]; // null steht für den Kristall
        if (ding == null && offen.any((d) => d != null && d.vorKristall2)) {
          continue;
        }
        final ziel = ding?.zelle ?? kristall;
        suche(
          ziel,
          [...bisher, ziel],
          [...offen]..removeAt(i),
          laenge + abstand(jetzt, ziel),
        );
      }
    }

    suche(von, const [], [null, ...hier], 0);
    return beste!;
  }

  final unten = [
    for (final d in dinge)
      if (plan.imUnterenRaum(d.zelle)) d,
  ];
  final oben = [
    for (final d in dinge)
      if (!plan.imUnterenRaum(d.zelle)) d,
  ];
  final halte = [
    ...reihenfolge(maze.start, plan.torOben, unten, plan.crystals.first),
    ...reihenfolge(plan.torOben, maze.exit, oben, plan.crystals.last),
    maze.exit,
  ];
  final weg = <Cell>[maze.start];
  for (final h in halte) {
    if (h != weg.last) weg.addAll(maze.shortestPath(weg.last, h).skip(1));
  }
  return weg;
}

/// Spielt [plan] entlang [weg] (Standard: der geplante, kürzeste Weg).
/// [dt] ist der Zeitschritt beim Laufen, [dtRaetsel] der im Rätsel.
BotErgebnis spiele(
  LevelPlan plan, {
  List<Cell>? weg,
  double dt = 1 / 60,
  double dtRaetsel = 0.1,
}) {
  final route = weg ?? plan.route;
  final session = LevelSession(plan);
  final mover = session.mover;
  final e = BotErgebnis(plan);

  void schritt(double sekunden) {
    session.update(sekunden);
    final kante = session.fog.edge;
    if (kante > e.nebelMax) e.nebelMax = kante;
    final zeit = e.laufzeit + e.raetselzeit;
    for (var y = e.haltelinieAb.length; kante >= y - 0.5; y++) {
      e.haltelinieAb[y] = zeit;
    }
    if (session.activePuzzle == null) e.lauf.add((zeit, mover.y));
    final abstand = mover.y - kante;
    if (abstand < e.kleinsterAbstand) e.kleinsterAbstand = abstand;
  }

  var i = 0;
  // Notbremse: Kein Durchgang dauert länger als das Zeitlimit.
  while (session.status == LevelStatus.playing &&
      e.laufzeit + e.raetselzeit < 2 * plan.timeLimit) {
    final kristall = session.activePuzzle;
    if (kristall != null) {
      var rest = plan.puzzleSeconds[plan.crystals.indexOf(kristall)];
      while (rest > 1e-9 && session.status == LevelStatus.playing) {
        final s = rest < dtRaetsel ? rest : dtRaetsel;
        schritt(s);
        e.raetselzeit += s;
        rest -= s;
      }
      if (session.status == LevelStatus.playing) session.solvePuzzle();
      continue;
    }
    if (i + 1 < route.length && mover.cell == route[i + 1]) i++;
    if (i + 1 < route.length && mover.cell == route[i]) {
      final d = Maze.directionTo(route[i], route[i + 1]);
      final vorTor =
          !session.torOffen &&
          route[i] == plan.torUnten &&
          route[i + 1] == plan.torOben;
      if (vorTor) {
        if (!mover.isMoving) e.warten += dt;
      } else if (mover.moving != d && _amFeld(mover.progress)) {
        session.steer(d);
        e.wische++;
      }
    }
    schritt(dt);
    e.laufzeit += dt;
  }
  e
    ..status = session.status
    ..sternchen = session.sternchenGefunden;
  return e;
}

/// Gewischt wird auf dem Feld (oder gleich danach), nicht mitten im Gang.
bool _amFeld(double fortschritt) => fortschritt < 0.25;

/// K2: Abzweige vom geplanten Weg, hinter denen mindestens ein Ding liegt.
int entscheidungen(LevelPlan plan, List<Ding> dinge) {
  final aufWeg = plan.route.toSet();
  final abzweige = <(Cell, Cell)>{};
  for (final d in dinge) {
    if (aufWeg.contains(d.zelle)) continue;
    final pfad = plan.maze.shortestPath(plan.maze.start, d.zelle);
    final letzte = pfad.lastIndexWhere(aufWeg.contains);
    abzweige.add((pfad[letzte], pfad[letzte + 1]));
  }
  return abzweige.length;
}
