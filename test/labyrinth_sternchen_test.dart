import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

int _seed(int s) => s * 7919 + 13;

/// Unabhängig von `LevelPlan.geeigneteSackgassen` gezählt.
List<Cell> _geeignet(LevelPlan p) {
  final m = p.maze;
  final r = <Cell>[];
  // Zellen, die vom Start aus ohne die Ausgangszelle zu erreichen sind.
  final da = <Cell>{m.start};
  final stapel = [m.start];
  while (stapel.isNotEmpty) {
    final c = stapel.removeLast();
    for (final d in Direction.values) {
      final n = m.neighbor(c, d);
      if (m.isOpen(c, d) && n != m.exit && da.add(n)) stapel.add(n);
    }
  }
  for (var y = 0; y < m.height; y++) {
    for (var x = 0; x < m.width; x++) {
      final c = Cell(x, y);
      final offen = Direction.values.where((d) => m.isOpen(c, d)).length;
      final abstand = (x - m.start.x).abs() + (y - m.start.y).abs();
      if (offen == 1 &&
          da.contains(c) &&
          c != m.start &&
          c != m.exit &&
          !p.crystals.contains(c) &&
          abstand >= 2) {
        r.add(c);
      }
    }
  }
  return r;
}

void main() {
  test('L2-09: Anzahl = min(2, ⌈K/2⌉), nie über 2, bei K ≥ 1 mindestens 1', () {
    final verteilung = <int, int>{};
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 100; s++) {
        final p = LevelPlan.generate(level: level, seed: _seed(s));
        final k = _geeignet(p).length;
        final n = p.sternchen.length;
        final reason = 'Level $level, Seed ${_seed(s)}, K=$k';
        // Stufe 3: Haben beide Räume geeignete Sackgassen, gibt es je Raum
        // genau eines (also 2); sonst gilt die Regel min(2, ⌈K/2⌉).
        final g = p.torReihe;
        final beide =
            _geeignet(p).any((c) => c.y <= g) &&
            _geeignet(p).any((c) => c.y > g);
        expect(
          n,
          k == 0
              ? 0
              : beide
              ? 2
              : (k + 1) ~/ 2 < 2
              ? (k + 1) ~/ 2
              : 2,
          reason: reason,
        );
        expect(n, lessThanOrEqualTo(2), reason: reason);
        if (k >= 1) expect(n, greaterThanOrEqualTo(1), reason: reason);
        verteilung[n] = (verteilung[n] ?? 0) + 1;
      }
    }
    // ignore: avoid_print
    print('L2-09 Verteilung Sternchen je Level (Anzahl → Fälle): $verteilung');
    expect(verteilung[2], isNotNull, reason: 'es gibt Level mit 2 Sternchen');
  });

  test(
    'L2-10: nur geeignete Sackgassen, nie Start/Kristall/Tür, ohne Dopplung',
    () {
      for (var level = 1; level <= 16; level++) {
        for (var s = 0; s < 100; s++) {
          final p = LevelPlan.generate(level: level, seed: _seed(s));
          final ok = _geeignet(p);
          final reason = 'Level $level, Seed ${_seed(s)}';
          expect(
            p.sternchen.toSet().length,
            p.sternchen.length,
            reason: reason,
          );
          for (final c in p.sternchen) {
            expect(ok, contains(c), reason: reason);
            expect(c, isNot(p.maze.start), reason: reason);
            expect(c, isNot(p.maze.exit), reason: reason);
            expect(p.crystals, isNot(contains(c)), reason: reason);
          }
        }
      }
    },
  );

  test('L2-10: gleicher Seed ergibt gleiche Plätze', () {
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 20; s++) {
        final a = LevelPlan.generate(level: level, seed: _seed(s));
        final b = LevelPlan.generate(level: level, seed: _seed(s));
        expect(b.sternchen, a.sternchen, reason: 'Level $level, Seed $s');
      }
    }
  });

  test('Sackgassen mit Tiefe ≥ 2 kommen zuerst', () {
    // Wenn es mindestens so viele tiefe wie gewünschte Plätze gibt, ist keine
    // flache Sackgasse dabei. Tiefe unabhängig gezählt.
    int tiefe(Maze m, Cell ende) {
      var vor = ende;
      var jetzt = ende;
      for (var t = 1; ; t++) {
        final weiter = [
          for (final d in Direction.values)
            if (m.isOpen(jetzt, d) && m.neighbor(jetzt, d) != vor)
              m.neighbor(jetzt, d),
        ];
        if (weiter.isEmpty) return t;
        vor = jetzt;
        jetzt = weiter.first;
        final off = Direction.values.where((d) => m.isOpen(jetzt, d)).length;
        if (off >= 3) return t;
      }
    }

    var geprueft = 0;
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 100; s++) {
        final p = LevelPlan.generate(level: level, seed: _seed(s));
        final tiefe2 = [
          for (final c in _geeignet(p))
            if (tiefe(p.maze, c) >= 2) c,
        ];
        final g = p.torReihe;
        final alle = _geeignet(p);
        final beide = alle.any((c) => c.y <= g) && alle.any((c) => c.y > g);
        if (beide) {
          // Je Raum: gibt es dort eine tiefe Sackgasse, ist das Sternchen
          // eine tiefe.
          for (final unten in [true, false]) {
            final raum = [
              for (final c in tiefe2)
                if ((c.y <= g) == unten) c,
            ];
            if (raum.isEmpty) continue;
            geprueft++;
            final stern = p.sternchen.singleWhere((c) => (c.y <= g) == unten);
            expect(raum, contains(stern), reason: 'Level $level, Seed $s');
          }
        } else if (tiefe2.length >= p.sternchen.length) {
          geprueft++;
          for (final c in p.sternchen) {
            expect(tiefe2, contains(c), reason: 'Level $level, Seed $s');
          }
        }
      }
    }
    expect(geprueft, greaterThan(0));
  });

  test('V1: kein Sternchen hinter dem Ausgang (16 Level × 300 Seeds)', () {
    var sternchen = 0;
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 300; s++) {
        final p = LevelPlan.generate(level: level, seed: s * 15485863 + 3);
        for (final c in p.sternchen) {
          sternchen++;
          expect(
            p.maze.shortestPath(p.maze.start, c),
            isNot(contains(p.maze.exit)),
            reason: 'Level $level, Seed $s, Sternchen $c',
          );
        }
      }
    }
    expect(sternchen, greaterThan(9000));
  });
}
