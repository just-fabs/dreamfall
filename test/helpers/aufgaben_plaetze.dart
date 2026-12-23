import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/maze/maze.dart';

import 'maze_kennzahlen.dart' show oeffnungen;

/// Plätze für die Aufgaben im Labyrinth (UX-Spec 11.1 bis 11.4), eigene
/// Suche als unabhängige Gegenprobe zum Generator im Spiel
/// (`labyrinth_aufgaben_plaetze_test.dart`).

/// Höchstzahlen je Level (Tabelle in 11.0).
int sollSchaefchen(int level) => level <= 2 ? 0 : (level <= 6 ? 1 : 2);
int sollLaternen(int level) => level == 1
    ? 0
    : level <= 3
    ? 1
    : level <= 12
    ? 2
    : 3;
int sollVersteck(int level) => level >= 4 ? 1 : 0;

/// Höchstgewinn in Reihen: je Laterne, Schäfchen am Tor und Versteck eine
/// halbe Reihe (11.5).
double gewinnReihen({
  required int laternen,
  required int schaefchenAmTor,
  required int verstecke,
}) => 0.5 * (laternen + schaefchenAmTor + verstecke);

/// Ein Seitengang nach 11.1: Sackgasse, Tiefe und Abzweig.
class Seitengang {
  const Seitengang({
    required this.ende,
    required this.tiefe,
    required this.abzweig,
    required this.abstand,
    required this.wandUnten,
    required this.hinterKristall2,
    required this.nebenKristall,
  });

  final Cell ende;

  /// Felder vom Ende bis zur ersten Kreuzung.
  final int tiefe;
  final Cell abzweig;

  /// Felder vom Abzweig bis zum geplanten Weg (0 = auf dem Weg).
  final int abstand;

  /// Unter der letzten Zelle ist eine Wand.
  final bool wandUnten;

  /// Nur über Kristall 2 zu erreichen: Für das Versteck zu spät, weil Grummel
  /// zurückkehrt, sobald Rätsel 2 aufgeht.
  final bool hinterKristall2;

  /// Das einzige offene Nachbarfeld ist ein Kristall: Ein Schäfchen wachte
  /// ohne Umweg auf.
  final bool nebenKristall;
}

/// Die Zelle direkt über dem Schäfchen-Bett: links neben der Zelle über dem
/// Tor, am linken Rand rechts daneben.
Cell ueberDemBett(LevelPlan plan) {
  final tor = plan.maze.torOben!;
  return Cell(tor.x > 0 ? tor.x - 1 : 1, tor.y);
}

/// Der Weg vom Start zu [c] führt durch die Tür, dort endet das Level.
bool hinterDerTuer(LevelPlan plan, Cell c) =>
    plan.maze.shortestPath(plan.maze.start, c).contains(plan.maze.exit);

/// Alles, was ein Level für die Aufgaben hergibt.
class AufgabenPlaetze {
  AufgabenPlaetze(this.plan) {
    final maze = plan.maze;
    abstandZumWeg = _abstaende(maze, plan.route.toSet());
    final belegt = plan.sternchen.toSet();
    for (final ende in LevelPlan.geeigneteSackgassen(maze, plan.crystals)) {
      final s = _seitengang(ende);
      if (s == null || s.tiefe > 3 || s.abstand > 2) continue;
      if (!belegt.contains(ende) && ende != ueberDemBett(plan)) frei.add(s);
    }
    for (var y = 2; y < maze.height; y++) {
      if (y == plan.torReihe) continue;
      for (var x = 0; x < maze.width; x++) {
        final c = Cell(x, y);
        if (plan.crystals.contains(c) || hinterDerTuer(plan, c)) continue;
        if (oeffnungen(maze, c) >= 3 && abstandZumWeg[c]! <= 2) {
          kreuzungen.add(c);
        }
      }
    }
  }

  final LevelPlan plan;
  late final Map<Cell, int> abstandZumWeg;

