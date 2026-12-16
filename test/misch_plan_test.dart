import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/misch_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flutter_test/flutter_test.dart';

/// „Reihenfolge mischen“ (D28 Nachtrag 1, Punkt 7, und Nachtrag 4, Regel 2):
/// Zusagen als Test über Alter 4 bis 9 × 1000 Seeds × Durchlauf 0 bis 3 ×
/// `neueSpieleAb` leer, 1, 5, 13, 16 × `neuZuerst` A, B, C, für 0, 2, 3 und 4
/// neue Spiele (3 = Teil 2, Schritt 2: Spiegelbild im Topf). Die Funktion ist rein: Der Test braucht keine Oberfläche.

const _alter = [4, 5, 6, 7, 8, 9];
const _durchlaeufe = [0, 1, 2, 3];
const _abWerte = <int?>[null, 1, 5, 13, 16];
const _seeds = 1000;

/// Topf für [alter] mit den ersten [n] neuen Spielen (echte Enum-Werte).
/// Mit n = 0 ist es der Topf der zwölf alten Spiele (ohne Lichter/Wortraten
/// für kleine Kinder); sonst kommen die neuen Spiele dazu, auch wenn ihre
/// Oberfläche noch fehlt (die Funktion ist rein). Was seit Karte 5/7 schon
/// im echten Topf steht (Schattenbilder, Was passt nicht?), wird herausgenommen, damit kein
/// Spiel doppelt steht.
(List<MinigameType>, List<MinigameType>) _eingabe(int alter, int n) {
  final neu = neueMinigames.take(n).toList();
  final alt = [
    for (final t in minigamesFuerAlter(alter))
      if (!neueMinigames.contains(t)) t,
  ];
  return ([...alt, ...neu], neu);
}

int _seed(int i) => (i * 2654435761 + 12345) & 0x7FFFFFFF;

List<(MinigameType, MinigameType)> _plan(
  int alter,
  int n,
  int seed,
  int durchlauf,
  int? ab,
  NeuZuerst nz,
) {
  final (topf, neu) = _eingabe(alter, n);
  return mischPlan<MinigameType>(
    mischSeed: seed,
    durchlauf: durchlauf,
    topf: topf,
    neueSpiele: neu,
    neueSpieleAb: ab,
    neuZuerst: nz,
  );
}

/// Sammelt je Zusage Verstöße (erstes Gegenbeispiel) und gemessene Werte.
class _Messung {
  final verstoesse = <String, String>{};
  final zaehler = <String, int>{};
  int minAnzahl = 99;
  int maxAnzahl = 0;
  int plaene = 0;

  /// Größte Anzahl eines Spiels je Fall „Topf/neu/ab/Reihenfolge“.
  final maxJeFall = <String, int>{};

  void melde(String zusage, String beispiel) {
    zaehler[zusage] = (zaehler[zusage] ?? 0) + 1;
    verstoesse.putIfAbsent(zusage, () => beispiel);
  }
}

