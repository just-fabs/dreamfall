import 'dart:math';

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/maze/maze.dart';

import 'maze_kennzahlen.dart' show oeffnungen;

/// Plätze für die Aufgaben im Labyrinth (UX-Spec 11.1 bis 11.4), zum Zählen
/// und als unabhängige Gegenprobe zum Generator im Spiel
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
  });

  final Cell ende;

  /// Felder vom Ende bis zur ersten Kreuzung.
  final int tiefe;
  final Cell abzweig;

  /// Felder vom Abzweig bis zum geplanten Weg (0 = auf dem Weg).
  final int abstand;

  /// Unter der letzten Zelle ist eine Wand (offener Punkt W2).
  final bool wandUnten;

  /// Nur über Kristall 2 zu erreichen: Für das Versteck zu spät, weil Grummel
  /// zurückkehrt, sobald Rätsel 2 aufgeht.
  final bool hinterKristall2;
}

/// Alles, was ein Level für Teil 11 hergibt.
class AufgabenPlaetze {
  AufgabenPlaetze(this.plan) {
    final maze = plan.maze;
    abstandZumWeg = _abstaende(maze, plan.route.toSet());
    final belegt = plan.sternchen.toSet();
    for (final ende in LevelPlan.geeigneteSackgassen(maze, plan.crystals)) {
      final s = _seitengang(ende);
      if (s == null || s.tiefe > 3 || s.abstand > 2) continue;
      alleSeitengaenge.add(s);
      if (!belegt.contains(ende)) frei.add(s);
    }
    for (var y = 2; y < maze.height; y++) {
      if (y == plan.torReihe) continue;
      for (var x = 0; x < maze.width; x++) {
        final c = Cell(x, y);
        if (c == maze.exit || plan.crystals.contains(c)) continue;
        if (oeffnungen(maze, c) >= 3 && abstandZumWeg[c]! <= 2) {
          kreuzungen.add(c);
        }
      }
    }
  }

  final LevelPlan plan;
  late final Map<Cell, int> abstandZumWeg;

  /// Geeignete Seitengänge vor und nach Abzug der Sternchen.
  final List<Seitengang> alleSeitengaenge = [];
  final List<Seitengang> frei = [];

  /// Kreuzungen, die für eine Laterne in Frage kommen (11.3), ohne die
  /// Abstandsregel zwischen zwei Laternen.
  final List<Cell> kreuzungen = [];

  List<Seitengang> raum(List<Seitengang> s, {required bool unten}) => [
    for (final g in s)
      if (plan.imUnterenRaum(g.ende) == unten) g,
  ];

  List<Seitengang> get freiUnten => raum(frei, unten: true);
  List<Seitengang> get freiOben => raum(frei, unten: false);

  /// Plätze für das Versteck, wörtlich nach LA-40: oberer Raum, Abzweig auf
  /// dem geplanten Weg.
  List<Seitengang> get versteckWoertlich => [
    for (final g in freiOben)
      if (g.abstand == 0) g,
  ];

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
  /// eine. [ersteAufWeg]: Die unterste steht auf dem geplanten Weg, sonst
  /// genügt eine beliebige.
  List<Cell> laternen(int soll, {bool ersteAufWeg = true}) {
    for (var n = soll; n > 0; n--) {
      final wahl = _waehle(n, 0, const [], beideRaeume: n >= 2, ersteAufWeg);
      if (wahl != null) return wahl;
    }
    return const [];
  }

  List<Cell>? _waehle(
    int n,
    int ab,
    List<Cell> bisher,
    bool ersteAufWeg, {
    required bool beideRaeume,
  }) {
    if (bisher.length == n) {
      final aufWeg = ersteAufWeg
          ? abstandZumWeg[bisher.first] == 0
          : bisher.any((c) => abstandZumWeg[c] == 0);
      final raeume = {for (final c in bisher) plan.imUnterenRaum(c)};
      return aufWeg && (!beideRaeume || raeume.length == 2) ? bisher : null;
    }
    for (var i = ab; i < kreuzungen.length; i++) {
      final c = kreuzungen[i];
      if (bisher.isNotEmpty && c.y - bisher.last.y < 3) continue;
      final wahl = _waehle(
        n,
        i + 1,
        [...bisher, c],
        ersteAufWeg,
        beideRaeume: beideRaeume,
      );
      if (wahl != null) return wahl;
    }
    return null;
  }

  /// Schäfchen und Versteck nach der Reihenfolge aus 11.1. [versteck]
  /// entscheidet, welcher freie obere Seitengang als Versteck gilt.
  /// [versteckSchonen]: Ein Schäfchen im oberen Raum nimmt zuerst Plätze, die
  /// kein Versteck sein können; sonst entscheidet allein der Zufall.
  /// [untenNoetig]: In Breite 3 liegt das Schäfchen nur im unteren Raum.
  ({List<Seitengang> schaefchen, Seitengang? versteck}) verteile({
    required bool Function(Seitengang) versteck,
    bool versteckSchonen = true,
    bool untenNoetig = true,
  }) {
    final rng = Random(plan.seed ^ 0x5cafe);
    final soll = sollSchaefchen(plan.level);
    final unten = [...freiUnten]..shuffle(rng);
    final oben = [...freiOben]..shuffle(rng);
    if (versteckSchonen) {
      final andere = [
        for (final g in oben)
          if (!versteck(g)) g,
      ];
      final gut = [
        for (final g in oben)
          if (versteck(g)) g,
      ];
      oben
        ..clear()
        ..addAll([...andere, ...gut]);
    }
    final schaefchen = unten.take(soll).toList();
    if (plan.maze.width >= 4 || !untenNoetig) {
      schaefchen.addAll(oben.take(soll - schaefchen.length));
    }
    final rest = [
      for (final g in oben)
        if (versteck(g) && !schaefchen.contains(g)) g,
    ];
    return (
      schaefchen: schaefchen,
      versteck: sollVersteck(plan.level) == 0 ? null : rest.firstOrNull,
    );
  }
}
