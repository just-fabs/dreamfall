import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/maze/maze.dart';

/// Spiel-Bot für die Kennzahlen aus UX-Spec 11.10. Er spielt die echte
/// [LevelSession]: läuft mit Nenngeschwindigkeit, wischt ohne Bedenkzeit und
/// braucht für jedes Rätsel die geplante Zeit. Alles, was die Session selbst
/// rechnet (Nebel, Lichtstoß, Halt an Laternen), ist damit enthalten.

/// Was im Labyrinth zu holen ist.
enum DingArt { sternchen, schaefchen, laterne, versteck }

/// Ein Ding, sein Platz und die Zelle, zu der der Bot dafür läuft.
class Ding {
  const Ding(
    this.art,
    this.platz, {
    Cell? zelle,
    this.vorKristall2 = false,
    this.erreichbar = true,
  }) : zelle = zelle ?? platz;

  final DingArt art;
  final Cell platz;
  final Cell zelle;

  /// Nur vor Rätsel 2 zu holen: das Versteck (11.4) und alles hinter der Tür,
  /// denn mit offener Tür endet das Level dort. Im unteren Raum heißt es: vor
  /// Rätsel 1, siehe [dingeSicher].
  final bool vorKristall2;

  /// Nicht zu holen ist, was hinter der Tür und hinter Kristall 2 liegt.
  final bool erreichbar;
}

/// Alle Dinge des Plans. Grummels Zelle ist gesperrt, solange er sich
/// versteckt; der Bot läuft darum nur bis zur Zelle davor.
List<Ding> dingeImPlan(LevelPlan plan) => [
  for (final c in plan.sternchen) Ding(DingArt.sternchen, c),
  for (final c in plan.schaefchen) Ding(DingArt.schaefchen, c),
  for (final l in plan.laternen) _laterne(plan, l.kreuzung),
  if (plan.versteck case final v?)
    Ding(
      DingArt.versteck,
      v,
      zelle: zelleVorVersteck(plan),
      vorKristall2: true,
    ),
];

Ding _laterne(LevelPlan plan, Cell kreuzung) {
  final weg = plan.maze.shortestPath(plan.maze.start, kreuzung);
  final hinterTuer = weg.contains(plan.maze.exit);
  return Ding(
    DingArt.laterne,
    kreuzung,
    vorKristall2: hinterTuer,
    erreichbar: !hinterTuer || !weg.contains(plan.crystals.last),
  );
}

/// Dieselben Dinge für den sicheren Weg: Schäfchen im unteren Raum holt der
/// Bot vor Rätsel 1, solange der Nebel noch tief steht. Liegt eines vom Start
/// aus hinter Kristall 1, geht das nicht, es behält die normale Reihenfolge.
List<Ding> dingeSicher(LevelPlan plan) => [
  for (final d in dingeImPlan(plan))
    if (d.art == DingArt.schaefchen &&
        plan.imUnterenRaum(d.zelle) &&
        !plan.maze
            .shortestPath(plan.maze.start, d.zelle)
            .contains(plan.crystals.first))
      Ding(d.art, d.platz, vorKristall2: true)
    else
      d,
];

/// Nur was es schon vor den Aufgaben im Labyrinth gab.
List<Ding> nurSternchen(LevelPlan plan) => [
  for (final d in dingeImPlan(plan))
    if (d.art == DingArt.sternchen) d,
];

/// Der einzige Nachbar des Verstecks.
Cell zelleVorVersteck(LevelPlan plan) {
  final v = plan.versteck!;
  return plan.maze.neighbor(v, _offen(plan.maze, v).single);
}

List<Direction> _offen(Maze maze, Cell c) => [
  for (final d in Direction.values)
    if (maze.isOpen(c, d)) d,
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

  /// Laternen (von unten gezählt), an denen der Nebel stand.
  final Set<int> halte = {};

  /// Davon beim Laufen zu sehen: Die Figur läuft und ist höchstens
  /// [sichtReihen] Reihen über der Laterne.
  final Set<int> halteImBild = {};
  static const sichtReihen = 5;

  /// Eingesammelte Sternchen laut Session.
  int sternchen = 0;

  /// Abgegebene Schäfchen und angezündete Laternen laut Session.
  int schaefchen = 0;
  int laternen = 0;

  /// Der Bot hat Grummel gefunden.
  bool grummelGefunden = false;

  bool get eingeholt => status == LevelStatus.caught;

  /// K1: Anteil des Labyrinths an der Level-Zeit.
  double get anteilLabyrinth => laufzeit / (laufzeit + raetselzeit);
}