void _pruefe(
  _Messung m, {
  required int alter,
  required int n,
  required int seed,
  required int durchlauf,
  required int? ab,
  required NeuZuerst nz,
}) {
  final (topf, neu) = _eingabe(alter, n);
  final eingabe =
      'alter=$alter neu=$n seed=$seed durchlauf=$durchlauf '
      'ab=$ab nz=$nz';
  final plan = _plan(alter, n, seed, durchlauf, ab, nz);
  m.plaene++;
  // Gleiche Eingaben → gleicher Plan.
  final nochmal = _plan(alter, n, seed, durchlauf, ab, nz);
  if ('$plan' != '$nochmal') m.melde('gleiche Eingaben', eingabe);
  if (plan.length != 16) m.melde('16 Paare', eingabe);

  final anzahl = <MinigameType, int>{for (final t in topf) t: 0};
  for (var i = 0; i < plan.length; i++) {
    final (a, b) = plan[i];
    if (a == b) {
      m.melde('zwei verschiedene je Level', '$eingabe Level ${i + 1}');
    }
    if (i > 0) {
      final (c, d) = plan[i - 1];
      if ({a, b}.intersection({c, d}).isNotEmpty) {
        m.melde('nichts aus Level N in N+1', '$eingabe Level ${i + 1}');
      }
    }
    for (final t in [a, b]) {
      if (!anzahl.containsKey(t)) {
        m.melde('nur Spiele aus dem Topf', '$eingabe $t');
      } else {
        anzahl[t] = anzahl[t]! + 1;
      }
      if (t == MinigameType.wortraten && alter < 7) {
        m.melde('Wortraten erst ab 7', eingabe);
      }
      if (t == MinigameType.lichterAus && alter < 8) {
        m.melde('Lichter aus erst ab 8', eingabe);
      }
    }
  }
  for (final e in anzahl.entries) {
    if (e.value < m.minAnzahl) m.minAnzahl = e.value;
    if (e.value > m.maxAnzahl) m.maxAnzahl = e.value;
    if (e.value < 1) {
      m.melde('jedes Spiel mindestens einmal', '$eingabe ${e.key}');
    }
    final fall = 'topf=${topf.length} neu=$n ab=$ab nz=${nz.name}';
    if (e.value > (m.maxJeFall[fall] ?? 0)) m.maxJeFall[fall] = e.value;
    // D28 Nachtrag 6: höchstens viermal; höchstens dreimal, wenn der Topf
    // mindestens 11 Spiele hat und es keine Pflichtplätze gibt.
    if (e.value > 4) {
      m.melde('jedes Spiel höchstens viermal', '$eingabe ${e.key} ${e.value}×');
    }
    final keinePflicht = ab == null || nz == NeuZuerst.c || n == 0;
    if (topf.length >= 11 && keinePflicht && e.value > 3) {
      m.melde(
        'höchstens dreimal (Topf ≥ 11, keine Pflichtplätze)',
        '$eingabe ${e.key} ${e.value}×',
      );
    }
  }
  // Mit A und L0 ≤ 17 − n war nach den Pflicht-Leveln jedes neue Spiel dran.
  if (nz == NeuZuerst.a && ab != null && n > 0 && ab <= 17 - n) {
    final dran = {
      for (var i = ab - 1; i < ab - 1 + n; i++) ...[plan[i].$1, plan[i].$2],
    };
    for (final t in neu) {
      if (!dran.contains(t)) m.melde('A: jedes neue Spiel dran', '$eingabe $t');
    }
    // Pflichtplatz: zweites Rätsel neu, erstes ein bekanntes Spiel.
    for (var k = 0; k < n; k++) {
      final (a, b) = plan[ab - 1 + k];
      if (!neu.contains(b) || neu.contains(a)) {
        m.melde('A: Platz 2 neu, Platz 1 bekannt', '$eingabe Level ${ab + k}');
      }
    }
  }
  // B: je zwei neue in L0 (und L0 + 1 bei vier; bei drei im zweiten Level
  // nur eins).
  if (nz == NeuZuerst.b && ab != null && n > 0 && ab <= 17 - (n + 1) ~/ 2) {
    for (var k = 0; k < n; k += 2) {
      final (a, b) = plan[ab - 1 + k ~/ 2];
      // Bei ungerader Zahl (3 neue Spiele) hat das letzte Pflicht-Level nur
      // ein neues Spiel, auf Platz 2.
      final einzeln = k + 1 >= n;
      if ((!einzeln && !neu.contains(a)) || !neu.contains(b)) {
        m.melde(
          'B: zwei neue im Pflicht-Level',
          '$eingabe Level ${ab + k ~/ 2}',
        );
      }
    }
  }
}

_Messung _alles(int n) {
  final m = _Messung();
  for (final alter in _alter) {
    for (var s = 0; s < _seeds; s++) {
      for (final d in _durchlaeufe) {
        for (final ab in _abWerte) {
          for (final nz in NeuZuerst.values) {
            _pruefe(
              m,
              alter: alter,
              n: n,
              seed: _seed(s),
              durchlauf: d,
              ab: ab,
              nz: nz,
            );
          }
        }
      }
    }
  }
  return m;
}

