import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

enum SpieluhrResult { ignored, correct, roundComplete, solved, wrong }

/// Spieluhr (Simon Says) mit Mond/Stern/Wolke/Schaf-Tasten (ab R5 + Herz). Jede Runde
/// wird die Melodie einen Ton länger. Falsch → dieselbe Runde noch mal.
class SpieluhrPuzzle extends Puzzle {
  SpieluhrPuzzle._(this.rang, this.pads, this.sequence);

  /// Melodielänge, Tasten und Vorspiel-Dauer je Rang (ux-spec 8.7.2). Ab R5
  /// kommt die 5. Taste (`note4`) dazu.
  static const tabelle = [
    (toene: 3, tasten: 4, vorspielMs: 700),
    (toene: 4, tasten: 4, vorspielMs: 650),
    (toene: 5, tasten: 4, vorspielMs: 600),
    (toene: 6, tasten: 4, vorspielMs: 550),
    (toene: 7, tasten: 4, vorspielMs: 500),
    (toene: 8, tasten: 5, vorspielMs: 450),
    (toene: 9, tasten: 5, vorspielMs: 400),
  ];

  factory SpieluhrPuzzle.generate(int rang, Random rng) {
    final (:toene, :tasten, vorspielMs: _) = tabelle[rang];
    final len = toene;
    final seq = <int>[];
    while (seq.length < len) {
      final v = rng.nextInt(tasten);
      // Höchstens zweimal derselbe Ton hintereinander.
      if (seq.length >= 2 &&
          seq[seq.length - 1] == v &&
          seq[seq.length - 2] == v) {
        continue;
      }
      seq.add(v);
    }
    return SpieluhrPuzzle._(rang, tasten, seq);
  }

  @override
  MinigameType get type => MinigameType.spieluhr;
  @override
  final int rang;

  /// Anzahl der Tasten (4, ab R5 5).
  final int pads;
  final List<int> sequence;

  /// Dauer je Ton beim Vorspielen in Millisekunden.
  int get vorspielMs => tabelle[rang].vorspielMs;

  /// Länge der aktuellen Runde (1 … sequence.length).
  int round = 1;
  int inputPos = 0;
  int _mistakes = 0;

  @override
  int get mistakes => _mistakes;

  int get rounds => sequence.length;

  /// Was in dieser Runde vorgespielt wird.
  List<int> get melody => sequence.sublist(0, min(round, sequence.length));

  SpieluhrResult press(int pad) {
    if (solved) return SpieluhrResult.ignored;
    if (sequence[inputPos] != pad) {
      _mistakes++;
      inputPos = 0;
      return SpieluhrResult.wrong;
    }
    inputPos++;
    if (inputPos < round) return SpieluhrResult.correct;
    round++;
    inputPos = 0;
    return solved ? SpieluhrResult.solved : SpieluhrResult.roundComplete;
  }

  @override
  bool get solved => round > sequence.length;

  /// Die Hilfe spielt die ganze Melodie richtig nach.
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    round = sequence.length + 1;
    inputPos = 0;
    return true;
  }
}