/// Weg „nimmt alles mit“: je Raum die kürzeste Reihenfolge der Dinge und des
/// Kristalls, dann weiter zum Tor bzw. zum Ausgang.
List<Cell> wegMitAllem(LevelPlan plan, List<Ding> alle) {
  final dinge = [
    for (final d in alle)
      if (d.erreichbar) d,
  ];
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
        // An Kristall 2 vorbei ginge sein Rätsel auf, zu früh für den Rest.
        if (offen.any((d) => d != null && d.vorKristall2) &&
            abstand(jetzt, kristall) + abstand(kristall, ziel) ==
                abstand(jetzt, ziel)) {
          continue;
        }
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

/// Wischt für den Bot: folgt [weg] in einer laufenden [LevelSession].
/// [sucheGrummel]: Liegt das Versteck direkt am Abzweig, wischt er dort in
/// Grummels Richtung, denn Vorbeilaufen findet ihn nicht.
class BotSteuerung {
  BotSteuerung(this.session, this.weg, {this.sucheGrummel = false});

  final LevelSession session;
  final List<Cell> weg;
  final bool sucheGrummel;
  int wische = 0;

  /// Er steht vor dem Tor, das noch nicht offen ist.
  bool wartetAmTor = false;
  int _i = 0;

  /// Vor jedem Zeitschritt außerhalb der Rätsel aufrufen.
  void wischeWennNoetig() {
    final plan = session.plan, mover = session.mover;
    wartetAmTor = false;
    if (_i + 1 < weg.length && mover.cell == weg[_i + 1]) _i++;
    if (_i + 1 >= weg.length || mover.cell != weg[_i]) return;
    if (sucheGrummel &&
        !mover.isMoving &&
        session.versteck.aktiv &&
        !session.versteck.gefunden &&
        mover.cell == zelleVorVersteck(plan)) {
      _wische(Maze.directionTo(mover.cell, plan.versteck!));
      return;
    }
    final d = Maze.directionTo(weg[_i], weg[_i + 1]);
    if (!session.torOffen &&
        weg[_i] == plan.torUnten &&
        weg[_i + 1] == plan.torOben) {
      wartetAmTor = !mover.isMoving;
    } else if (mover.moving != d && _amFeld(mover.progress)) {
      _wische(d);
    }
  }

  void _wische(Direction d) {
    session.steer(d);
    wische++;
  }
}

/// Spielt [plan] und holt dabei [dinge] (Standard: nichts, der geplante,
/// kürzeste Weg). [dt] ist der Zeitschritt beim Laufen, [dtRaetsel] der im
/// Rätsel.
BotErgebnis spiele(
  LevelPlan plan, {
  List<Ding>? dinge,
  double dt = 1 / 60,
  double dtRaetsel = 0.1,
}) {
  final session = LevelSession(plan);
  final mover = session.mover;
  final e = BotErgebnis(plan);
  final bot = BotSteuerung(
    session,
    dinge == null ? plan.route : wegMitAllem(plan, dinge),
    sucheGrummel: dinge?.any((d) => d.art == DingArt.versteck) ?? false,
  );

  void schritt(double sekunden) {
    session.update(sekunden);
    final kante = session.fog.edge;
    if (kante > e.nebelMax) e.nebelMax = kante;
    for (final (i, l) in session.laternen.indexed) {
      if (!l.haeltNebel) continue;
      e.halte.add(i);
      if (session.activePuzzle == null &&
          mover.y - l.laterne.kreuzung.y <= BotErgebnis.sichtReihen) {
        e.halteImBild.add(i);
      }
    }
    final abstand = mover.y - kante;
    if (abstand < e.kleinsterAbstand) e.kleinsterAbstand = abstand;
  }

  // Notbremse: Kein Durchgang dauert länger als das doppelte Zeitlimit.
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
    bot.wischeWennNoetig();
    if (bot.wartetAmTor) e.warten += dt;
    schritt(dt);
    e.laufzeit += dt;
  }
  e
    ..status = session.status
    ..wische = bot.wische
    ..sternchen = session.sternchenGefunden
    ..schaefchen = session.schaefchenAbgegeben
    ..laternen = session.laternen.where((l) => l.anMs != null).length
    ..grummelGefunden = session.versteck.gefunden;
  return e;
}

/// Gewischt wird auf dem Feld (oder gleich danach), nicht mitten im Gang.
bool _amFeld(double fortschritt) => fortschritt < 0.25;

/// K2: Abzweige vom geplanten Weg, hinter denen mindestens ein Ding liegt.
int entscheidungen(LevelPlan plan, List<Ding> dinge) {
  final aufWeg = plan.route.toSet();
  final abzweige = <(Cell, Cell)>{};
  for (final d in dinge) {
    if (aufWeg.contains(d.platz)) continue;
    final pfad = plan.maze.shortestPath(plan.maze.start, d.platz);
    final letzte = pfad.lastIndexWhere(aufWeg.contains);
    abzweige.add((pfad[letzte], pfad[letzte + 1]));
  }
  return abzweige.length;
}
