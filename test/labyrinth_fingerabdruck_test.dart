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
///
/// Minispiele 2, Karte 3 (1.8.0+32): Das Zeitlimit hängt von den zwei
/// gezogenen Spielen ab und ändert sich deshalb absichtlich (alter Wert,
/// `main` `18d19de`: 77914fa88cec7c8d). Alles andere bleibt: der Wert ohne
/// Zeitlimit ist auf `main` `18d19de` und jetzt derselbe.
///
/// Minispiele 2, Karte 5/7: Schattenbilder kommt in den Topf, die Paare aus
/// `mischPlan` ändern sich, damit das Zeitlimit (Regel 7 erlaubt das). Alter
/// Wert (Karte 3, Topf ohne neue Spiele): 0c64fc44c9acbdb2. Der Wert ohne
/// Zeitlimit blieb dabei gleich.
///
/// Minispiele 2, Karte 7/7: Was passt nicht? kommt in den Topf, die Paare
/// aus `mischPlan` ändern sich wieder (Regel 7). Alter Wert (Karte 5):
/// -781f5a0ef6d219d4. Der Wert ohne Zeitlimit blieb gleich.
///
/// Minispiele 2, Teil 2, Karte 2/4: Spiegelbild kommt in den Topf, die Paare
/// aus `mischPlan` ändern sich wieder (Regel 7). Alter Wert (Karte 7/7):
/// 19ae806ef9b2b64d. Der Wert ohne Zeitlimit blieb gleich.
///
/// Minispiele 2, Teil 2, Karte 4/4: Sternbild kommt in den Topf (alle vier
/// neuen Spiele), die Paare aus `mischPlan` ändern sich wieder (Regel 7).
/// Alter Wert (Karte 2/4): -5463ef5dc6f1659c. Der Wert ohne Zeitlimit blieb
/// gleich (`-1a40d522f1572bb4`).
const _erwartet = '-2dd7922b49e1243c';

/// Wie [_erwartet], aber ohne das Zeitlimit; gemessen auf `b0a1dfa`
/// (gleicher Plan wie `main` `18d19de`) vor der Änderung.
const _erwartetOhneLimit = '-1a40d522f1572bb4';

int _fnv(int h, String s) {
  for (final u in s.codeUnits) {
    h = ((h ^ u) * 0x100000001b3) & 0xffffffffffffffff;
  }
  return h;
}

String fingerabdruck({bool mitLimit = true}) {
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
      if (mitLimit) b.write('limit ${plan.timeLimit};');
      b.write('tor ${plan.torReihe} ${plan.torUnten} ${plan.torOben};');
      b.write('sternchen ${plan.sternchen};');
      h = _fnv(h, b.toString());
    }
  }
  return h.toRadixString(16).padLeft(16, '0');
}

void main() {
  test('Fingerabdruck ohne Zeitlimit: gleich wie auf main 18d19de '
      '(Reihenfolge mischen ändert das Labyrinth nicht)', () {
    final ist = fingerabdruck(mitLimit: false);
    // ignore: avoid_print
    print('FINGERABDRUCK_OHNE_LIMIT $ist');
    expect(ist, _erwartetOhneLimit);
  });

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
