import 'dart:collection';

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/maze/maze.dart';

/// Messwerte eines Levels (Definitionen siehe Labyrinth-Plan, Stufe 0).
class MazeKennzahlen {
  const MazeKennzahlen({
    required this.kreuzungen,
    required this.sackgassen,
    required this.durchgaenge,
    required this.wegLaenge,
    required this.abwaertsGesamt,
    required this.abwaertsAmStueck,
    required this.kreuzungenAufWeg,
    required this.abseitsTiefe,
    required this.kristallY,
    required this.zeitlimit,
    required this.gangAnteil,
    required this.laengsteGerade,
    required this.verzweigteAbzweige,
  });

  /// Anteil der Zellen mit genau 2 Öffnungen an allen Zellen (0–1).
  final double gangAnteil;

  /// Längste Folge von Schritten auf `plan.route` in dieselbe Richtung.
  final int laengsteGerade;

  /// Zellen abseits von `plan.route` mit mindestens 3 Öffnungen.
  final int verzweigteAbzweige;

  final int kreuzungen;
  final int sackgassen;
  final int durchgaenge;
  final int wegLaenge;
  final int abwaertsGesamt;
  final int abwaertsAmStueck;
  final int kreuzungenAufWeg;
  final int abseitsTiefe;
  final List<int> kristallY;
  final double zeitlimit;

  /// Zahlenwerte für Mittelwert/Maximum (ohne [kristallY]).
  Map<String, num> get werte => {
    'kreuzungen': kreuzungen,
    'sackgassen': sackgassen,
    'durchgaenge': durchgaenge,
    'wegLaenge': wegLaenge,
    'abwaertsGesamt': abwaertsGesamt,
    'abwaertsAmStueck': abwaertsAmStueck,
    'kreuzungenAufWeg': kreuzungenAufWeg,
    'abseitsTiefe': abseitsTiefe,
    'zeitlimit': zeitlimit,
    'gangAnteil': gangAnteil,
    'laengsteGerade': laengsteGerade,
    'verzweigteAbzweige': verzweigteAbzweige,
  };

  @override
  bool operator ==(Object other) =>
      other is MazeKennzahlen &&
      other.kreuzungen == kreuzungen &&
      other.sackgassen == sackgassen &&
      other.durchgaenge == durchgaenge &&
      other.wegLaenge == wegLaenge &&
      other.abwaertsGesamt == abwaertsGesamt &&
      other.abwaertsAmStueck == abwaertsAmStueck &&
      other.kreuzungenAufWeg == kreuzungenAufWeg &&
      other.abseitsTiefe == abseitsTiefe &&
      other.zeitlimit == zeitlimit &&
      other.gangAnteil == gangAnteil &&
      other.laengsteGerade == laengsteGerade &&
      other.verzweigteAbzweige == verzweigteAbzweige &&
      other.kristallY.length == kristallY.length &&
      List.generate(
        kristallY.length,
        (i) => kristallY[i] == other.kristallY[i],
      ).every((b) => b);

  @override
  int get hashCode => Object.hash(
    kreuzungen,
    sackgassen,
    durchgaenge,
    wegLaenge,
    abwaertsGesamt,
    abwaertsAmStueck,
    kreuzungenAufWeg,
    abseitsTiefe,
    zeitlimit,
    gangAnteil,
    laengsteGerade,
    verzweigteAbzweige,
    Object.hashAll(kristallY),
  );

  @override
  String toString() =>
      werte.entries.map((e) => '${e.key}=${e.value}').join(' ');
}

/// Zahl offener Richtungen an [c].
int oeffnungen(Maze maze, Cell c) =>
    Direction.values.where((d) => maze.isOpen(c, d)).length;

