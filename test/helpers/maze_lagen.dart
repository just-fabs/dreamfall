import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mittleres Zeitlimit je Level in ganzen Sekunden, gemessen auf 574419d
/// (Alter 7, Kuscheltier, 100 Seeds je Level). Stufe 1 darf es bewusst ändern.
const ausgangsZeitlimit = <int, int>{
  1: 294,
  2: 337,
  3: 310,
  4: 300,
  5: 409,
  6: 328,
  7: 253,
  8: 326,
  9: 383,
  10: 371,
  11: 436,
  12: 285,
  13: 386,
  14: 333,
  15: 281,
  16: 414,
};

/// G9 entfällt: N6 erlaubt für alle Level 25 % über dem Ausgangswert.

const seedsJeLevel = 100;
int messSeed(int s) => s * 7919 + 13;

/// N7: Zeitlimit je Seed höchstens 1,75 × Ausgangswert des Levels
/// (Alter 7, Kuscheltier). Level 7/8 zeigen einzelne Level bis 1,64.
const n7Faktor = 1.75;

/// N7 (Lagen): Zeitlimit je Seed höchstens 1,6 × Mittelwert seines Levels.
const n7LagenFaktor = 1.6;

/// N8: mittlere Zahl der Versuche der Kandidatensuche je Level.
const n8MaxMittel = 14;

/// N8, RM-02: auch der schlechteste Seed braucht höchstens so viele Versuche.
const n8MaxVersuche = 20;

/// Eine Lage: Alter und Rang, mit denen die Rätselzeit (und damit das
/// Zeitlimit) berechnet wird.
class Lage {
  const Lage(this.name, this.alter, [this.rangFor]);
  final String name;
  final int alter;
  final int Function(MinigameType)? rangFor;
}

final lagen = <Lage>[
  const Lage('Alter 5', 5),
  const Lage('Alter 7', 7),
  const Lage('Alter 9', 9),
  Lage('Alter 7, niedrigster Rang', 7, (_) => 0),
  Lage('Alter 7, höchster Rang', 7, (_) => rangMax),
];

/// Zeitlimits und Versuche je Level (Index 1–16) einer Lage, 100 Seeds.
class LagenMessung {
  LagenMessung(this.zeitlimits, this.versuche);
  final Map<int, List<double>> zeitlimits;
  final Map<int, List<int>> versuche;

  double mittelZeit(int level) =>
      zeitlimits[level]!.reduce((a, b) => a + b) / zeitlimits[level]!.length;
  double mittelVersuche(int level) =>
      versuche[level]!.reduce((a, b) => a + b) / versuche[level]!.length;
}

final messungen = <String, LagenMessung>{};

/// Misst eine Lage einmal pro Testlauf (die Tests teilen sich das Ergebnis).
LagenMessung messe(Lage lage) => messungen.putIfAbsent(lage.name, () {
  final zeit = <int, List<double>>{};
  final versuche = <int, List<int>>{};
  for (var level = 1; level <= 16; level++) {
    zeit[level] = [];
    versuche[level] = [];
    for (var s = 0; s < seedsJeLevel; s++) {
      final plan = LevelPlan.generate(
        level: level,
        seed: messSeed(s),
        alter: lage.alter,
        rangFor: lage.rangFor,
      );
      zeit[level]!.add(plan.timeLimit);
      versuche[level]!.add(plan.versuche);
    }
  }
  return LagenMessung(zeit, versuche);
});

String fmt(num v) => v.toStringAsFixed(1);

/// N8 und N7 (Lage) für die genannten Lagen. Jede Lage rechnet 1600 Pläne;
/// die Tests liegen auf mehrere Dateien verteilt, damit `flutter test` sie
/// parallel laufen lässt (die Messung dauert zusammen rund 100 s).
void lagenTests(List<String> namen) {
  for (final lage in lagen.where((l) => namen.contains(l.name))) {
    test('N8: Versuche der Kandidatensuche, ${lage.name}', () {
      final m = messe(lage);
      var maxVersuche = 0;
      for (var level = 1; level <= 16; level++) {
        final mx = m.versuche[level]!.reduce((a, b) => a > b ? a : b);
        if (mx > maxVersuche) maxVersuche = mx;
        expect(
          mx,
          lessThanOrEqualTo(n8MaxVersuche),
          reason: '${lage.name}, Level $level: N8 Maximum der Versuche $mx',
        );
        expect(
          m.mittelVersuche(level),
          lessThanOrEqualTo(n8MaxMittel),
          reason:
              '${lage.name}, Level $level: N8 Versuche im Mittel '
              '${fmt(m.mittelVersuche(level))}',
        );
      }
      // ignore: avoid_print
      print('N8 ${lage.name}: Versuche, Maximum über alle Level $maxVersuche');
      expect(
        maxVersuche,
        lessThanOrEqualTo(n8MaxVersuche),
        reason: '${lage.name}: N8 Maximum der Versuche je Seed',
      );
    });

    test('N7 (Lage): Zeitlimit je Seed ≤ 1,6 × Mittel, ${lage.name}', () {
      final m = messe(lage);
      for (var level = 1; level <= 16; level++) {
        final grenze = m.mittelZeit(level) * n7LagenFaktor;
        for (var s = 0; s < seedsJeLevel; s++) {
          expect(
            m.zeitlimits[level]![s],
            lessThanOrEqualTo(grenze),
            reason:
                '${lage.name}, Level $level, Seed ${messSeed(s)}: N7 zeitlimit '
                '${m.zeitlimits[level]![s]} (Mittel ${m.mittelZeit(level)})',
          );
        }
      }
    });
  }
}

/// RN-02: Seed, der auf 043cfce Zeitlimits von 730–3831 s ergab.
void festerFallTests(int alter) {
  for (final level in [13, 14, 15]) {
    test('Fester Fall: Level $level, Seed 533974919, Alter $alter', () {
      final lage = lagen.firstWhere((l) => l.name == 'Alter $alter');
      final mittel = messe(lage).mittelZeit(level);
      final plan = LevelPlan.generate(
        level: level,
        seed: 533974919,
        alter: alter,
      );
      expect(
        plan.timeLimit,
        lessThanOrEqualTo(mittel * n7LagenFaktor),
        reason: 'Zeitlimit ${plan.timeLimit}, Mittel des Levels $mittel',
      );
    });
  }
}

/// N7: Zeitlimit-Grenze bei 1000 weiteren Seeds je Level.
void n7WeitereSeedsTests(List<int> level) {
  test('N7: Zeitlimit-Grenze auch bei 1000 weiteren Seeds (Level '
      '${level.join(', ')})', () {
    for (final l in level) {
      for (var s = 0; s < 1000; s++) {
        final seed = s * 104723 + 7;
        final plan = LevelPlan.generate(level: l, seed: seed);
        expect(
          plan.timeLimit,
          lessThanOrEqualTo(ausgangsZeitlimit[l]! * n7Faktor),
          reason: 'Level $l, Seed $seed (N7 zeitlimit ${plan.timeLimit})',
        );
      }
    }
  });
}
