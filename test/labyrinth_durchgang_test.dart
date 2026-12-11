import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ein Level mit zwei Sternchen (Seed fest, Level 5).
LevelSession _session({int level = 5, int seed = 13}) {
  final plan = LevelPlan.generate(level: level, seed: seed);
  expect(plan.sternchen.length, 2, reason: 'Testlevel braucht 2 Sternchen');
  return LevelSession(plan);
}

/// Läuft Zelle für Zelle zu [ziel]; Rätsel werden sofort gelöst.
void _laufe(LevelSession s, Cell ziel) {
  var schutz = 0;
  while (s.mover.cell != ziel && schutz++ < 5000) {
    if (s.activePuzzle != null) s.solvePuzzle();
    // Stufe 3: Vor dem geschlossenen Tor wird Rätsel 1 abgekürzt gelöst.
    if (s.mover.cell == s.plan.torUnten && !s.torOffen && s.solved.isEmpty) {
      s.activePuzzle = s.plan.crystals.first;
      s.solvePuzzle();
    }
    if (!s.mover.isMoving) {
      final weg = s.plan.maze.shortestPath(s.mover.cell, ziel);
      s.steer(Maze.directionTo(weg[0], weg[1]));
    }
    s.update(0.05);
  }
  expect(s.mover.cell, ziel);
}

/// Nebelkante auf [kante] Zellen-Einheiten stellen.
void _nebelBis(LevelSession s, double kante) {
  s.fog.elapsed = (kante + 1) * s.plan.timeLimit / s.plan.maze.height;
}