MazeKennzahlen kennzahlen(LevelPlan plan) {
  final maze = plan.maze;
  final route = plan.route;
  var kreuzungen = 0;
  var sackgassen = 0;
  var gaenge = 0;
  var offeneSeiten = 0;
  for (var y = 0; y < maze.height; y++) {
    for (var x = 0; x < maze.width; x++) {
      final o = oeffnungen(maze, Cell(x, y));
      if (o >= 3) kreuzungen++;
      if (o == 1) sackgassen++;
      if (o == 2) gaenge++;
      offeneSeiten += o;
    }
  }

  var abwaertsGesamt = 0;
  var abwaertsAmStueck = 0;
  var serie = 0;
  for (var i = 1; i < route.length; i++) {
    if (route[i].y < route[i - 1].y) {
      abwaertsGesamt++;
      serie++;
      if (serie > abwaertsAmStueck) abwaertsAmStueck = serie;
    } else {
      serie = 0;
    }
  }

  final wegZellen = route.toSet();
  final kreuzungenAufWeg = wegZellen
      .where((c) => oeffnungen(maze, c) >= 3)
      .length;

  var laengsteGerade = 0;
  var gerade = 0;
  Direction? letzte;
  for (var i = 1; i < route.length; i++) {
    final r = Maze.directionTo(route[i - 1], route[i]);
    gerade = r == letzte ? gerade + 1 : 1;
    letzte = r;
    if (gerade > laengsteGerade) laengsteGerade = gerade;
  }

  var verzweigteAbzweige = 0;
  for (var y = 0; y < maze.height; y++) {
    for (var x = 0; x < maze.width; x++) {
      final c = Cell(x, y);
      if (!wegZellen.contains(c) && oeffnungen(maze, c) >= 3) {
        verzweigteAbzweige++;
      }
    }
  }

  // Mehrquellen-BFS von allen Wegzellen aus.
  final abstand = <Cell, int>{for (final c in wegZellen) c: 0};
  final queue = Queue<Cell>()..addAll(wegZellen);
  var abseitsTiefe = 0;
  while (queue.isNotEmpty) {
    final c = queue.removeFirst();
    for (final d in Direction.values) {
      if (!maze.isOpen(c, d)) continue;
      final n = maze.neighbor(c, d);
      if (abstand.containsKey(n)) continue;
      abstand[n] = abstand[c]! + 1;
      if (abstand[n]! > abseitsTiefe) abseitsTiefe = abstand[n]!;
      queue.add(n);
    }
  }

  return MazeKennzahlen(
    kreuzungen: kreuzungen,
    sackgassen: sackgassen,
    durchgaenge: offeneSeiten ~/ 2,
    wegLaenge: route.length - 1,
    abwaertsGesamt: abwaertsGesamt,
    abwaertsAmStueck: abwaertsAmStueck,
    kreuzungenAufWeg: kreuzungenAufWeg,
    abseitsTiefe: abseitsTiefe,
    kristallY: [for (final c in plan.crystals) c.y],
    zeitlimit: plan.timeLimit,
    gangAnteil: gaenge / (maze.width * maze.height),
    laengsteGerade: laengsteGerade,
    verzweigteAbzweige: verzweigteAbzweige,
  );
}

/// Anzahl der senkrechten Verbindungen über die Tor-Reihe (Grenze zwischen
/// den Zellreihen `torReihe` und `torReihe + 1`).
int verbindungenUeberTorReihe(LevelPlan plan) {
  final maze = plan.maze;
  var n = 0;
  for (var x = 0; x < maze.width; x++) {
    if (maze.isOpen(Cell(x, plan.torReihe), Direction.up)) n++;
  }
  return n;
}

/// Wie oft der geplante Weg die Tor-Reihe überquert (Wechsel zwischen den
/// Reihen `torReihe` und `torReihe + 1`, in beiden Richtungen).
int wegUeberquerungenTorReihe(LevelPlan plan) {
  var n = 0;
  for (var i = 1; i < plan.route.length; i++) {
    final a = plan.route[i - 1].y;
    final b = plan.route[i].y;
    if (a != b && (a <= plan.torReihe) != (b <= plan.torReihe)) n++;
  }
  return n;
}
