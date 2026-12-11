import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Traum-Sudoku: Symbole statt Zahlen. R0–R2: 4×4, R3–R6: 6×6 (Kästen
/// 3×2). Immer genau eine Lösung.
class SudokuPuzzle extends Puzzle {
  SudokuPuzzle._(
    this.rang,
    this.size,
    this.boxW,
    this.boxH,
    this.solution,
    this.cells,
  ) : given = cells.map((v) => v >= 0).toList();

  /// Raster und Lücken je Rang (ux-spec 8.7.2): R0–R2 4×4 mit 5/7/9 Lücken,
  /// R3–R6 6×6 mit 12/16/20/22 Lücken. Die Lücken sind Obergrenze (die
  /// Eindeutigkeit bleibt Pflicht).
  static const tabelle = [
    (size: 4, boxW: 2, boxH: 2, luecken: 5),
    (size: 4, boxW: 2, boxH: 2, luecken: 7),
    (size: 4, boxW: 2, boxH: 2, luecken: 9),
    (size: 6, boxW: 3, boxH: 2, luecken: 12),
    (size: 6, boxW: 3, boxH: 2, luecken: 16),
    (size: 6, boxW: 3, boxH: 2, luecken: 20),
    (size: 6, boxW: 3, boxH: 2, luecken: 22),
  ];

  factory SudokuPuzzle.generate(int rang, Random rng) {
    final (size: size, boxW: bw, boxH: bh, luecken: holes) = tabelle[rang];
    // Mehrere Anläufe, bis die Ziel-Lückenzahl eindeutig erreicht ist; sonst
    // das beste Ergebnis (R6: mindestens 20).
    List<int>? bestSol, bestCells;
    var bestHoles = -1;
    for (var versuch = 0; versuch < 40 && bestHoles < holes; versuch++) {
      final sol = List.filled(size * size, -1);
      _fill(sol, size, bw, bh, rng);
      final cells = [...sol];
      final order = List.generate(size * size, (i) => i)..shuffle(rng);
      var removed = 0;
      for (final i in order) {
        if (removed == holes) break;
        final keep = cells[i];
        cells[i] = -1;
        if (countSolutions(cells, size, bw, bh, 2) == 1) {
          removed++;
        } else {
          cells[i] = keep;
        }
      }
      if (removed > bestHoles) {
        bestHoles = removed;
        bestSol = sol;
        bestCells = cells;
      }
    }
    return SudokuPuzzle._(rang, size, bw, bh, bestSol!, bestCells!);
  }

  @override
  MinigameType get type => MinigameType.sudoku;
  @override
  final int rang;
  final int size;
  final int boxW;
  final int boxH;
  final List<int> solution;
  final List<int> cells;
  final List<bool> given;
  int _mistakes = 0;

  @override
  int get mistakes => _mistakes;

  int at(int r, int c) => cells[r * size + c];

  /// Setzt [symbol]. Richtig → bleibt stehen, true. Falsch → Fehler, nichts
  /// gesetzt (kein Frust durch falsch stehende Symbole), false.
  bool place(int r, int c, int symbol) {
    final i = r * size + c;
    if (cells[i] >= 0) return false;
    if (solution[i] == symbol) {
      cells[i] = symbol;
      return true;
    }
    _mistakes++;
    return false;
  }

  @override
  bool get solved => !cells.contains(-1);

  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    for (var i = 0; i < cells.length; i++) {
      cells[i] = solution[i];
    }
    return true;
  }

  static bool _ok(List<int> g, int size, int bw, int bh, int i, int v) {
    final r = i ~/ size, c = i % size;
    for (var k = 0; k < size; k++) {
      if (g[r * size + k] == v || g[k * size + c] == v) return false;
    }
    final br = r - r % bh, bc = c - c % bw;
    for (var y = br; y < br + bh; y++) {
      for (var x = bc; x < bc + bw; x++) {
        if (g[y * size + x] == v) return false;
      }
    }
    return true;
  }

  static bool _fill(List<int> g, int size, int bw, int bh, Random rng) {
    final i = g.indexOf(-1);
    if (i < 0) return true;
    final vals = List.generate(size, (v) => v)..shuffle(rng);
    for (final v in vals) {
      if (_ok(g, size, bw, bh, i, v)) {
        g[i] = v;
        if (_fill(g, size, bw, bh, rng)) return true;
        g[i] = -1;
      }
    }
    return false;
  }

  /// Zählt Lösungen bis [limit] (Eindeutigkeits-Check).
  static int countSolutions(List<int> g0, int size, int bw, int bh, int limit) {
    final g = [...g0];
    var count = 0;
    void go() {
      if (count >= limit) return;
      final i = g.indexOf(-1);
      if (i < 0) {
        count++;
        return;
      }
      for (var v = 0; v < size; v++) {
        if (_ok(g, size, bw, bh, i, v)) {
          g[i] = v;
          go();
          g[i] = -1;
        }
      }
    }

    go();
    return count;
  }

  /// Prüft, ob [g] (voll) eine gültige Lösung ist.
  static bool isValid(List<int> g, int size, int bw, int bh) {
    for (var i = 0; i < g.length; i++) {
      final v = g[i];
      g[i] = -1;
      final ok = _ok(g, size, bw, bh, i, v);
      g[i] = v;
      if (!ok) return false;
    }
    return true;
  }
}
