import 'package:dreamfall/core/aufgaben_plaetze.dart'
    show Laterne, laternenErlaubt;
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_wahl.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/aufgaben_plaetze.dart';
import 'helpers/maze_kennzahlen.dart' show oeffnungen;
import 'helpers/maze_lagen.dart' show messSeed;

/// Generator-Prüfpunkte der Aufgaben im Labyrinth (UX-Spec Teil 11), je 16
/// Level × 100 Seeds. Gegengeprüft wird mit der eigenen Suche aus
/// `helpers/aufgaben_plaetze.dart` und den Zahlen aus der Tabelle in 11.0,
/// nicht mit dem Code des Generators.

const _seeds = 100;

final _plaene = <int, List<LevelPlan>>{
  for (var level = 1; level <= 16; level++)
    level: [
      for (var s = 0; s < _seeds; s++)
        LevelPlan.generate(level: level, seed: messSeed(s)),
    ],
};

void _jeder(void Function(LevelPlan p, String wo) pruefe) {
  for (final MapEntry(key: level, value: plaene) in _plaene.entries) {
    for (final p in plaene) {
      pruefe(p, 'Level $level Seed ${p.seed}');
    }
  }
}

/// Die Pläne, die das Spiel nimmt.
final _gewaehlt = <LevelPlan>[
  for (var level = 1; level <= 16; level++)
    for (var s = 0; s < _seeds; s++) _wahl(level, messSeed(s)),
];

LevelPlan _wahl(int level, int seed) => waehleLevelPlan(
  ersterSeed: seed,
  erzeuge: (s) => LevelPlan.generate(level: level, seed: s),
);

/// Dinge in [p] an Plätzen, an denen sie nicht funktionieren.
({bool versteck, int amBett, int hinterTuer, int amKristall}) _falsch(
  LevelPlan p,
) => (
  versteck: p.versteck == ueberDemBett(p),
  amBett: p.schaefchen.where((c) => c == ueberDemBett(p)).length,
  hinterTuer: p.laternen.where((l) => hinterDerTuer(p, l.kreuzung)).length,
  amKristall: p.schaefchen
      .where(
        (c) => Direction.values.any(
          (d) =>
              p.maze.isOpen(c, d) && p.crystals.contains(p.maze.neighbor(c, d)),
        ),
      )
      .length,
);

bool _versteckErlaubt(Seitengang g) =>
    g.abstand == 0 && g.wandUnten && !g.hinterKristall2;