void main() {
  group('Spur (L2-06, L2-07)', () {
    test('Strecke ist ungerichtet', () {
      const a = Cell(1, 2);
      const b = Cell(1, 3);
      expect(Strecke(a, b), Strecke(b, a));
      expect({Strecke(a, b), Strecke(b, a)}.length, 1);
    });

    test('Start-, Kristall- und Tür-Zelle sind ohne Körner markiert', () {
      final s = _session();
      expect(s.ohneKoerner, contains(s.plan.maze.start));
      expect(s.ohneKoerner, contains(s.plan.maze.exit));
      for (final c in s.plan.crystals) {
        expect(s.ohneKoerner, contains(c));
      }
      expect(s.ohneKoerner.length, 2 + s.plan.crystals.length);
    });

    test('besuchte Strecken: jede einmal, hin und zurück zählt einmal', () {
      final s = _session();
      expect(s.spur, isEmpty);
      final ziel = s.plan.sternchen.first;
      _laufe(s, ziel);
      final weg = s.plan.maze.shortestPath(s.plan.maze.start, ziel);
      final erwartet = {
        for (var i = 1; i < weg.length; i++) Strecke(weg[i - 1], weg[i]),
      };
      expect(s.spur, containsAll(erwartet));
      // Zurück zur nächsten Kreuzung (dort bleibt die Figur stehen) und
      // wieder hin: dieselben Strecken, also nichts Neues.
      final kreuzung = weg.reversed
          .skip(1)
          .firstWhere(
            (c) =>
                Direction.values
                    .where((d) => s.plan.maze.isOpen(c, d))
                    .length >=
                3,
          );
      final vorher = s.spur.length;
      _laufe(s, kreuzung);
      _laufe(s, ziel);
      expect(s.spur.length, vorher, reason: 'nichts doppelt');
    });

    test('jede Strecke verbindet zwei Nachbarzellen', () {
      final s = _session();
      _laufe(s, s.plan.sternchen.last);
      for (final st in s.spur) {
        expect((st.a.x - st.b.x).abs() + (st.a.y - st.b.y).abs(), 1);
      }
    });

    test('Spur verweht unter dem Nebel und kommt nicht zurück', () {
      final s = _session();
      // Das höhere Sternchen (mit Tor liegt je eines in jedem Raum).
      _laufe(s, s.plan.sternchen.reduce((a, b) => a.y >= b.y ? a : b));
      final davor = s.spur.toSet();
      // Nur Strecken, die ganz unter der Kante liegen, verschwinden.
      final hoechste = s.mover.cell.y;
      expect(hoechste, greaterThanOrEqualTo(3));
      _nebelBis(s, 1.5);
      s.update(0);
      expect(s.status, LevelStatus.playing);
      final ueber = {
        for (final st in davor)
          if (st.a.y > 1 || st.b.y > 1) st,
      };
      final unter = davor.difference(ueber);
      expect(unter, isNotEmpty, reason: 'Test muss etwas verwehen lassen');
      expect(s.spur, ueber);
      for (final st in unter) {
        expect(s.spur, isNot(contains(st)));
      }
      // Lichtstoß: nichts kommt zurück.
      s.fog.pushBack(s.plan.timeLimit);
      s.update(0);
      expect(s.spur, ueber);
    });

    test(
      'Strecke über der Kante bleibt, auch wenn eine Zelle darunter liegt',
      () {
        final s = _session();
        _laufe(s, s.plan.sternchen.first);
        final grenz = [
          for (final st in s.spur)
            if (st.a.y == 1 && st.b.y == 2) st,
        ];
        if (grenz.isEmpty) return; // Lage ohne Strecke zwischen Reihe 1 und 2
        _nebelBis(s, 1.5);
        s.update(0);
        expect(s.spur, containsAll(grenz));
      },
    );
  });

  group('Sternchen einsammeln (L2-18, L2-19, L2-20)', () {
    test('Weg ans Sternchen sammelt es, genau einmal', () {
      final s = _session();
      final erstes = s.plan.sternchen.first;
      expect(s.sternchenGefunden, 0);
      _laufe(s, erstes);
      expect(s.gefunden, {erstes});
      expect(s.sternchenGefunden, 1);
      _laufe(s, s.plan.maze.start);
      _laufe(s, erstes);
      expect(s.sternchenGefunden, 1, reason: 'zweites Mal zählt nicht');
    });

    test('Zähler steht höchstens auf 2', () {
      final s = _session();
      var gemeldet = 0;
      s.onSternchenGefunden = (_) => gemeldet++;
      for (final c in s.plan.sternchen) {
        _laufe(s, c);
      }
      expect(s.sternchenGefunden, 2);
      expect(s.sammleSternchen(s.plan.sternchen.first), isFalse);
      expect(s.sammleSternchen(const Cell(99, 99)), isFalse);
      expect(s.sternchenGefunden, lessThanOrEqualTo(LevelPlan.maxSternchen));
      expect(gemeldet, 2);
    });

    test('Nur Sternchen-Plätze zählen', () {
      final s = _session();
      expect(s.sammleSternchen(s.plan.maze.start), isFalse);
      expect(s.sternchenGefunden, 0);
    });

    test('unter dem Nebel nicht sammelbar, nach Lichtstoß wieder', () {
      final s = _session();
      final stern = s.plan.sternchen.first;
      _nebelBis(s, stern.y.toDouble() + 0.5);
      expect(s.unterNebel(stern), isTrue);
      expect(s.sichtbareSternchen, isNot(contains(stern)));
      expect(s.sammleSternchen(stern), isFalse);
      expect(s.sternchenGefunden, 0);
      // Lichtstoß schiebt den Nebel zurück: das Sternchen liegt wieder da.
      s.fog.pushBack(s.plan.timeLimit);
      expect(s.unterNebel(stern), isFalse);
      expect(s.sichtbareSternchen, contains(stern));
      expect(s.sammleSternchen(stern), isTrue);
      expect(s.sternchenGefunden, 1);
    });

    test('Nebel verdeckt ein Sternchen: es geht nicht verloren', () {
      final s = _session();
      final stern = s.plan.sternchen.first;
      _nebelBis(s, stern.y.toDouble() + 0.5);
      s.update(0);
      expect(s.sternchenGefunden, 0);
      s.fog.pushBack(s.plan.timeLimit);
      expect(s.plan.sternchen, contains(stern));
      expect(s.sammleSternchen(stern), isTrue);
    });

    test('nach Sieg oder Einholen wird nichts mehr gesammelt', () {
      final s = _session();
      s.status = LevelStatus.caught;
      expect(s.sammleSternchen(s.plan.sternchen.first), isFalse);
    });
  });
}