/// Kleinste Zahl verschiedener Pläne unter 100 Paaren verschiedener Seeds
/// (sonst gleiche Eingaben).
int _kleinsteUnterschiede(int n) {
  var kleinste = 100;
  for (final alter in _alter) {
    for (final d in _durchlaeufe) {
      for (final ab in _abWerte) {
        for (final nz in NeuZuerst.values) {
          var anders = 0;
          for (var i = 0; i < 100; i++) {
            final a = _plan(alter, n, _seed(2 * i), d, ab, nz);
            final b = _plan(alter, n, _seed(2 * i + 1), d, ab, nz);
            if ('$a' != '$b') anders++;
          }
          if (anders < kleinste) kleinste = anders;
        }
      }
    }
  }
  return kleinste;
}

String _namen(List<(MinigameType, MinigameType)> p) =>
    p.map((e) => '${e.$1.name}+${e.$2.name}').join(' ');

/// Vier fest eingetragene Beispielpläne: ändert sich die Formel, schlägt
/// einer davon an. Gegengerechnet mit einer unabhängigen Python-Fassung.
/// Der vierte (Alter 4, Seed 99991) trifft das Streichen der Pflicht-Spiele
/// aus dem Vorrat (Formel Punkt 6): ohne Streichen stünde in Level 3 und 4
/// `sudoku+spiegel schatten+rechnen`, und der Plan wäre ein anderer.
final _beispiele =
    <
      ({
        String name,
        int seed,
        int durchlauf,
        int alter,
        int n,
        int? ab,
        NeuZuerst nz,
        String plan,
      })
    >[
      (
        name: 'ohne neue Spiele',
        seed: 954372411,
        durchlauf: 0,
        alter: 7,
        n: 0,
        ab: null,
        nz: NeuZuerst.a,
        plan: 'wasKommt+rohre spieluhr+logik wortraten+waage codeKnacker+memory sudoku+schiebepuzzle rechnen+waage spieluhr+wasKommt schiebepuzzle+wortraten rohre+codeKnacker rechnen+memory logik+sudoku rechnen+wasKommt sudoku+codeKnacker rohre+spieluhr wortraten+logik waage+schiebepuzzle',
      ),
      (
        name: 'zwei neue, A, ab Level 5',
        seed: 930444349,
        durchlauf: 2,
        alter: 8,
        n: 2,
        ab: 5,
        nz: NeuZuerst.a,
        plan: 'waage+memory rechnen+wasKommt schatten+spiegel sudoku+codeKnacker schiebepuzzle+schatten wortraten+spiegel spieluhr+lichterAus rohre+logik waage+spiegel schatten+codeKnacker memory+spieluhr wasKommt+lichterAus sudoku+logik wortraten+rechnen rohre+schiebepuzzle rechnen+wortraten',
      ),
      (
        name: 'vier neue, A, ab Level 13',
        seed: 620490092,
        durchlauf: 1,
        alter: 9,
        n: 4,
        ab: 13,
        nz: NeuZuerst.a,
        plan: 'spiegel+wortraten codeKnacker+logik schiebepuzzle+schatten memory+wasKommt rechnen+spieluhr lichterAus+rohre waage+sudoku sternbild+wasPasstNicht rohre+spiegel logik+wasPasstNicht sudoku+waage wasKommt+sternbild lichterAus+schatten memory+sternbild spieluhr+wasPasstNicht schiebepuzzle+spiegel',
      ),
      (
        name: 'zwei neue, A, ab Level 1, Alter 4 (Streichen aus dem Vorrat)',
        seed: 99991,
        durchlauf: 0,
        alter: 4,
        n: 2,
        ab: 1,
        nz: NeuZuerst.a,
        plan: 'wasKommt+spiegel logik+schatten sudoku+rechnen schiebepuzzle+spieluhr memory+waage codeKnacker+rohre logik+sudoku memory+rechnen wasKommt+schatten rohre+spieluhr schiebepuzzle+waage spiegel+codeKnacker wasKommt+logik codeKnacker+spiegel sudoku+schatten rechnen+spieluhr',
      ),
    ];

