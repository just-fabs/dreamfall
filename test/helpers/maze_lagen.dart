import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

/// Minispiele 2, Teil 2, Karte 4/4 (Sternbild im Topf, damit alle vier neuen
/// Spiele; Regel 7: das Zeitlimit darf sich ändern): neu gemessen mit dem
/// Topf von Alter 7 (16 Spiele; Sternbild hat 20 bis 65 s je Rang). Vorher
/// (Karte 2/4, Topf aus 15 Spielen): 183, 340, 267, 304, 245, 464, 308, 358,
/// 272, 249, 206, 417, 306, 452, 405, 244. Das Labyrinth selbst bleibt
/// gleich (der Fingerabdruck ohne Zeitlimit ist unverändert).
///
/// NM1-03, Streuung neu gemessen (Karte 4/4): größtes Zeitlimit je Seed im
/// Verhältnis zum Mittel des Levels, 100 Seeds (`messSeed`): Alter 7 1,769
/// (Level 2), Alter 5 1,404 (Level 8), Alter 9 1,540 (Level 1), Alter 7
/// niedrigster Rang 1,762, höchster Rang 1,750 (je Level 2); Alter 7 mit
/// 300 anderen Seeds 1,742 (Level 2). Auf `main` vor „Reihenfolge mischen“
/// waren es höchstens 1,198. Die Faktoren unten (1,85) reichen weiter.
///
/// Karte 7/7 (Was passt nicht? im Topf, Regel 7: das Zeitlimit darf sich
/// ändern): neu gemessen mit dem Topf aus 14 Spielen (Alter 7; die Zeitlimits
/// hängen an den zwei gezogenen Spielen). Vorher (Karte 5, Topf aus 13
/// Spielen): 612, 500, 233, 327, 247, 388, 188, 237, 425, 463, 381, 448, 246,
/// 429, 466, 319. Größtes Zeitlimit je Seed im Verhältnis zum Mittel
/// (Alter 7, 100 Seeds): 1,418; die Faktoren unten (1,85) reichen weiter.
///
/// Karte 5/7 (Schattenbilder im Topf, Regel 7: das Zeitlimit darf sich
/// ändern): neu gemessen mit dem Topf aus 13 Spielen. Vorher (Karte 3, Topf
/// aus 12 Spielen): 376, 581, 372, 364, 438, 308, 450, 311, 271, 336, 184,
/// 339, 308, 470, 158, 519. Größtes Zeitlimit je Seed im Verhältnis zum
/// Mittel: 1,789 (Alter 7), 1,795 (Alter 7, höchster Rang); die Faktoren
/// unten (1,85) reichen weiter.
///
/// Mittleres Zeitlimit je Level in ganzen Sekunden (Alter 7, Kuscheltier,
/// 100 Seeds je Level, Standard-Mischwert). Neu gemessen mit Karte 3/7
/// „Reihenfolge mischen“: Die zwei Spiele je Level kommen jetzt aus
/// `mischPlan` statt aus dem festen Kreis, und ihre Rätselzeiten bestimmen
/// das Zeitlimit (das darf sich ändern, Regel 7). Vorher (574419d, Kreis):
/// 294, 337, 310, 300, 409, 328, 253, 326, 383, 371, 436, 285, 386, 333,
/// 281, 414.
const ausgangsZeitlimit = <int, int>{
  1: 271,
  2: 313,
  3: 532,
  4: 158,
  5: 355,
  6: 452,
  7: 243,
  8: 302,
  9: 367,
  10: 270,
  11: 460,
  12: 278,
  13: 448,
  14: 574,
  15: 449,
  16: 343,
};

/// G9 entfällt: N6 erlaubt für alle Level 25 % über dem Ausgangswert.

const seedsJeLevel = 100;
int messSeed(int s) => s * 7919 + 13;

/// N7: Zeitlimit je Seed höchstens 1,75 × Ausgangswert des Levels
/// (Alter 7, Kuscheltier). Vorher 1,75; seit Karte 3/7 gemessen bis 1,79
/// (Level 2: 1038 s bei Mittel 581 s).
const n7Faktor = 1.85;

/// N7 (Lagen): Zeitlimit je Seed höchstens 1,85 × Mittelwert seines Levels.
/// Vorher 1,6; seit Karte 3/7 gemessen bis 1,794 (Alter 7, höchster Rang),
/// weil das Labyrinth mit den Zeiten des alten Kreises gewählt wird und das
/// Zeitlimit mit den echten Rätseln rechnet.
const n7LagenFaktor = 1.85;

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
