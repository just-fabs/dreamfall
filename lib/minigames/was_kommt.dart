import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Anzahl der Symbole, die Minigames zur Verfügung haben
/// (Mond, Stern, Wolke, Schaf, Herz, Pilz).
const symbolCount = 6;

/// Eine Aufgabe: die vollständige Reihe [sequence], die Lücken [gaps]
/// (Indizes, aufsteigend) und die Antwort-Symbole [options].
class MusterTask {
  const MusterTask(this.sequence, this.gaps, this.options);

  final List<int> sequence;
  final List<int> gaps;
  final List<int> options;

  /// Symbol, das in Lücke [k] gehört.
  int answerAt(int k) => sequence[gaps[k]];
}

/// Was kommt?: Symbol-Reihe ergänzen, 3 Aufgaben (ux-spec 8.7.2).
class MusterPuzzle extends Puzzle {
  MusterPuzzle._(this.rang, this.tasks);

  /// Muster-Bausteine je Rang (Buchstaben = Symbol-Plätze). R0–R3 mit
  /// Lücke am Ende, R4 mit Lücke in der Mitte. R5 (wachsende Muster) und R6
  /// (zwei verschränkte Folgen, 2 Lücken) werden eigens gebaut.
  static const templates = [
    ['AB'],
    ['AAB', 'ABB'],
    ['ABC', 'AAB', 'ABB'],
    ['AABB', 'ABAC'],
    ['ABCC', 'ABCB', 'ABBC'],
  ];

  /// Antworten je Rang: 3 (R0–R2), 4 (R3–R4), 5 (R5–R6).
  static const antworten = [3, 3, 3, 4, 4, 5, 5];

  factory MusterPuzzle.generate(int rang, Random rng) {
    final tasks = <MusterTask>[];
    final benutzt = <String>[];
    while (tasks.length < 3) {
      final MusterTask t;
      String key;
      if (rang <= 4) {
        final pool = templates[rang];
        key = pool[rng.nextInt(pool.length)];
        // Abwechslung: dasselbe Muster nicht zweimal direkt hintereinander,
        // außer es gibt nur eins.
        if (pool.length > 1 && benutzt.isNotEmpty && benutzt.last == key) {
          continue;
        }
        t = _periodisch(key, rang, rng);
      } else if (rang == 5) {
        key = 'wachsend';
        t = _wachsend(rng);
      } else {
        key = 'verschraenkt';
        t = _verschraenkt(rng);
      }
      tasks.add(t);
      benutzt.add(key);
    }
    return MusterPuzzle._(rang, tasks);
  }

  static List<int> _symbole(Random rng) =>
      List.generate(symbolCount, (i) => i)..shuffle(rng);

  static List<int> _optionen(
    Set<int> richtig,
    int rang,
    List<int> mischung,
    Random rng,
  ) {
    final opts = <int>{...richtig};
    for (final s in mischung) {
      if (opts.length >= antworten[rang]) break;
      opts.add(s);
    }
    return opts.toList()..shuffle(rng);
  }

  static MusterTask _periodisch(String t, int rang, Random rng) {
    final letters = t.split('').toSet().toList()..sort();
    final syms = _symbole(rng);
    final map = {
      for (var i = 0; i < letters.length; i++) letters[i]: syms[i],
    };
    final int len;
    final int gap;
    if (rang <= 3) {
      // Mindestens zwei volle Durchgänge plus Rest zeigen, Lücke am Ende.
      len = min(7, max(6, t.length * 2 - 1 + 1));
      gap = len - 1;
    } else {
      // Zwei Durchgänge, Lücke in der Mitte (nie vorn oder hinten).
      len = t.length * 2;
      gap = 2 + rng.nextInt(len - 4);
    }
    final seq = [for (var i = 0; i < len; i++) map[t[i % t.length]]!];
    return MusterTask(
      seq,
      [gap],
      _optionen({seq[gap]}, rang, [...map.values, ...syms], rng),
    );
  }

  /// A · AB · ABB · ABBB, eine Lücke mittendrin.
  static MusterTask _wachsend(Random rng) {
    final syms = _symbole(rng);
    final a = syms[0], b = syms[1];
    final seq = <int>[];
    for (var k = 0; k < 4; k++) {
      seq.add(a);
      for (var j = 0; j < k; j++) {
        seq.add(b);
      }
    }
    final gap = 3 + rng.nextInt(5);
    return MusterTask(
      seq,
      [gap],
      _optionen({seq[gap]}, 5, [a, b, ...syms], rng),
    );
  }

  /// Zwei verschränkte Folgen (A1 B1 A2 B2 …), je 3 Bilder im Kreis, zwei
  /// Lücken (eine in jeder Folge).
  static MusterTask _verschraenkt(Random rng) {
    final syms = _symbole(rng);
    final seq = [
      for (var i = 0; i < 10; i++)
        i.isEven ? syms[(i ~/ 2) % 3] : syms[3 + (i ~/ 2) % 3],
    ];
    final g1 = [6, 8][rng.nextInt(2)];
    final g2 = [7, 9][rng.nextInt(2)];
    final gaps = [g1, g2]..sort();
    return MusterTask(
      seq,
      gaps,
      _optionen({seq[g1], seq[g2]}, 6, syms, rng),
    );
  }

  @override
  MinigameType get type => MinigameType.wasKommt;
  @override
  final int rang;
  final List<MusterTask> tasks;
  int index = 0;

  /// Schon richtig beantwortete Lücken der aktuellen Aufgabe.
  int filled = 0;
  final Set<int> wrong = {};
  int _mistakes = 0;

  @override
  int get mistakes => _mistakes;

  MusterTask get current => tasks[min(index, tasks.length - 1)];

  /// Symbol, das in der nächsten offenen Lücke erwartet wird.
  int get expected => current.answerAt(min(filled, current.gaps.length - 1));

  /// Index (in der Reihe) der nächsten offenen Lücke.
  int get nextGap => current.gaps[min(filled, current.gaps.length - 1)];

  bool answer(int symbol) {
    if (solved || wrong.contains(symbol)) return false;
    if (symbol == expected) {
      filled++;
      wrong.clear();
      if (filled >= current.gaps.length) {
        index++;
        filled = 0;
      }
      return true;
    }
    wrong.add(symbol);
    _mistakes++;
    return false;
  }

  @override
  bool get solved => index >= tasks.length;

  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    index = tasks.length;
    filled = 0;
    wrong.clear();
    return true;
  }
}