void main() {
  group('mischPlan: Zusagen aus Formel Punkt 7', () {
    for (final n in [0, 2, 3, 4]) {
      test('$n neue Spiele: alle Zusagen über den ganzen Raum', () {
        final m = _alles(n);
        // ignore: avoid_print
        print(
          'MESSUNG neu=$n Pläne=${m.plaene} '
          'Anzahl je Spiel min=${m.minAnzahl} max=${m.maxAnzahl} '
          'Verstöße=${m.zaehler}',
        );
        for (final e
            in (m.maxJeFall.entries.toList()
              ..sort((a, b) => a.key.compareTo(b.key)))) {
          // ignore: avoid_print
          print('MAX neu=$n ${e.key} → ${e.value}');
        }
        expect(m.plaene, 6 * _seeds * 4 * 5 * 3);
        expect(m.verstoesse, isEmpty, reason: '${m.zaehler}');
      }, timeout: const Timeout(Duration(minutes: 20)));

      test('$n neue Spiele: von 100 Paaren verschiedener mischSeed '
          'unterscheiden sich mindestens 95 Pläne', () {
        final k = _kleinsteUnterschiede(n);
        // ignore: avoid_print
        print('MESSUNG neu=$n kleinste Zahl verschiedener Pläne: $k von 100');
        expect(k, greaterThanOrEqualTo(95));
      }, timeout: const Timeout(Duration(minutes: 20)));
    }

    test('ohne neue Spiele gibt es keine Pflichtplätze', () {
      for (final nz in NeuZuerst.values) {
        for (final ab in [1, 5, 13, 16]) {
          for (var s = 0; s < 50; s++) {
            expect(
              _plan(8, 0, _seed(s), 1, ab, nz),
              _plan(8, 0, _seed(s), 1, null, nz),
            );
          }
        }
      }
    });
  });

  group('mischPlan: Beispielpläne (fest)', () {
    for (final b in _beispiele) {
      test(b.name, () {
        final p = _plan(b.alter, b.n, b.seed, b.durchlauf, b.ab, b.nz);
        expect(_namen(p), b.plan);
      });
    }
  });

  group('Mulberry32', () {
    test('bekannte Werte (Referenz: JS-Fassung von mulberry32)', () {
      // Startwert 1, gerechnet mit der Standard-Fassung von mulberry32.
      final r = Mulberry32(1, 0);
      expect([r.naechste(), r.naechste(), r.naechste()], _mulberryEins);
    });

    test('Startwert = mischSeed XOR (durchlauf × 0x9E3779B1) auf 32 Bit', () {
      final a = Mulberry32(0x1234ABCD ^ (3 * 0x9E3779B1) & 0xFFFFFFFF, 0);
      final b = Mulberry32(0x1234ABCD, 3);
      expect([a.naechste(), a.naechste()], [b.naechste(), b.naechste()]);
    });

    test('Fisher-Yates ergibt eine Umordnung ohne Verlust', () {
      final l = Mulberry32(7, 0).mische(List.generate(20, (i) => i));
      expect(l.toSet().length, 20);
      expect(l, isNot(List.generate(20, (i) => i)));
    });
  });

  group('verdrahtet in LevelPlan.typesForLevel', () {
    test('Level wiederholen → dieselben zwei Spiele (MG2-5-01)', () {
      for (final alter in _alter) {
        for (var level = 1; level <= 16; level++) {
          expect(
            LevelPlan.typesForLevel(level, 2, alter: alter, mischSeed: 77),
            LevelPlan.typesForLevel(level, 2, alter: alter, mischSeed: 77),
          );
        }
      }
    });

    test('„Nochmal träumen“ → anderer Plan möglich (MG2-5-05)', () {
      var anders = 0;
      var level1Anders = 0;
      for (var s = 0; s < 100; s++) {
        final a = [
          for (var l = 1; l <= 16; l++)
            LevelPlan.typesForLevel(l, 2, mischSeed: s, durchlauf: 0),
        ];
        final b = [
          for (var l = 1; l <= 16; l++)
            LevelPlan.typesForLevel(l, 2, mischSeed: s, durchlauf: 1),
        ];
        if ('$a' != '$b') anders++;
        if ('${a.first}' != '${b.first}') level1Anders++;
      }
      expect(anders, greaterThanOrEqualTo(95));
      // Level 1 ist nicht mehr fest „Rechenquiz + Memory“.
      expect(level1Anders, greaterThan(50));
    });

    test(
      'Alter: nie Wortraten unter 7, nie Lichter aus unter 8 (MG2-5-06)',
      () {
        for (final alter in _alter) {
          for (var s = 0; s < 200; s++) {
            for (var l = 1; l <= 16; l++) {
              final t = LevelPlan.typesForLevel(
                l,
                2,
                alter: alter,
                mischSeed: s,
              );
              if (alter < 7) expect(t, isNot(contains(MinigameType.wortraten)));
              if (alter < 8) {
                expect(t, isNot(contains(MinigameType.lichterAus)));
              }
            }
          }
        }
      },
    );

    test('Zwei Profile (verschiedener Seed) haben verschiedene Paare '
        '(MG2-5-07)', () {
      List<List<MinigameType>> reise(int s) => [
        for (var l = 1; l <= 16; l++)
          LevelPlan.typesForLevel(l, 2, mischSeed: s),
      ];
      expect('${reise(1)}', isNot('${reise(2)}'));
    });

    test('Ganze Reise: jedes Spiel des Topfs kommt vor (MG2-5-08)', () {
      for (final alter in _alter) {
        for (var s = 0; s < 200; s++) {
          final gesehen = {
            for (var l = 1; l <= 16; l++)
              ...LevelPlan.typesForLevel(l, 2, alter: alter, mischSeed: s),
          };
          expect(gesehen, containsAll(minigamesFuerAlter(alter)));
        }
      }
    });

    test('kein neues Spiel im Plan, solange es nicht im Topf ist', () {
      for (var s = 0; s < 200; s++) {
        for (var l = 1; l <= 16; l++) {
          final t = LevelPlan.typesForLevel(
            l,
            2,
            mischSeed: s,
            neueSpieleAb: 1 + s % 16,
          );
          expect(topfMinigames, containsAll(t));
        }
      }
    });
  });

  group('echter Topf (Teil 2, Schritt 4: alle 4 neuen Spiele Schattenbilder, '
      'Spiegelbild, Sternbild, Was passt nicht?; Regel 1 und 2 im Nachtrag 4)', () {
    const zwei = [
      MinigameType.schatten,
      MinigameType.spiegel,
      MinigameType.sternbild,
      MinigameType.wasPasstNicht,
    ];

    test('neueSpieleImTopf ist die Eingabe „neue Spiele“', () {
      expect(neueSpieleImTopf, zwei);
      for (final alter in _alter) {
        final topf = minigamesFuerAlter(alter);
        expect(topf, containsAll(zwei));
        expect(topf.where(neueSpieleImTopf.contains).length, 4);
      }
    });

    test('MG2-5-04: erstes Level nach dem Update enthält ein neues Spiel, '
        'nach den vier Pflicht-Leveln waren alle vier dran (Alter 4–9 × 300 '
        'Seeds × Durchlauf 0–3 × neueSpieleAb 1, 5, 13)', () {
      for (final alter in _alter) {
        for (var i = 0; i < 300; i++) {
          for (final d in _durchlaeufe) {
            for (final ab in const [1, 5, 13]) {
              List<MinigameType> level(int l) => LevelPlan.typesForLevel(
                l,
                2,
                alter: alter,
                mischSeed: _seed(i),
                durchlauf: d,
                neueSpieleAb: ab,
              );
              final wo = 'alter=$alter seed=$i durchlauf=$d ab=$ab';
              final erstes = level(ab);
              expect(
                erstes.where(zwei.contains).length,
                1,
                reason: '$wo: Level $ab hat genau ein neues Spiel (A)',
              );
              final gesehen = {
                ...erstes,
                ...level(ab + 1),
                ...level(ab + 2),
                ...level(ab + 3),
              };
              expect(
                gesehen,
                containsAll(zwei),
                reason: '$wo: nach vier Pflicht-Leveln alle vier dran',
              );
            }
          }
        }
      }
    });

    test('Gegenversuch MG2-5-04: ohne Pflichtplätze (neueSpieleAb leer) ist '
        'die Zusage nicht immer erfüllt', () {
      var ohneNeues = 0;
      for (final alter in _alter) {
        for (var i = 0; i < 300; i++) {
          final erstes = LevelPlan.typesForLevel(
            1,
            2,
            alter: alter,
            mischSeed: _seed(i),
          );
          if (!erstes.any(zwei.contains)) ohneNeues++;
        }
      }
      expect(ohneNeues, greaterThan(0));
    });

    test('neueSpieleAb 16: Level 16 hat ein neues Spiel, Level 1 bis 15 '
        'sind nicht vorgegeben', () {
      for (final alter in _alter) {
        for (var i = 0; i < 300; i++) {
          final l16 = LevelPlan.typesForLevel(
            16,
            2,
            alter: alter,
            mischSeed: _seed(i),
            neueSpieleAb: 16,
          );
          expect(l16.where(zwei.contains).length, 1);
        }
      }
    });

    test('mischPlan direkt mit dem echten Topf: Zusagen halten (alle 16 '
        'Level, jedes Spiel 1- bis 4-mal, nie dasselbe Spiel in zwei '
        'Leveln hintereinander)', () {
      for (final alter in _alter) {
        final topf = minigamesFuerAlter(alter);
        for (var i = 0; i < 200; i++) {
          for (final ab in const <int?>[null, 1, 5, 13, 16]) {
            final plan = mischPlan<MinigameType>(
              mischSeed: _seed(i),
              durchlauf: i % 4,
              topf: topf,
              neueSpiele: neueSpieleImTopf,
              neueSpieleAb: ab,
              neuZuerst: NeuZuerst.a,
            );
            final anzahl = <MinigameType, int>{for (final t in topf) t: 0};
            for (var l = 0; l < plan.length; l++) {
              final (a, b) = plan[l];
              expect(a, isNot(b));
              if (l > 0) {
                expect(
                  {a, b}.intersection({plan[l - 1].$1, plan[l - 1].$2}),
                  isEmpty,
                );
              }
              for (final t in [a, b]) {
                expect(anzahl.containsKey(t), isTrue, reason: '$t im Topf');
                anzahl[t] = anzahl[t]! + 1;
              }
            }
            for (final e in anzahl.entries) {
              expect(
                e.value,
                inInclusiveRange(1, 4),
                reason: 'alter=$alter seed=$i ab=$ab ${e.key.name}',
              );
            }
          }
        }
      }
    });
  });

  group('Labyrinth bleibt gleich (Regel 7)', () {
    test(
      'Wände, Kristalle, Weg, Sternchen, Tor gleich bei jedem Mischwert',
      () {
        for (var level = 1; level <= 16; level += 3) {
          for (var s = 0; s < 6; s++) {
            final a = LevelPlan.generate(level: level, seed: s * 7919 + 13);
            final b = LevelPlan.generate(
              level: level,
              seed: s * 7919 + 13,
              mischSeed: 5000 + s * 31,
              durchlauf: s,
            );
            expect(_ohneZeitlimit(b), _ohneZeitlimit(a));
          }
        }
      },
    );
  });
}

String _ohneZeitlimit(LevelPlan p) {
  final m = p.maze;
  final b = StringBuffer('${m.width}x${m.height};');
  for (var y = 0; y < m.height; y++) {
    for (var x = 0; x < m.width; x++) {
      for (final d in Direction.values) {
        b.write(m.isOpen(Cell(x, y), d) ? '1' : '0');
      }
    }
  }
  b.write('${m.exit};${p.crystals};${p.route};');
  b.write('${p.torReihe} ${p.torUnten} ${p.torOben};${p.sternchen}');
  return b.toString();
}

const _mulberryEins = <int>[2693262067, 11749833, 2265367787];
