import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Ein Bild-Hinweis: Bewohner [item] wohnt (nicht) im Haus [house].
class LogikClue {
  const LogikClue(this.item, this.house, {required this.equal});

  final int item;
  final int house;
  final bool equal;
}

/// „Wer wohnt wo?“: Bewohner (Mond, Stern, Wolke, Schaf) und farbige
/// Häuser. Bild-Hinweise ohne Lesetext. Immer genau eine Lösung.
class LogikPuzzle extends Puzzle {
  LogikPuzzle._(this.rang, this.solution, this.clues)
    : placed = List.filled(solution.length, null);

  /// Alterskurve (ux-spec 8.7.2): Bewohner 3 · 3 · 3 · 4 · 4 · 4 · 5; Hinweise
  /// gemischt (= und ≠) oder nur ≠; [extra] überzählige Hinweise bleiben
  /// stehen („mehrere“ bzw. „reichlich“), sonst werden alle überflüssigen
  /// gestrichen („minimal“).
  static const tabelle = [
    (n: 3, nurUngleich: false, extra: 2),
    (n: 3, nurUngleich: false, extra: 0),
    (n: 3, nurUngleich: true, extra: 0),
    (n: 4, nurUngleich: false, extra: 2),
    (n: 4, nurUngleich: false, extra: 0),
    (n: 4, nurUngleich: true, extra: 0),
    (n: 5, nurUngleich: false, extra: 0),
  ];

  factory LogikPuzzle.generate(int rang, Random rng) {
    final (:n, :nurUngleich, :extra) = tabelle[rang];
    final sol = List.generate(n, (i) => i)..shuffle(rng);
    final candidates = <LogikClue>[];
    for (var i = 0; i < n; i++) {
      for (var h = 0; h < n; h++) {
        final equal = sol[i] == h;
        if (equal && nurUngleich) continue;
        candidates.add(LogikClue(i, h, equal: equal));
      }
    }
    candidates.shuffle(rng);

    final clues = <LogikClue>[];
    for (final c in candidates) {
      if (countSolutions(n, clues) == 1) break;
      clues.add(c);
    }
    // Überflüssige Hinweise wieder entfernen (weniger zu lesen).
    for (var k = clues.length - 1; k >= 0; k--) {
      final c = clues.removeAt(k);
      if (countSolutions(n, clues) != 1) clues.insert(k, c);
    }
    // „Mehrere/reichlich“: ein paar zusätzliche (wahre) Hinweise.
    var dazu = extra;
    for (final c in candidates) {
      if (dazu == 0) break;
      if (!clues.contains(c)) {
        clues.add(c);
        dazu--;
      }
    }
    return LogikPuzzle._(rang, sol, clues);
  }

  @override
  MinigameType get type => MinigameType.logik;
  @override
  final int rang;

  /// solution[item] = Haus.
  final List<int> solution;
  final List<LogikClue> clues;

  /// Gefundenes Haus je Bewohner (null = noch offen).
  final List<int?> placed;

  /// Falsch getippte Felder (Kreuzchen).
  final Set<(int, int)> crossed = {};
  int _mistakes = 0;

  int get n => solution.length;

  @override
  int get mistakes => _mistakes;

  /// Kind tippt Feld (Bewohner, Haus). Richtig → Häkchen, Reihe und Spalte
  /// werden automatisch angekreuzt. Falsch → Kreuz und Fehler.
  bool tap(int item, int house) {
    if (placed[item] != null || crossed.contains((item, house))) return false;
    if (solution[item] == house) {
      _place(item);
      return true;
    }
    crossed.add((item, house));
    _mistakes++;
    return false;
  }

  void _place(int item) {
    final h = solution[item];
    placed[item] = h;
    for (var k = 0; k < n; k++) {
      if (k != h) crossed.add((item, k));
      if (k != item) crossed.add((k, h));
    }
  }

  @override
  bool get solved => !placed.contains(null);

  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    for (var i = 0; i < n; i++) {
      if (placed[i] == null) _place(i);
    }
    return true;
  }

  /// Anzahl der Zuordnungen, die alle Hinweise erfüllen.
  static int countSolutions(int n, List<LogikClue> clues) {
    var count = 0;
    for (final p in _perms(List.generate(n, (i) => i))) {
      if (clues.every((c) => (p[c.item] == c.house) == c.equal)) count++;
    }
    return count;
  }

  static Iterable<List<int>> _perms(List<int> xs) sync* {
    if (xs.length <= 1) {
      yield xs;
      return;
    }
    for (var i = 0; i < xs.length; i++) {
      final rest = [...xs]..removeAt(i);
      for (final p in _perms(rest)) {
        yield [xs[i], ...p];
      }
    }
  }
}
