import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

import 'laternen.dart' show stelle;
import 'schaefchen.dart';
import 'versteck.dart';

/// Hilfen für die Tests, in denen das Kind Grummel findet (UX-Spec 11.4).

/// So viele Bilder darf eine Schleife höchstens brauchen, auch die längste
/// Phase (1700 ms) ist nach gut 100 vorbei.
const hoechstBilder = 1000;

/// Ruft [schritt], solange [weiter] gilt. Endet das nicht, wird der Test rot
/// statt zu hängen.
void solange(bool Function() weiter, void Function() schritt) {
  for (var i = 0; i < hoechstBilder && weiter(); i++) {
    schritt();
  }
  expect(weiter(), isFalse, reason: 'nach $hoechstBilder Bildern kein Ende');
}

/// Wie [solange], für einen [schritt], auf den man warten muss.
Future<void> solangeAsync(
  bool Function() weiter,
  Future<void> Function() schritt,
) async {
  for (var i = 0; i < hoechstBilder && weiter(); i++) {
    await schritt();
  }
  expect(weiter(), isFalse, reason: 'nach $hoechstBilder Bildern kein Ende');
}

List<Direction> ausgaenge(Maze m, Cell c) => [
  for (final d in Direction.values)
    if (m.isOpen(c, d)) d,
];

/// Die Zelle vor dem Versteck.
Cell davor(LevelPlan p) => gang(p.maze, p.versteck!).nachbar;

/// Richtung von dort zu Grummel.
Direction zuGrummel(LevelPlan p) => richtung(davor(p), p.versteck!);

/// Felder vom Abzweig bis zum Versteck.
int tiefe(LevelPlan p) {
  var vorher = p.versteck!, jetzt = davor(p);
  for (var t = 1; ; t++) {
    if (ausgaenge(p.maze, jetzt).length > 2) return t;
    final weiter = ausgaenge(
      p.maze,
      jetzt,
    ).map((d) => p.maze.neighbor(jetzt, d)).firstWhere((c) => c != vorher);
    (vorher, jetzt) = (jetzt, weiter);
  }
}

/// Je Tiefe und Richtung zu Grummel ein Plan, aus [level].
Map<(int, Direction), LevelPlan> fundPlaene(
  Iterable<int> level, {
  int seeds = 150,
}) {
  final p = <(int, Direction), LevelPlan>{};
  for (final l in level) {
    for (final plan in plaeneMitVersteck(l, seeds: seeds)) {
      p.putIfAbsent((tiefe(plan), zuGrummel(plan)), () => plan);
      // Drei Tiefen, drei Richtungen.
      if (p.length == 9) return p;
    }
  }
  return p;
}

/// Durchs Tor gelaufen, Grummel sitzt im Versteck.
LevelSession versteckt(LevelPlan p, {bool ruhig = false}) {
  final s = LevelSession(p, animationenAus: ruhig);
  kommVorsTor(s, anzahl: 0);
  insTor(s);
  solange(() => !s.versteck.aktiv, () => bild(s, 0.016));
  return s;
}

/// Setzt die Figur ein Feld vor die Zelle vor Grummel, abgewandt von ihm.
Cell anlauf(LevelSession s) {
  final p = s.plan, d = davor(p);
  final von = ausgaenge(p.maze, d)
      .map((r) => p.maze.neighbor(d, r))
      .firstWhere((c) => c != p.versteck && !p.crystals.contains(c));
  stelle(s, von);
  return von;
}

/// Läuft vom [anlauf] zu Grummel, bis er gefunden ist. Der Wisch in seine
/// Richtung ist vorgemerkt.
void finde(LevelSession s, {double dt = 0.016, void Function()? jeBild}) {
  final von = anlauf(s);
  s
    ..steer(richtung(von, davor(s.plan)))
    ..steer(zuGrummel(s.plan));
  for (var i = 0; i < 100 && !s.versteck.gefunden; i++) {
    bild(s, dt);
    jeBild?.call();
  }
}
