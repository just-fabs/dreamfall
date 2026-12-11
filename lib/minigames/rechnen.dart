import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

enum Rechenart { plus, minus, mal }

class RechenTask {
  const RechenTask(this.a, this.b, this.op, this.options, this.pictures);

  final int a;
  final int b;
  final Rechenart op;
  final List<int> options;

  /// Monde und Sterne zum Abzählen (R0–R2).
  final bool pictures;

  bool get plus => op == Rechenart.plus;

  int get answer => switch (op) {
    Rechenart.plus => a + b,
    Rechenart.minus => a - b,
    Rechenart.mal => a * b,
  };

  String get text => '$a${switch (op) {
    Rechenart.plus => '+',
    Rechenart.minus => '-',
    Rechenart.mal => 'x',
  }}$b=?';
}

/// Parameter eines Rangs (ux-spec 8.7.2, Rechenquiz).
class RechenRang {
  const RechenRang({
    required this.zahlenraum,
    required this.minus,
    required this.bilder,
    this.uebergang = Uebergang.egal,
    this.mal = Malreihen.keine,
  });

  /// Größte Zahl in Aufgabe und Ergebnis.
  final int zahlenraum;
  final bool minus;
  final bool bilder;
  final Uebergang uebergang;
  final Malreihen mal;
}

/// Zehnerübergang: Pflicht, verboten oder egal.
enum Uebergang { egal, mit, ohne }

enum Malreihen { keine, zweiFuenfZehn, klein }

/// Rechenquiz: 3 Aufgaben, je 4 Antwort-Knöpfe (ux-spec 8.7.2).
class RechenPuzzle extends Puzzle {
  RechenPuzzle._(this.rang, this.tasks);

  /// R0 Plus bis 5 · R1 Plus bis 10 · R2 Plus/Minus bis 10 (alle mit Bildern)
  /// · R3 bis 20 mit Zehnerübergang · R4 bis 100 ohne Übergang · R5 bis 100
  /// mit Übergang + Einmaleins 2/5/10 · R6 gemischt, kleines Einmaleins.
  static const tabelle = [
    RechenRang(zahlenraum: 5, minus: false, bilder: true),
    RechenRang(zahlenraum: 10, minus: false, bilder: true),
    RechenRang(zahlenraum: 10, minus: true, bilder: true),
    RechenRang(
      zahlenraum: 20,
      minus: true,
      bilder: false,
      uebergang: Uebergang.mit,
    ),
    RechenRang(
      zahlenraum: 100,
      minus: true,
      bilder: false,
      uebergang: Uebergang.ohne,
    ),
    RechenRang(
      zahlenraum: 100,
      minus: true,
      bilder: false,
      uebergang: Uebergang.mit,
      mal: Malreihen.zweiFuenfZehn,
    ),
    RechenRang(
      zahlenraum: 100,
      minus: true,
      bilder: false,
      mal: Malreihen.klein,
    ),
  ];

  /// Hat die Rechnung `a ± b` einen Zehnerübergang (Einer überlaufen/unter-
  /// laufen)? Beispiel: 8 + 7, 17 − 8, 47 + 8.
  static bool hatUebergang(int a, int b, Rechenart op) => switch (op) {
    Rechenart.plus => a % 10 + b % 10 >= 10,
    Rechenart.minus => a % 10 < b % 10,
    Rechenart.mal => false,
  };

  factory RechenPuzzle.generate(int rang, Random rng) {
    final cfg = tabelle[rang];
    final tasks = <RechenTask>[];
    while (tasks.length < 3) {
      final t = _aufgabe(cfg, rang, rng);
      if (tasks.any((x) => x.text == t.text)) continue;
      tasks.add(t);
    }
    return RechenPuzzle._(rang, tasks);
  }

  static RechenTask _aufgabe(RechenRang cfg, int rang, Random rng) {
    final max = cfg.zahlenraum;
    while (true) {
      Rechenart op;
      if (cfg.mal != Malreihen.keine && rng.nextInt(3) == 0) {
        op = Rechenart.mal;
      } else if (cfg.minus && rng.nextBool()) {
        op = Rechenart.minus;
      } else {
        op = Rechenart.plus;
      }
      int a, b;
      switch (op) {
        case Rechenart.mal:
          final faktoren = cfg.mal == Malreihen.klein
              ? [2, 3, 4, 5, 6, 7, 8, 9]
              : [2, 5, 10];
          a = 2 + rng.nextInt(9);
          b = faktoren[rng.nextInt(faktoren.length)];
          if (rng.nextBool()) (a, b) = (b, a);
          if (a * b > 100 || a == 1 || b == 1) continue;
        case Rechenart.plus:
          a = 1 + rng.nextInt(max - 1);
          b = 1 + rng.nextInt(max - a);
        case Rechenart.minus:
          a = 2 + rng.nextInt(max - 1);
          b = 1 + rng.nextInt(a - 1);
      }
      if (op != Rechenart.mal) {
        final u = hatUebergang(a, b, op);
        if (cfg.uebergang == Uebergang.ohne && u) continue;
        // Mit Übergang: die meisten, nicht alle Aufgaben (14 + 5 gibt es auch).
        if (cfg.uebergang == Uebergang.mit && !u && rng.nextInt(4) != 0) {
          continue;
        }
        // Ab R3 keine Mini-Aufgaben wie 1 + 1.
        if (rang >= 3 && a < 3 && b < 3) continue;
        // Ab R4 mindestens zweistellig (47 + 8, nicht 3 + 4).
        if (rang >= 4 && a < 10) continue;
      }
      final answer = switch (op) {
        Rechenart.plus => a + b,
        Rechenart.minus => a - b,
        Rechenart.mal => a * b,
      };
      return RechenTask(a, b, op, _antworten(answer, rang, rng), cfg.bilder);
    }
  }

  /// R0–R3 ±1, ±2, ±3; ab R4 zusätzlich typische Fehler (Zehner vergessen:
  /// ±10).
  static List<int> _antworten(int answer, int rang, Random rng) {
    final opts = <int>{answer};
    final deltas = rang >= 4
        ? ([1, -1, 2, -2, 10, -10, 10, -10]..shuffle(rng))
        : ([1, -1, 2, -2, 3, -3]..shuffle(rng));
    for (final d in deltas) {
      if (opts.length == 4) break;
      final v = answer + d;
      if (v >= 0) opts.add(v);
    }
    // Notfall (kleine Ergebnisse): mit +1, +2 … auffüllen.
    for (var d = 1; opts.length < 4; d++) {
      opts.add(answer + d);
    }
    return opts.toList()..shuffle(rng);
  }

  @override
  MinigameType get type => MinigameType.rechnen;
  @override
  final int rang;
  final List<RechenTask> tasks;
  int index = 0;

  /// Falsch getippte Antworten der aktuellen Aufgabe (ausgegraut).
  final Set<int> wrong = {};
  int _mistakes = 0;

  @override
  int get mistakes => _mistakes;

  RechenTask get current => tasks[min(index, tasks.length - 1)];

  bool answer(int value) {
    if (solved || wrong.contains(value)) return false;
    if (value == current.answer) {
      index++;
      wrong.clear();
      return true;
    }
    wrong.add(value);
    _mistakes++;
    return false;
  }

  @override
  bool get solved => index >= tasks.length;

  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    index = tasks.length;
    wrong.clear();
    return true;
  }
}
