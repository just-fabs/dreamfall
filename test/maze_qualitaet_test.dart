import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/maze_kennzahlen.dart';
import 'helpers/maze_lagen.dart';

/// Alle Wände als Text: je Zelle und Richtung offen (1) oder zu (0).
String waende(LevelPlan plan) {
  final m = plan.maze;
  final b = StringBuffer();
  for (var y = 0; y < m.height; y++) {
    for (var x = 0; x < m.width; x++) {
      for (final d in Direction.values) {
        b.write(m.isOpen(Cell(x, y), d) ? '1' : '0');
      }
    }
  }
  return b.toString();
}

void main() {
  test('Messlatte: Labyrinth-Qualität Level 1–16', () {
    final tabelle = StringBuffer();
    for (var level = 1; level <= 16; level++) {
      final liste = <MazeKennzahlen>[];
      for (var s = 0; s < seedsJeLevel; s++) {
        final seed = messSeed(s);
        final plan = LevelPlan.generate(level: level, seed: seed);
        final reason = 'Level $level, Seed $seed';
        final maze = plan.maze;

        final dist = maze.distancesFrom(maze.start);
        expect(dist.length, maze.width * maze.height, reason: reason);
        expect(dist.containsKey(maze.exit), isTrue, reason: reason);

        expect(
          plan.crystals.toSet().length,
          plan.crystals.length,
          reason: reason,
        );
        expect(plan.crystals, isNot(contains(maze.start)), reason: reason);
        expect(plan.crystals, isNot(contains(maze.exit)), reason: reason);

        expect(
          dist[plan.crystals[0]]!,
          greaterThanOrEqualTo(4),
          reason: '$reason (G5: Weg Start → Kristall 1)',
        );

        final k = kennzahlen(plan);
        expect(k.zeitlimit, greaterThan(0), reason: reason);

        // G1: kurze Sackgassen.
        expect(
          k.abseitsTiefe,
          lessThanOrEqualTo(level <= 8 ? 3 : 4),
          reason: '$reason (G1 abseitsTiefe)',
        );
        // G2: nicht lange zurück Richtung Nebel.
        expect(
          k.abwaertsAmStueck,
          lessThanOrEqualTo(2),
          reason: '$reason (G2 abwaertsAmStueck)',
        );
        // T1 (L3-01): genau eine Verbindung über die Tor-Reihe, und sie
        // liegt zwischen torUnten und torOben; Kristall 1 unten, Kristall 2
        // und Ausgang oben.
        final g = plan.torReihe;
        expect(
          verbindungenUeberTorReihe(plan),
          1,
          reason: '$reason (T1 Verbindungen über die Tor-Reihe)',
        );
        expect(plan.torUnten.y, g, reason: '$reason (T1 torUnten)');
        expect(plan.torOben.y, g + 1, reason: '$reason (T1 torOben)');
        expect(
          plan.torOben.x,
          plan.torUnten.x,
          reason: '$reason (T1 senkrecht)',
        );
        expect(
          maze.isOpen(plan.torUnten, Direction.up),
          isTrue,
          reason: '$reason (T1 Tor-Verbindung offen)',
        );
        expect(
          plan.crystals[0].y,
          lessThanOrEqualTo(g),
          reason: '$reason (T1 K1)',
        );
        expect(plan.crystals[1].y, greaterThan(g), reason: '$reason (T1 K2)');
        expect(maze.exit.y, greaterThan(g), reason: '$reason (T1 Ausgang)');
        // T2: Kristall 1 höchstens 4 Reihen unter der Tor-Reihe.
        expect(
          g - plan.crystals[0].y,
          lessThanOrEqualTo(4),
          reason: '$reason (T2 Kristall 1 unter der Tor-Reihe)',
        );
        // T3: beide Räume mindestens 3 Reihen hoch.
        expect(g + 1, greaterThanOrEqualTo(3), reason: '$reason (T3 unten)');
        expect(
          maze.height - 1 - g,
          greaterThanOrEqualTo(3),
          reason: '$reason (T3 oben)',
        );
        // T4: der geplante Weg überquert die Tor-Reihe genau einmal.
        expect(
          wegUeberquerungenTorReihe(plan),
          1,
          reason: '$reason (T4 Überquerungen)',
        );
        // Sternchen: höchstens 1 je Raum, wenn beide Räume geeignete
        // Sackgassen haben; torUnten/torOben sind keine Plätze.
        final geeignet = LevelPlan.geeigneteSackgassen(maze, plan.crystals);
        final beide =
            geeignet.any((c) => c.y <= g) && geeignet.any((c) => c.y > g);
        if (beide) {
          expect(
            plan.sternchen.where((c) => c.y <= g).length,
            1,
            reason: '$reason (Sternchen unten)',
          );
          expect(
            plan.sternchen.where((c) => c.y > g).length,
            1,
            reason: '$reason (Sternchen oben)',
          );
        }
        expect(plan.sternchen, isNot(contains(plan.torUnten)), reason: reason);
        expect(plan.sternchen, isNot(contains(plan.torOben)), reason: reason);
        // G3: Kristall 1 unten, Kristall 2 oben.
        expect(
          k.kristallY[0],
          lessThan(maze.height / 2),
          reason: '$reason (G3 Kristall 1)',
        );
        expect(
          k.kristallY[1],
          greaterThanOrEqualTo(maze.height / 2),
          reason: '$reason (G3 Kristall 2)',
        );
        // G4: Kristalle 1–3 Felder neben dem direkten Weg.
        final abseits = maze.distancesFromMainPath();
        for (final c in plan.crystals) {
          expect(abseits[c], inInclusiveRange(1, 3), reason: '$reason (G4 $c)');
        }
        // N4: keine lange Gerade auf dem Weg.
        expect(
          k.laengsteGerade,
          lessThanOrEqualTo(6),
          reason: '$reason (N4 laengsteGerade)',
        );
        // N5: ab Level 7 mindestens ein Abzweig, der sich noch teilt.
        if (level >= 7) {
          expect(
            k.verzweigteAbzweige,
            greaterThanOrEqualTo(1),
            reason: '$reason (N5 verzweigteAbzweige)',
          );
        }
        // G6: Labyrinth ohne Rundwege (genau Zellen − 1 Durchgänge).
        final zellen = maze.width * maze.height;
        expect(k.durchgaenge, zellen - 1, reason: '$reason (G6 durchgaenge)');
        // N7: kein Ausreißer beim Zeitlimit.
        expect(
          k.zeitlimit,
          lessThanOrEqualTo(ausgangsZeitlimit[level]! * n7Faktor),
          reason: '$reason (N7 zeitlimit ${k.zeitlimit})',
        );
        // G7: gleicher Seed ergibt dasselbe Labyrinth samt Kristallen, Weg
        // und Zeitlimit.
        final zweiter = LevelPlan.generate(level: level, seed: seed);
        expect(kennzahlen(zweiter), k, reason: '$reason (G7 Kennzahlen)');
        expect(waende(zweiter), waende(plan), reason: '$reason (G7 Wände)');
        expect(
          zweiter.crystals,
          plan.crystals,
          reason: '$reason (G7 Kristalle)',
        );
        expect(zweiter.route, plan.route, reason: '$reason (G7 Weg)');
        expect(zweiter.timeLimit, plan.timeLimit, reason: '$reason (G7 Zeit)');
        liste.add(k);
      }

      final namen = liste.first.werte.keys.toList();
      final teile = <String>[];
      final mittel = <String, double>{};
      for (final n in namen) {
        final vs = [for (final k in liste) k.werte[n]!];
        final m = vs.reduce((a, b) => a + b) / vs.length;
        final mx = vs.reduce((a, b) => a > b ? a : b);
        mittel[n] = m;
        teile.add('$n ${fmt(m)}/${fmt(mx)}');
      }
      final kristallMittel = [
        for (var i = 0; i < liste.first.kristallY.length; i++)
          fmt(
            liste.map((k) => k.kristallY[i]).reduce((a, b) => a + b) /
                liste.length,
          ),
      ];
      final zeile =
          'L${level.toString().padLeft(2)} (Mittel/Max): ${teile.join(' | ')}'
          ' | kristallY(Mittel) $kristallMittel';
      printOnFailure(zeile);
      tabelle.writeln(zeile);

      // N1: mehr reine Gangfelder (Figur läuft von selbst durch).
      expect(
        mittel['gangAnteil']!,
        greaterThanOrEqualTo(0.55),
        reason: 'Level $level: N1 gangAnteil ${mittel['gangAnteil']}',
      );
      // N2: Weg mindestens so lang wie auf main, mit Reserve: Für Level 7–12
      // 2,4 statt 2,5 (RH-01; kleinster Block von 100 Seeds in 30 Blöcken:
      // 51,99 bei Level 10 gegen 50,4, 56,85 bei Level 12 gegen 55,2).
      final minWeg = level <= 6 ? 2.0 : (level <= 12 ? 2.4 : 2.9);
      expect(
        mittel['wegLaenge']!,
        greaterThanOrEqualTo(minWeg * (11 + level)),
        reason: 'Level $level: N2 wegLaenge ${mittel['wegLaenge']}',
      );
      // N3: wenige, aber vorhandene Entscheidungen auf dem Weg.
      final (minKr, maxKr) = level <= 6
          ? (4, 8)
          : (level <= 12 ? (7, 13) : (10, 16));
      expect(
        mittel['kreuzungenAufWeg']!,
        inInclusiveRange(minKr, maxKr),
        reason:
            'Level $level: N3 kreuzungenAufWeg ${mittel['kreuzungenAufWeg']}',
      );
      // N6: Zeitlimit im Mittel höchstens 25 % über dem Ausgangswert.
      // Ausnahme Level 7 und 8: höchstens 130 % (seit Stufe 1: Kristall 1
      // unten kostet Zeit; G3 hält ihn in der unteren Hälfte, dort bestimmt
      // der Nebel das Zeitlimit).
      final zeitGrenze =
          ausgangsZeitlimit[level]! * (level == 7 || level == 8 ? 1.30 : 1.25);
      expect(
        mittel['zeitlimit']!,
        lessThanOrEqualTo(zeitGrenze),
        reason: 'Level $level: N6 mittleres Zeitlimit ${mittel['zeitlimit']}',
      );
    }
    // ignore: avoid_print
    print('Kennzahlen je Level, $seedsJeLevel Seeds:\n$tabelle');
  });
}