  /// Geeignete Seitengänge ohne die mit Sternchen und ohne den über dem Bett.
  final List<Seitengang> frei = [];

  /// Kreuzungen, die für eine Laterne in Frage kommen (11.3), ohne die
  /// Abstandsregel zwischen zwei Laternen.
  final List<Cell> kreuzungen = [];

  List<Seitengang> raum(List<Seitengang> s, {required bool unten}) => [
    for (final g in s)
      if (plan.imUnterenRaum(g.ende) == unten) g,
  ];

  List<Seitengang> get freiOben => raum(frei, unten: false);

  /// Davon die, in denen ein Schäfchen schlafen darf.
  late final List<Seitengang> schlaf = [
    for (final g in frei)
      if (!g.nebenKristall) g,
  ];
  List<Seitengang> get schlafUnten => raum(schlaf, unten: true);
  List<Seitengang> get schlafOben => raum(schlaf, unten: false);

  Seitengang? _seitengang(Cell ende) {
    final maze = plan.maze;
    var vorher = ende;
    var jetzt = ende;
    for (var tiefe = 1; ; tiefe++) {
      final weiter = [
        for (final d in Direction.values)
          if (maze.isOpen(jetzt, d) && maze.neighbor(jetzt, d) != vorher)
            maze.neighbor(jetzt, d),
      ];
      if (weiter.isEmpty) return null;
      vorher = jetzt;
      jetzt = weiter.first;
      if (oeffnungen(maze, jetzt) >= 3) {
        return Seitengang(
          ende: ende,
          tiefe: tiefe,
          abzweig: jetzt,
          abstand: abstandZumWeg[jetzt]!,
          wandUnten: !maze.isOpen(ende, Direction.down),
          hinterKristall2: maze
              .shortestPath(maze.start, ende)
              .contains(plan.crystals.last),
          nebenKristall: Direction.values.any(
            (d) =>
                maze.isOpen(ende, d) &&
                plan.crystals.contains(maze.neighbor(ende, d)),
          ),
        );
      }
    }
  }

  static Map<Cell, int> _abstaende(Maze maze, Set<Cell> weg) {
    final abstand = <Cell, int>{for (final c in weg) c: 0};
    final offen = [...weg];
    for (var i = 0; i < offen.length; i++) {
      final c = offen[i];
      for (final d in Direction.values) {
        if (!maze.isOpen(c, d)) continue;
        final n = maze.neighbor(c, d);
        if (abstand.containsKey(n)) continue;
        abstand[n] = abstand[c]! + 1;
        offen.add(n);
      }
    }
    return abstand;
  }

  /// Größte erlaubte Laternen-Menge mit höchstens [soll] Stück: je Zellreihe
  /// eine, mindestens 3 Zellreihen Abstand, ab 2 Stück je Raum mindestens
  /// eine, die unterste auf dem geplanten Weg.
  List<Cell> laternen(int soll) {
    for (var n = soll; n > 0; n--) {
      final wahl = _waehle(n, 0, const [], beideRaeume: n >= 2);
      if (wahl != null) return wahl;
    }
    return const [];
  }

  List<Cell>? _waehle(
    int n,
    int ab,
    List<Cell> bisher, {
    required bool beideRaeume,
  }) {
    if (bisher.length == n) {
      final aufWeg = abstandZumWeg[bisher.first] == 0;
      final raeume = {for (final c in bisher) plan.imUnterenRaum(c)};
      return aufWeg && (!beideRaeume || raeume.length == 2) ? bisher : null;
    }
    for (var i = ab; i < kreuzungen.length; i++) {
      final c = kreuzungen[i];
      if (bisher.isNotEmpty && c.y - bisher.last.y < 3) continue;
      final wahl = _waehle(n, i + 1, [...bisher, c], beideRaeume: beideRaeume);
      if (wahl != null) return wahl;
    }
    return null;
  }
}