void main() {
  test('LA-01: Zahl und Lage der Schäfchen', () {
    _jeder((p, wo) {
      final a = AufgabenPlaetze(p);
      final breit = p.maze.width >= 4;
      final vorrat = a.schlafUnten.length + (breit ? a.schlafOben.length : 0);
      final soll = sollSchaefchen(p.level);
      expect(
        p.schaefchen,
        hasLength(vorrat < soll ? vorrat : soll),
        reason: wo,
      );
      expect(p.schaefchen.toSet(), hasLength(p.schaefchen.length), reason: wo);
      final frei = {for (final g in a.schlaf) g.ende: g};
      for (final c in p.schaefchen) {
        expect(frei[c], isNotNull, reason: '$wo: $c ist kein Seitengang');
        expect(frei[c]!.tiefe, inInclusiveRange(1, 3), reason: wo);
        expect(frei[c]!.abstand, lessThanOrEqualTo(2), reason: wo);
        expect(
          [
            p.maze.start,
            p.maze.exit,
            p.versteck,
            ...p.crystals,
            ...p.sternchen,
          ],
          isNot(contains(c)),
          reason: wo,
        );
        if (!breit) expect(p.imUnterenRaum(c), isTrue, reason: wo);
      }
    });
  });

  test('Die Zelle über dem Bett liegt wirklich direkt über dem gezeichneten '
      'Bett', () {
    final seiten = <bool>{};
    _jeder((p, wo) {
      final l = WorldLayout(p.maze), bett = l.bettOrt!;
      final (r, c) = l.cellTile(ueberDemBett(p));
      expect((bett.dx + 1, bett.dy), (l.tileX(c), l.tileY(r + 1)), reason: wo);
      expect(l.isFloor(r + 1, c), isFalse, reason: wo);
      expect(l.bettRechts, p.maze.torOben!.x == 0, reason: wo);
      seiten.add(l.bettRechts);
    });
    expect(seiten, {true, false});
  });

  test('LA-40, LA-01: Über dem Bett liegen nie Versteck oder Schäfchen', () {
    for (final p in _gewaehlt) {
      final f = _falsch(p), wo = 'Level ${p.level} Seed ${p.seed}';
      expect((f.versteck, f.amBett), (false, 0), reason: wo);
    }
    for (final p in [
      LevelPlan.generate(level: 4, seed: 270001),
      _wahl(4, 270001),
    ]) {
      expect(_falsch(p).versteck, isFalse, reason: 'Seed ${p.seed}');
    }
  });

  test('LA-20: Keine Laterne liegt hinter der Tür', () {
    for (final p in _gewaehlt) {
      final wo = 'Level ${p.level} Seed ${p.seed}';
      expect(_falsch(p).hinterTuer, 0, reason: wo);
    }
    for (final p in [
      LevelPlan.generate(level: 11, seed: 368417),
      _wahl(11, 368417),
    ]) {
      expect(_falsch(p).hinterTuer, 0, reason: 'Seed ${p.seed}');
      expect(p.laternen, hasLength(2));
    }
  });

  test('LA-04: Kein Schäfchen schläft direkt hinter einem Kristall', () {
    for (final p in _gewaehlt) {
      final wo = 'Level ${p.level} Seed ${p.seed}';
      expect(_falsch(p).amKristall, 0, reason: wo);
    }
  });

  test('Nach der Seed-Wahl: Zahl der Dinge an falschen Plätzen', () {
    var versteck = 0, amBett = 0, hinterTuer = 0, amKristall = 0;
    for (final p in _gewaehlt) {
      final f = _falsch(p);
      if (f.versteck) versteck++;
      amBett += f.amBett;
      hinterTuer += f.hinterTuer;
      amKristall += f.amKristall;
    }
    // ignore: avoid_print
    print(
      'Von ${_gewaehlt.length} Leveln: Verstecke über dem Bett $versteck, '
      'Schäfchen über dem Bett $amBett, Laternen hinter der Tür $hinterTuer, '
      'Schäfchen direkt hinter einem Kristall $amKristall',
    );
    expect((versteck, amBett, hinterTuer, amKristall), (0, 0, 0, 0));
  });

  test('Schäfchen liegen mindestens 2 Felder vom Start', () {
    _jeder((p, wo) {
      final abstand = p.maze.distancesFrom(p.maze.start);
      for (final c in p.schaefchen) {
        expect(abstand[c], greaterThanOrEqualTo(2), reason: wo);
      }
    });
  });

  test('LA-02: zwei freie Seitengänge unten → beide Schäfchen unten', () {
    var gezaehlt = 0;
    _jeder((p, wo) {
      if (sollSchaefchen(p.level) < 2) return;
      final unten = AufgabenPlaetze(p).schlafUnten.length;
      final ist = p.schaefchen.where(p.imUnterenRaum).length;
      expect(ist, unten >= 2 ? 2 : unten, reason: wo);
      if (unten >= 2) gezaehlt++;
    });
    expect(gezaehlt, greaterThan(900));
  });

  test('Ein Schäfchen oben nimmt zuerst Plätze, die kein Versteck sind', () {
    var gezaehlt = 0;
    _jeder((p, wo) {
      final oben = p.schaefchen.where((c) => !p.imUnterenRaum(c)).toSet();
      if (oben.isEmpty) return;
      final gaenge = AufgabenPlaetze(p).schlafOben;
      final andere = {
        for (final g in gaenge)
          if (!_versteckErlaubt(g)) g.ende,
      };
      if (andere.length < oben.length) {
        expect(oben.containsAll(andere), isTrue, reason: wo);
      } else {
        expect(andere.containsAll(oben), isTrue, reason: wo);
        gezaehlt++;
      }
    });
    expect(gezaehlt, greaterThan(0));
  });

  test('LA-20: Zahl und Lage der Laternen', () {
    _jeder((p, wo) {
      final a = AufgabenPlaetze(p);
      final soll = sollLaternen(p.level);
      expect(p.laternen, hasLength(a.laternen(soll).length), reason: wo);
      for (var i = 0; i < p.laternen.length; i++) {
        final c = p.laternen[i].kreuzung;
        expect(oeffnungen(p.maze, c), greaterThanOrEqualTo(3), reason: wo);
        expect(c.y, greaterThanOrEqualTo(2), reason: wo);
        expect(c.y, isNot(p.torReihe), reason: wo);
        expect(
          [p.maze.start, p.maze.exit, ...p.crystals],
          isNot(contains(c)),
          reason: wo,
        );
        expect(
          a.abstandZumWeg[c],
          i == 0 ? 0 : lessThanOrEqualTo(2),
          reason: wo,
        );
        if (i > 0) {
          expect(
            c.y - p.laternen[i - 1].kreuzung.y,
            greaterThanOrEqualTo(3),
            reason: wo,
          );
        }
      }
      if (p.laternen.length >= 2) {
        expect(
          {for (final l in p.laternen) p.imUnterenRaum(l.kreuzung)},
          {true, false},
          reason: '$wo: je Raum mindestens eine',
        );
      }
    });
  });

  test('LA-20: Die Wandkachel liegt schräg neben der Kreuzung, nie auf '
      'Boden, Tor-Pfosten oder Bett', () {
    _jeder((p, wo) {
      final l = WorldLayout(p.maze);
      final (tr, tc) = l.torKachel!;
      final bett = tc - 2 >= 0 ? (tr, tc - 2) : (tr, tc + 2);
      for (final laterne in p.laternen) {
        final (r, c) = laterne.wandkachel;
        final (kr, kc) = l.cellTile(laterne.kreuzung);
        expect(((r - kr).abs(), (c - kc).abs()), (1, 1), reason: wo);
        expect(r, inInclusiveRange(0, l.rows - 1), reason: wo);
        expect(c, inInclusiveRange(0, l.cols - 1), reason: wo);
        expect(l.isFloor(r, c), isFalse, reason: wo);
        expect([...l.pfosten, bett], isNot(contains((r, c))), reason: wo);
      }
    });
  });

  test('LA-20: Weitere Laternen stehen neben dem Weg, wenn es geht', () {
    _jeder((p, wo) {
      final n = p.laternen.length;
      if (n < 2) return;
      final a = AufgabenPlaetze(p);
      int neben(Iterable<Cell> l) =>
          l.where((c) => a.abstandZumWeg[c]! > 0).length;
      // Alle erlaubten Mengen gleicher Größe durchgehen.
      var meiste = 0;
      void suche(int ab, List<Cell> bisher) {
        if (bisher.length == n) {
          final raeume = {for (final c in bisher) p.imUnterenRaum(c)};
          if (raeume.length == 2 && neben(bisher) > meiste) {
            meiste = neben(bisher);
          }
          return;
        }
        for (var i = ab; i < a.kreuzungen.length; i++) {
          final c = a.kreuzungen[i];
          final geht = bisher.isEmpty
              ? a.abstandZumWeg[c] == 0
              : c.y - bisher.last.y >= 3;
          if (geht) suche(i + 1, [...bisher, c]);
        }
      }

      suche(0, const []);
      expect(
        neben([for (final l in p.laternen) l.kreuzung]),
        meiste,
        reason: wo,
      );
    });
  });

  test('LA-40: Versteck im oberen Raum, Wand darunter, vor Kristall 2 zu '
      'erreichen, am liebsten mit Knick', () {
    _jeder((p, wo) {
      if (p.level < 4) {
        expect(p.versteck, isNull, reason: wo);
        return;
      }
      final moeglich = {
        for (final g in AufgabenPlaetze(p).freiOben)
          if (_versteckErlaubt(g) && !p.schaefchen.contains(g.ende)) g.ende: g,
      };
      final v = p.versteck;
      if (moeglich.isEmpty) {
        expect(v, isNull, reason: wo);
        return;
      }
      expect(moeglich.keys, contains(v), reason: wo);
      expect(p.imUnterenRaum(v!), isFalse, reason: wo);
      expect(p.maze.isOpen(v, Direction.down), isFalse, reason: wo);
      expect(
        p.maze.shortestPath(p.maze.start, v),
        isNot(contains(p.crystals[1])),
        reason: wo,
      );
      // Gerade heißt: Ende und Abzweig liegen in derselben Reihe oder Spalte.
      bool knick(Seitengang g) =>
          g.ende.x != g.abzweig.x && g.ende.y != g.abzweig.y ||
          (g.ende.x - g.abzweig.x).abs() + (g.ende.y - g.abzweig.y).abs() !=
              g.tiefe;
      if (moeglich.values.any(knick)) {
        expect(knick(moeglich[v]!), isTrue, reason: '$wo: Knick bevorzugt');
      }
    });
  });

  test('LA-60: je Sackgasse höchstens ein Ding', () {
    // Dass die Sternchen dieselben sind wie vorher, belegt der Fingerabdruck
    // (`labyrinth_fingerabdruck_test.dart`).
    _jeder((p, wo) {
      final dinge = [...p.sternchen, ...p.schaefchen, ?p.versteck];
      expect(dinge.toSet(), hasLength(dinge.length), reason: wo);
      expect(
        LevelPlan.geeigneteSackgassen(p.maze, p.crystals),
        containsAll(dinge),
        reason: wo,
      );
    });
  });

  test('LA-61: Höchstgewinn höchstens 15 % des Zeitlimits', () {
    _jeder((p, wo) {
      final reihen = gewinnReihen(
        laternen: p.laternen.length,
        schaefchenAmTor: p.schaefchen.where(p.imUnterenRaum).length,
        verstecke: p.versteck == null ? 0 : 1,
      );
      // Eine Reihe dauert Zeitlimit ÷ Höhe, der Anteil ist Reihen ÷ Höhe.
      expect(reihen / p.maze.height, lessThanOrEqualTo(0.15), reason: wo);
    });
    // Mehr Dinge als erlaubt: eine Laterne weniger. In den echten Leveln
    // kommt das nicht vor, darum hier mit einem kleineren Labyrinth.
    expect(laternenErlaubt(level: 7, hoehe: 18, andere: 3), 2);
    expect(laternenErlaubt(level: 7, hoehe: 15, andere: 3), 1);
    expect(laternenErlaubt(level: 7, hoehe: 10, andere: 3), 0);
  });

  test('LA-62: Zeitlimit hängt nicht an den Aufgaben', () {
    // Der Wert je Seed steht im Fingerabdruck-Test. Hier: Das Limit folgt
    // allein aus Weg und Rätselzeiten.
    _jeder((p, wo) {
      final q = LevelPlan.mitRaetselzeiten(p, puzzleSeconds: p.puzzleSeconds);
      expect(q.timeLimit, closeTo(p.timeLimit, 1e-9), reason: wo);
    });
  });

  test('LA-72: Einführung über die 16 Level', () {
    var schaf = 99, laterne = 99, versteck = 99;
    _jeder((p, wo) {
      if (p.schaefchen.isNotEmpty && p.level < schaf) schaf = p.level;
      if (p.laternen.isNotEmpty && p.level < laterne) laterne = p.level;
      if (p.versteck != null && p.level < versteck) versteck = p.level;
    });
    expect((laterne, schaf, versteck), (2, 3, 4));
  });

  test('Gleicher Seed, gleiche Plätze, auch mit neuen Rätselzeiten '
      '(LA-01, LA-20, LA-40)', () {
    _jeder((p, wo) {
      final neu = LevelPlan.generate(level: p.level, seed: p.seed);
      final wieder = LevelPlan.mitRaetselzeiten(
        p,
        puzzleSeconds: [for (final s in p.puzzleSeconds) s + 5],
      );
      for (final q in [neu, wieder]) {
        expect(q.schaefchen, p.schaefchen, reason: wo);
        expect(q.versteck, p.versteck, reason: wo);
        expect(q.laternen, p.laternen, reason: wo);
        expect(q.fehlendeDinge, p.fehlendeDinge, reason: wo);
      }
    });
    expect(
      const Laterne(Cell(1, 2), (3, 4)),
      isNot(const Laterne(Cell(1, 2), (3, 2))),
    );
  });
}
