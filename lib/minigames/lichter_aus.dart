import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Lichter aus: „Bring alle Sterne zum Schlafen!“ Ein Tipp schaltet den
/// Stern und seine 4 Nachbarn um. Erzeugt durch Rückwärts-Tippen aus dem
/// gelösten Zustand, daher immer lösbar.
class LichterPuzzle extends Puzzle {
  LichterPuzzle._(this.rang, this.n, this.awake, this.needed)
    : startMoves = needed.length;

  /// Gitter und Züge der Lösung je Rang (ux-spec 8.7.2): R0 3×3/2 (Alter 8),
  /// R1 3×3/3 (Alter 9), R2 4×4/3, R3 4×4/4, R4 5×5/3, R5 5×5/4, R6 5×5/5.
  /// Nur für Kinder ab 8 Jahren im Spiel (8.1.6).
  static const tabelle = [
    (n: 3, zuege: 2),
    (n: 3, zuege: 3),
    (n: 4, zuege: 3),
    (n: 4, zuege: 4),
    (n: 5, zuege: 3),
    (n: 5, zuege: 4),
    (n: 5, zuege: 5),
  ];

  factory LichterPuzzle.generate(int rang, Random rng) {
    final (:n, zuege: k) = tabelle[rang];
    while (true) {
      final awake = List.filled(n * n, false);
      final presses = <int>{};
      while (presses.length < k) {
        presses.add(rng.nextInt(n * n));
      }
      for (final p in presses) {
        _toggle(awake, n, p);
      }
      if (awake.contains(true)) {
        return LichterPuzzle._(rang, n, awake, presses);
      }
    }
  }

  @override
  MinigameType get type => MinigameType.lichterAus;
  @override
  final int rang;
  final int n;

  /// true = Stern ist wach (leuchtet).
  final List<bool> awake;

  /// Felder, die noch gedrückt werden müssen (eine gültige Lösung).
  /// Drücken ist umkehrbar und reihenfolge-unabhängig, daher reicht ein Set.
  final Set<int> needed;
  final int startMoves;
  int moves = 0;

  @override
  int get mistakes => max(0, moves - startMoves);

  void press(int i) {
    if (solved) return;
    _toggle(awake, n, i);
    if (!needed.remove(i)) needed.add(i);
    moves++;
  }

  static void _toggle(List<bool> g, int n, int i) {
    final r = i ~/ n, c = i % n;
    for (final (dr, dc) in [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final rr = r + dr, cc = c + dc;
      if (rr >= 0 && rr < n && cc >= 0 && cc < n) {
        g[rr * n + cc] = !g[rr * n + cc];
      }
    }
  }

  @override
  bool get solved => !awake.contains(true);

  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    // Die Hilfe zählt nicht als Zug des Kindes: alle Lichter aus.
    for (var i = 0; i < awake.length; i++) {
      awake[i] = false;
    }
    needed.clear();
    return true;
  }
}
