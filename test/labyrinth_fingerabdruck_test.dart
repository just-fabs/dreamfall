import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fingerabdruck: Wände, Kristalle, Weg und Zeitlimit für 16 Level × 100
/// Seeds, ab Stufe 3 auch Tor-Reihe, Tor-Zellen und Sternchen.
///
/// Der Wert hat sich in Stufe 3a (1.7.0+28) absichtlich geändert: Jedes Level
/// besteht jetzt aus zwei Räumen mit einer Tor-Reihe; Abzweige überqueren sie
/// nicht, Kristalle liegen je Raum, und der Fingerabdruck deckt zusätzlich die
/// Tor-Felder und die Sternchen ab. Alter Wert (Stufe 1 und 2, `f174e62` bis
/// `2735bbc`): 698acf63dbae733e.
const _erwartet = '77914fa88cec7c8d';

int _fnv(int h, String s) {
  for (final u in s.codeUnits) {
    h = ((h ^ u) * 0x100000001b3) & 0xffffffffffffffff;
  }
  return h;
}

String fingerabdruck() {
  var h = 0xcbf29ce484222325;
  for (var level = 1; level <= 16; level++) {
    for (var s = 0; s < 100; s++) {
      final plan = LevelPlan.generate(level: level, seed: s * 7919 + 13);
      final m = plan.maze;
      final b = StringBuffer('L$level S$s ${m.width}x${m.height};');
      for (var y = 0; y < m.height; y++) {
        for (var x = 0; x < m.width; x++) {
          for (final d in Direction.values) {
            b.write(m.isOpen(Cell(x, y), d) ? '1' : '0');
          }
        }
      }
      b.write(';exit ${m.exit};');
      b.write('crystals ${plan.crystals};');
      b.write('route ${plan.route};');
      b.write('limit ${plan.timeLimit};');
      b.write('tor ${plan.torReihe} ${plan.torUnten} ${plan.torOben};');
      b.write('sternchen ${plan.sternchen};');
      h = _fnv(h, b.toString());
    }
  }
  return h.toRadixString(16).padLeft(16, '0');
}

void main() {
  test(
    'Fingerabdruck: Labyrinth, Kristalle, Weg, Zeitlimit, Tor, Sternchen',
    () {
      final ist = fingerabdruck();
      // ignore: avoid_print
      print('FINGERABDRUCK $ist');
      expect(ist, _erwartet);
    },
  );
}
