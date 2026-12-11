import 'dart:math';

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart' as rig;

// Stufe 3b: Tor-Zustand (L3-02, L3-07, L3-09, L3-10, L3-15, L3-16, L3-17),
// Stupser, Zufalls-Abbieger und die Prüfung des Zeitlimits mit Tor.

int _seed(int s) => s * 7919 + 13;

LevelSession _session({int level = 7, int seed = 1, bool aus = false}) =>
    LevelSession(
      LevelPlan.generate(level: level, seed: _seed(seed)),
      animationenAus: aus,
    );

/// Stellt die Figur auf eine Zelle (wie die anderen Tests).
void _setze(LevelSession s, Cell c) => s.mover
  ..cell = c
  ..moving = null
  ..progress = 0;

/// Löst Rätsel 1 (Kristall 1): t = 0 des Öffnens.
void _loeseRaetsel1(LevelSession s) {
  s.activePuzzle = s.plan.crystals.first;
  s.solvePuzzle();
}

/// Lässt [ms] Spielzeit in kleinen Schritten vergehen.
void _zeit(LevelSession s, double ms) {
  var rest = ms;
  while (rest > 0) {
    final d = min(rest, 16.0);
    s.update(d / 1000);
    rest -= d;
  }
}

void main() {
  group('Tor-Zustand', () {
    test('Neues Level: zu, Fortschritt leer', () {
      final s = _session();
      expect(s.hatTor, isTrue);
      expect(s.torZustand, TorZustand.zu);
      expect(s.torOeffnenMs, isNull);
      expect(s.torOffen, isFalse);
    });

    test(
      'L3-07/L3-15: zu → öffnet (t = 0) → offen ab 1400 ms, bleibt offen',
      () {
        final s = _session();
        _loeseRaetsel1(s);
        expect(s.torZustand, TorZustand.oeffnet);
        expect(s.torOeffnenMs, 0);
        _zeit(s, 700);
        expect(s.torZustand, TorZustand.oeffnet);
        expect(s.torOeffnenMs, closeTo(700, 1));
        _zeit(s, 690);
        expect(s.torZustand, TorZustand.oeffnet, reason: 'bei 1390 ms');
        _zeit(s, 20);
        expect(s.torZustand, TorZustand.offen, reason: 'bei 1410 ms');
        expect(s.torOeffnenMs, 1400);
        _zeit(s, 60000);
        expect(s.torZustand, TorZustand.offen);
      },
    );

    test('L3-17: „Animationen entfernen“: offen ab 1000 ms', () {
      final s = _session(aus: true);
      _loeseRaetsel1(s);
      _zeit(s, 990);
      expect(s.torZustand, TorZustand.oeffnet);
      _zeit(s, 20);
      expect(s.torZustand, TorZustand.offen);
      expect(s.torOeffnenMs, 1000);
    });

    test('Die Zeit steht bei Pause (Atemkarte) und bei offenem Minigame', () {
      final s = _session();
      _loeseRaetsel1(s);
      s.paused = true;
      _zeit(s, 5000);
      expect(s.torZustand, TorZustand.oeffnet);
      expect(s.torOeffnenMs, 0);
      s.paused = false;
      s.activePuzzle = s.plan.crystals.last;
      _zeit(s, 5000);
      expect(s.torOeffnenMs, 0, reason: 'Minigame offen: Zeit steht');
      s.activePuzzle = null;
      _zeit(s, 500);
      expect(s.torOeffnenMs, closeTo(500, 1));
    });

    test(
      'Nur Rätsel 1 öffnet das Tor; ein zweites Lösen startet nichts neu',
      () {
        final s = _session();
        s.activePuzzle = s.plan.crystals.last;
        s.solvePuzzle();
        expect(s.torZustand, TorZustand.zu);
        _loeseRaetsel1(s);
        _zeit(s, 500);
        s.activePuzzle = s.plan.crystals.last;
        s.solvePuzzle();
        expect(s.torOeffnenMs, closeTo(500, 1));
      },
    );

    test('L3-16: Neue Sitzung (Neustart) ist wieder zu', () {
      final s = _session();
      _loeseRaetsel1(s);
      _zeit(s, 2000);
      expect(s.torOffen, isTrue);
      final neu = LevelSession(
        LevelPlan.mitRaetselzeiten(s.plan, puzzleSeconds: s.plan.puzzleSeconds),
      );
      expect(neu.torZustand, TorZustand.zu);
      expect(neu.torOeffnenMs, isNull);
    });
  });

  group('Begehbarkeit', () {
    test('L3-02: Zu: Wisch nach oben bewegt die Figur auf torUnten nicht', () {
      final s = _session();
      final p = s.plan;
      _setze(s, p.torUnten);
      s.steer(Direction.up);
      expect(s.mover.isMoving, isFalse);
      _zeit(s, 1000);
      expect(s.mover.cell, p.torUnten);
      expect(s.mover.y, p.torUnten.y.toDouble());
    });

    test(
      'L3-09: Während des Öffnens: gesperrt, Steuerung und Nebel laufen',
      () {
        final s = _session();
        final p = s.plan;
        _loeseRaetsel1(s);
        // Steuerung: Figur läuft aus dem Start los.
        final erste = Direction.values.firstWhere(
          (d) => p.maze.isOpen(p.maze.start, d),
        );
        s.steer(erste);
        expect(s.mover.isMoving, isTrue);
        expect(s.started, isTrue);
        final nebel0 = s.fog.elapsed;
        _zeit(s, 400);
        expect(s.fog.elapsed, closeTo(nebel0 + 0.4, 0.02));
        expect(s.mover.isMoving || s.mover.cell != p.maze.start, isTrue);
        // Tor: noch zu (öffnet), die Figur kommt nicht durch.
        _setze(s, p.torUnten);
        expect(s.torZustand, TorZustand.oeffnet);
        s.steer(Direction.up);
        expect(s.mover.isMoving, isFalse);
      },
    );

    test('L3-02: Figur läuft auf torUnten zu und bleibt dort stehen', () {
      // Auch wenn dort ein seitlicher Gang abgeht: kein Abbiegen von selbst.
      for (var level = 1; level <= 16; level++) {
        final s = _session(level: level, seed: 3);
        final p = s.plan;
        final weg = p.maze.shortestPath(p.maze.start, p.torUnten);
        var i = 0;
        while (s.mover.cell != p.torUnten && i++ < 5000) {
          if (!s.mover.isMoving) {
            final jetzt = weg.indexOf(s.mover.cell);
            s.steer(Maze.directionTo(weg[jetzt], weg[jetzt + 1]));
          }
          s.update(0.05);
        }
        expect(s.mover.cell, p.torUnten, reason: 'Level $level');
        _zeit(s, 500);
        expect(s.mover.isMoving, isFalse, reason: 'Level $level: steht');
        expect(s.mover.cell, p.torUnten);
      }
    });

    test('L3-07: Ab 1400 ms geht die Figur durchs Tor, auch zurück', () {
      final s = _session();
      final p = s.plan;
      _loeseRaetsel1(s);
      _setze(s, p.torUnten);
      _zeit(s, 1410);
      expect(s.torOffen, isTrue);
      s.steer(Direction.up);
      expect(s.mover.isMoving, isTrue);
      _zeit(s, 300);
      expect(s.mover.cell.y > p.torReihe || s.mover.y > p.torReihe, isTrue);
      expect(s.torOffen, isTrue);
      expect(p.imUnterenRaum(p.torOben), isFalse);
    });
  });

  group('Wisch während „öffnet“ (RG-02)', () {
    /// Eine Richtung ohne Durchgang von der Kachel vor dem Tor.
    Direction wand(LevelSession s) => Direction.values.firstWhere(
      (d) => d != Direction.up && !s.plan.maze.isOpen(s.plan.torUnten, d),
    );

    test('Wisch zum Tor beim Öffnen wird vorgemerkt: Figur läuft bei offen '
        'los', () {
      final s = _session();
      _setze(s, s.plan.torUnten);
      _loeseRaetsel1(s);
      _zeit(s, 300);
      expect(s.torZustand, TorZustand.oeffnet);
      s.steer(Direction.up);
      expect(s.mover.isMoving, isFalse, reason: 'Tor noch nicht offen');
      _zeit(s, 1000); // 1300 ms
      expect(s.torOffen, isFalse);
      expect(s.mover.isMoving, isFalse);
      _zeit(s, 200); // 1500 ms
      expect(s.torOffen, isTrue);
      expect(s.mover.isMoving || s.mover.cell != s.plan.torUnten, isTrue);
      expect(s.mover.moving ?? Direction.up, Direction.up);
    });

    test('Ein anderer Wisch in der Zwischenzeit ersetzt den vorgemerkten', () {
      final s = _session();
      _setze(s, s.plan.torUnten);
      _loeseRaetsel1(s);
      _zeit(s, 300);
      s.steer(Direction.up);
      s.steer(wand(s)); // ersetzt: Wand, nichts passiert
      _zeit(s, 1500);
      expect(s.torOffen, isTrue);
      expect(s.mover.isMoving, isFalse);
      expect(s.mover.cell, s.plan.torUnten);
    });

    test('Ohne Wisch läuft die Figur nicht von selbst los', () {
      final s = _session();
      _setze(s, s.plan.torUnten);
      _loeseRaetsel1(s);
      _zeit(s, 1600);
      expect(s.torOffen, isTrue);
      expect(s.mover.isMoving, isFalse);
    });
  });

  group('Wisch im Anlauf zum Tor (RH-02)', () {
    /// Sucht einen Plan, in dem die Kachel vor dem Tor von unten
    /// ([vonUnten]) oder von der Seite erreichbar ist, und löst Rätsel 1,
    /// damit das Tor öffnet, während die Figur noch läuft. Gibt Sitzung,
    /// Startzelle und Laufrichtung zur Kachel zurück.
    (LevelSession, Cell, Direction) anlauf({required bool vonUnten}) {
      for (var seed = 1; seed < 200; seed++) {
        final s = _session(seed: seed);
        final u = s.plan.torUnten;
        for (final d in Direction.values) {
          if (d == Direction.up || !s.plan.maze.isOpen(u, d)) continue;
          if (vonUnten != (d == Direction.down)) continue;
          _loeseRaetsel1(s);
          return (s, s.plan.maze.neighbor(u, d), d.opposite);
        }
      }
      throw StateError('kein Plan mit diesem Zugang zur Kachel vor dem Tor');
    }

    for (final vonUnten in [true, false]) {
      final seite = vonUnten ? 'von unten' : 'von der Seite';
      test('Wisch nach oben im Anlauf ($seite): Figur läuft los, sobald das '
          'Tor offen ist', () {
        final (s, start, ein) = anlauf(vonUnten: vonUnten);
        _setze(s, start);
        s.steer(ein);
        _zeit(s, 16);
        s.steer(Direction.up); // Wisch auf dem letzten Stück
        _zeit(s, 400);
        expect(s.mover.cell, s.plan.torUnten);
        expect(s.mover.isMoving, isFalse, reason: 'wartet vor dem Tor');
        expect(s.torZustand, TorZustand.oeffnet);
        _zeit(s, 1200);
        expect(s.torOffen, isTrue);
        expect(
          s.mover.isMoving || s.mover.cell != s.plan.torUnten,
          isTrue,
          reason: 'der Wisch im Anlauf ging verloren',
        );
      });
    }

    test('Ohne Wisch im Anlauf bleibt die Figur vor dem Tor stehen', () {
      final (s, start, ein) = anlauf(vonUnten: false);
      _setze(s, start);
      s.steer(ein);
      _zeit(s, 400);
      expect(s.mover.cell, s.plan.torUnten);
      _zeit(s, 1500);
      expect(s.torOffen, isTrue);
      expect(s.mover.isMoving, isFalse);
      expect(s.mover.cell, s.plan.torUnten);
    });
  });

  group('Offenes Tor bleibt offen (RG-04)', () {
    test('„Animationen entfernen“ nach 1000 ms an → aus: bleibt offen', () {
      final s = _session(aus: true);
      _loeseRaetsel1(s);
      _zeit(s, 1100);
      expect(s.torOffen, isTrue);
      s.animationenAus = false; // Umschalten zwischen 1000 und 1400 ms
      _zeit(s, 16);
      expect(s.torZustand, TorZustand.offen);
      expect(s.torOffen, isTrue);
      expect(s.torOeffnenMs, greaterThanOrEqualTo(1400));
      _zeit(s, 1000);
      expect(s.torZustand, TorZustand.offen);
    });

    test(
      'Normal 1400 erreicht, dann „Animationen entfernen“: bleibt offen',
      () {
        final s = _session();
        _loeseRaetsel1(s);
        _zeit(s, 1450);
        expect(s.torOffen, isTrue);
        s.animationenAus = true;
        _zeit(s, 16);
        expect(s.torOffen, isTrue);
        s.animationenAus = false;
        _zeit(s, 16);
        expect(s.torOffen, isTrue);
      },
    );
  });

  group('Stupser', () {
    test('(a) Wisch Richtung Tor: erster, dann nicht erster', () {
      final s = _session();
      final log = <bool>[];
      s.onTorStupser = ({required erster}) => log.add(erster);
      _setze(s, s.plan.torUnten);
      s.steer(Direction.up);
      expect(log, [true]);
      s.steer(Direction.up);
      expect(log, [true, false]);
      expect(s.stupserAnzahl, 2);
    });

    test(
      'Kein Stupser: Wisch in andere Richtung, Tor nicht zu, andere Zelle',
      () {
        final s = _session();
        final log = <bool>[];
        s.onTorStupser = ({required erster}) => log.add(erster);
        _setze(s, s.plan.torUnten);
        s.steer(Direction.down);
        s.steer(Direction.left);
        expect(log, isEmpty);
        // Andere Zelle: Start, Wisch nach oben.
        _setze(s, s.plan.maze.start);
        s.steer(Direction.up);
        expect(log, isEmpty);
        // Tor öffnet: kein Stupser mehr, auch nicht nach 800 ms.
        _setze(s, s.plan.torUnten);
        _loeseRaetsel1(s);
        s.steer(Direction.up);
        _zeit(s, 1200);
        expect(log, isEmpty);
      },
    );

    test('(b) Steht ≥ 800 ms: ein Stupser, nicht in jedem Bild', () {
      final s = _session();
      final log = <bool>[];
      s.onTorStupser = ({required erster}) => log.add(erster);
      _setze(s, s.plan.torUnten);
      _zeit(s, 780);
      expect(log, isEmpty);
      _zeit(s, 40);
      expect(log, [true]);
      _zeit(s, 20000);
      expect(log, [true], reason: 'nicht in jedem Bild neu');
    });

    test('(b) Nach einem Wisch zählt die Wartezeit neu', () {
      final s = _session();
      final log = <bool>[];
      s.onTorStupser = ({required erster}) => log.add(erster);
      _setze(s, s.plan.torUnten);
      _zeit(s, 900);
      expect(log, [true]);
      s.steer(Direction.up); // (a) → zweiter Stupser
      expect(log, [true, false]);
      _zeit(s, 2000);
      expect(log, [true, false], reason: 'Stehzeit feuert nicht noch einmal');
    });

    test('RG-03: Wisch zum Tor, dann 2 s stehen = genau 1 Stupser', () {
      final s = _session();
      final log = <bool>[];
      s.onTorStupser = ({required erster}) => log.add(erster);
      _setze(s, s.plan.torUnten);
      s.steer(Direction.up);
      _zeit(s, 2000);
      expect(log, [true]);
      expect(s.stupserAnzahl, 1);
      // Neues Betreten: die Stehzeit-Regel gilt wieder.
      _setze(s, s.plan.maze.start);
      _zeit(s, 16);
      _setze(s, s.plan.torUnten);
      _zeit(s, 900);
      expect(log, [true, false]);
    });

    test('(b) Nach neuem Betreten der Zelle wieder möglich', () {
      final s = _session();
      final log = <bool>[];
      s.onTorStupser = ({required erster}) => log.add(erster);
      _setze(s, s.plan.torUnten);
      _zeit(s, 900);
      expect(log, [true]);
      // Weg und wieder da (zweite Zelle des Mover-Zustands).
      _setze(s, s.plan.maze.start);
      _zeit(s, 16);
      _setze(s, s.plan.torUnten);
      _zeit(s, 900);
      expect(log, [true, false]);
    });

    test('Bei Pause läuft die Wartezeit nicht', () {
      final s = _session();
      final log = <bool>[];
      s.onTorStupser = ({required erster}) => log.add(erster);
      _setze(s, s.plan.torUnten);
      s.paused = true;
      _zeit(s, 5000);
      s.steer(Direction.up);
      expect(log, isEmpty);
    });
  });

  group('Wegweiser-Ziel Tor (L3-15)', () {
    const k1 = Cell(2, 1), k2 = Cell(1, 12), tuer = Cell(2, 17);
    const tor = Cell(2, 8);
    WegweiserZiel ziel(Set<Cell> g, {bool unten = true, bool offen = false}) =>
        wegweiserZiel(
          kristalle: [k1, k2],
          geloest: g,
          tuer: tuer,
          torUnten: tor,
          torOffen: offen,
          figurImUnterenRaum: unten,
        );

    test('Kristall 1 → Tor → Kristall 2 → Tür', () {
      expect(ziel({}), const WegweiserZiel.kristall(k1, 1));
      expect(ziel({}, unten: false), const WegweiserZiel.kristall(k1, 1));
      final t = ziel({k1});
      expect(t.art, WegweiserArt.tor);
      expect(t.zelle, tor);
      expect(t.torOffen, isFalse);
      expect(ziel({k1}, offen: true).torOffen, isTrue);
      expect(ziel({k1}, unten: false), const WegweiserZiel.kristall(k2, 2));
      expect(ziel({k1, k2}), const WegweiserZiel.tuer(tuer));
      expect(ziel({k1, k2}, unten: false), const WegweiserZiel.tuer(tuer));
    });

    test('Ohne Tor bleibt es die Spalte „Stufe 2“', () {
      expect(
        wegweiserZiel(kristalle: [k1, k2], geloest: {k1}, tuer: tuer),
        const WegweiserZiel.kristall(k2, 2),
      );
    });

    test('Zu und offen sind dasselbe Ziel (kein Zielwechsel beim Öffnen)', () {
      expect(ziel({k1}), ziel({k1}, offen: true));
    });
  });

  group('Abbieger und Lösbarkeit', () {
    test(
      'Zufalls-Abbieger, 16 Level: kein Hänger, oben nur bei offenem Tor',
      () {
        var ueberTor = 0;
        for (var level = 1; level <= 16; level++) {
          for (var seed = 0; seed < 3; seed++) {
            final s = _session(level: level, seed: seed);
            final p = s.plan;
            final rng = Random(level * 100 + seed);
            var bewegt = 0.0, letzteY = 0.0;
            var oben = false;
            var raetselRest = 0.0;
            for (var i = 0; i < 6000 && s.status == LevelStatus.playing; i++) {
              if (s.activePuzzle != null) {
                raetselRest += 0.02;
                if (raetselRest >= 1.0) {
                  raetselRest = 0;
                  s.solvePuzzle();
                }
              } else if (!s.mover.isMoving || rng.nextInt(40) == 0) {
                // Gern nach oben (Richtung Tor), sonst zufällig.
                s.steer(
                  rng.nextInt(3) == 0
                      ? Direction.values[rng.nextInt(4)]
                      : Direction.up,
                );
              }
              s.update(0.02);
              if (!s.torOffen) {
                expect(
                  s.mover.y <= p.torReihe + 1e-9,
                  isTrue,
                  reason: 'Level $level Seed $seed: oben bei geschlossenem Tor',
                );
                expect(p.imUnterenRaum(s.mover.cell), isTrue);
              }
              if (s.mover.cell.y > p.torReihe) oben = true;
              bewegt += (s.mover.y - letzteY).abs();
              letzteY = s.mover.y;
            }
            expect(
              bewegt,
              greaterThan(0),
              reason: 'Level $level: Figur bewegt',
            );
            // Oben war die Figur nur, nachdem das Tor offen war.
            if (oben) {
              expect(
                s.torOffen,
                isTrue,
                reason: 'Level $level Seed $seed: oben, aber Tor nie offen',
              );
              ueberTor++;
            }
          }
        }
        // Der Abbieger kommt durchs offene Tor: nicht in jedem, aber in
        // vielen Läufen (sonst hinge die Figur vor dem Tor).
        expect(ueberTor, greaterThan(10));
      },
    );

    /// Fährt den geplanten Weg [plan.route] in der echten Sitzung: Rätsel in
    /// der eingeplanten Zeit, am Tor warten bis es offen ist. Gibt Status,
    /// Wartezeit am Tor und den engsten Abstand Nebelkante → Figur (Zellen)
    /// zurück.
    ({LevelStatus status, double wartezeit, double knapp}) fahre(
      LevelPlan plan, {
      double dt = 0.02,
    }) {
      final s = LevelSession(plan);
      final route = plan.route;
      var idx = 0;
      var raetsel = 0.0;
      var warte = 0.0;
      var knapp = double.infinity;
      for (var i = 0; i < 100000 && s.status == LevelStatus.playing; i++) {
        if (s.activePuzzle != null) {
          raetsel += dt;
          final k = plan.crystals.indexOf(s.activePuzzle!);
          if (raetsel >= plan.puzzleSeconds[k]) {
            raetsel = 0;
            s.solvePuzzle();
          }
        } else if (!s.mover.isMoving) {
          while (idx < route.length - 1 && route[idx] != s.mover.cell) {
            idx++;
          }
          if (idx < route.length - 1) {
            final n = route[idx + 1];
            final d = Direction.values.firstWhere(
              (d) => plan.maze.neighbor(s.mover.cell, d) == n,
            );
            if (s.mover.cell == plan.torUnten && !s.torOffen) warte += dt;
            s.steer(d);
          }
        }
        s.update(dt);
        if (s.started) {
          knapp = min(knapp, s.mover.y - s.fog.edge);
        }
      }
      return (status: s.status, wartezeit: warte, knapp: knapp);
    }

    test(
      'Echte Sitzung: Bot auf dem geplanten Weg gewinnt (16 Level × 6 Seeds)',
      () {
        var mitWarten = 0;
        for (var level = 1; level <= 16; level++) {
          for (var seed = 0; seed < 6; seed++) {
            final plan = LevelPlan.generate(level: level, seed: _seed(seed));
            final r = fahre(plan);
            expect(
              r.status,
              LevelStatus.won,
              reason: 'Level $level Seed ${_seed(seed)}',
            );
            if (r.wartezeit > 0) mitWarten++;
          }
        }
        // ignore: avoid_print
        print('Echte Sitzung: $mitWarten von 96 Läufen mussten am Tor warten');
      },
    );

    test('Zeitlimit: Bot in der echten Sitzung (steer/update) wird nie '
        'eingeholt (16 Level × 20 Seeds × 3 Gruselstufen)', () {
      var faelle = 0, mitWarten = 0;
      var maxWarte = 0.0;
      var minKnapp = double.infinity;
      String? schlechtester;
      final verloren = <String>[];
      for (final stufe in Gruselstufe.values) {
        for (var level = 1; level <= 16; level++) {
          for (var seed = 0; seed < 20; seed++) {
            final p = LevelPlan.generate(
              level: level,
              seed: _seed(seed),
              gruselstufe: stufe,
            );
            final r = fahre(p);
            final name = '$stufe L$level Seed ${_seed(seed)}';
            faelle++;
            if (r.wartezeit > 0) mitWarten++;
            maxWarte = max(maxWarte, r.wartezeit);
            if (r.knapp < minKnapp) {
              minKnapp = r.knapp;
              schlechtester = name;
            }
            if (r.status != LevelStatus.won) verloren.add(name);
          }
        }
      }
      // ignore: avoid_print
      print(
        'Bot-Prüfung (echte Sitzung): $faelle Fälle, davon $mitWarten mit '
        'Warten am Tor, längstes Warten ${maxWarte.toStringAsFixed(2)} s, '
        'engster Abstand ${minKnapp.toStringAsFixed(3)} Zellen '
        '($schlechtester), nicht gewonnen: ${verloren.length}',
      );
      expect(faelle, 960);
      expect(verloren, isEmpty);
    });
  });

  group('Am echten Neustart', () {
    testWidgets('L3-16: Nach „Nochmal“ ist das Tor wieder zu', (tester) async {
      rig.setView(tester);
      await tester.pumpWidget(
        DreamfallApp(
          seed: 13,
          startLevel: 5,
          setup: const PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
      _loeseRaetsel1(game.session);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(game.session.torOffen, isTrue);
      game.restartLevel();
      await tester.pump(const Duration(milliseconds: 32));
      expect(game.session.torZustand, TorZustand.zu);
      expect(game.session.torOeffnenMs, isNull);
    });
  });
}
