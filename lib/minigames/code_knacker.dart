import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Rückmeldung einer Reihe: [exact] richtige Farbe am richtigen Platz
/// (schwarzer Pin), [near] richtige Farbe am falschen Platz (weißer Pin).
class CodeFeedback {
  const CodeFeedback(this.exact, this.near);

  final int exact;
  final int near;
}

/// Parameter eines Rangs (ux-spec 8.7.2, Code-Knacker).
class CodeRang {
  const CodeRang({
    required this.laenge,
    required this.farben,
    required this.versuche,
    required this.richtwert,
  });

  final int laenge;
  final int farben;

  /// Höchstzahl der Versuche (danach Auflösung, 8.8.2).
  final int versuche;

  /// Versuche, bis zu denen es keinen „Fehler“ für den Rang gibt.
  final int richtwert;
}

/// Code-Knacker (Mastermind) mit Symbol-Steinen (ux-spec 8.8). Höchstens 10
/// Versuche, die gesamte Historie bleibt sichtbar.
class CodePuzzle extends Puzzle {
  CodePuzzle._(
    this.rang,
    this.colors,
    this.maxRows,
    this.richtwert,
    this.code,
  ) : slots = List.filled(code.length, null);

  /// Alterskurve (8.7.2, geändert durch D16): Länge 3 · 3 · 4 · 4 · 4 · 4 · 5,
  /// Farben 3 · 4 · 4 · 5 · 6 · 6 · 6, nie doppelte Farben in der Lösung,
  /// Versuche 6 · 7 · 8 · 10 · 10 · 10 · 10, Richtwert 3 · 4 · 5 · 6 · 6 · 7 · 7.
  static const tabelle = [
    CodeRang(laenge: 3, farben: 3, versuche: 6, richtwert: 3),
    CodeRang(laenge: 3, farben: 4, versuche: 7, richtwert: 4),
    CodeRang(laenge: 4, farben: 4, versuche: 8, richtwert: 5),
    CodeRang(laenge: 4, farben: 5, versuche: 10, richtwert: 6),
    CodeRang(laenge: 4, farben: 6, versuche: 10, richtwert: 6),
    CodeRang(laenge: 4, farben: 6, versuche: 10, richtwert: 7),
    CodeRang(laenge: 5, farben: 6, versuche: 10, richtwert: 7),
  ];

  /// Absolute Obergrenze der Versuche (8.8.2).
  static const maxVersuche = 10;

  factory CodePuzzle.generate(int rang, Random rng) {
    final cfg = tabelle[rang];
    // D16: Die Lösung hat nie eine Farbe doppelt (alle Ränge).
    final pool = List.generate(cfg.farben, (i) => i)..shuffle(rng);
    final code = pool.sublist(0, cfg.laenge);
    return CodePuzzle._(rang, cfg.farben, cfg.versuche, cfg.richtwert, code);
  }

  @override
  MinigameType get type => MinigameType.codeKnacker;
  @override
  final int rang;
  final int colors;

  /// Höchstzahl der Versuche (Zeilen).
  final int maxRows;
  final int richtwert;
  final List<int> code;

  /// Abgegebene Versuche und ihre Rückmeldung (die ganze Historie).
  final List<List<int>> rows = [];
  final List<CodeFeedback> feedback = [];

  /// Die aktuelle Zeile: null = leerer Platz. Plätze, die der Hilfe-Knopf
  /// aufgedeckt hat, sind gefüllt und gesperrt.
  final List<int?> slots;

  int get length => code.length;

  /// Wie viele Plätze der aktuellen Zeile sind belegt?
  int get currentFilled => slots.where((s) => s != null).length;

  int get triesLeft => maxRows - rows.length;

  /// „Fehler“ für den Rang (8.8.2): Versuche über dem Richtwert.
  @override
  int get mistakes => solved ? max(0, rows.length - richtwert) : rows.length;

  void add(int color) {
    if (solved || failed) return;
    final i = slots.indexOf(null);
    if (i < 0) return;
    slots[i] = color;
    if (!slots.contains(null)) _submit();
  }

  /// Nimmt den letzten Stein der aktuellen Zeile weg (nicht frühere Zeilen).
  void removeLast() {
    for (var i = slots.length - 1; i >= 0; i--) {
      if (slots[i] != null) {
        slots[i] = null;
        return;
      }
    }
  }

  void _submit() {
    final guess = [for (final s in slots) s!];
    rows.add(guess);
    feedback.add(evaluate(code, guess));
    for (var i = 0; i < slots.length; i++) {
      slots[i] = null;
    }
  }

  static CodeFeedback evaluate(List<int> code, List<int> guess) {
    var exact = 0;
    final restCode = <int, int>{}, restGuess = <int, int>{};
    for (var i = 0; i < code.length; i++) {
      if (code[i] == guess[i]) {
        exact++;
      } else {
        restCode[code[i]] = (restCode[code[i]] ?? 0) + 1;
        restGuess[guess[i]] = (restGuess[guess[i]] ?? 0) + 1;
      }
    }
    var near = 0;
    restGuess.forEach((c, n) => near += min(n, restCode[c] ?? 0));
    return CodeFeedback(exact, near);
  }

  @override
  bool get solved => feedback.isNotEmpty && feedback.last.exact == length;

  @override
  bool get failed => !solved && rows.length >= maxRows;

  /// Die Hilfe setzt den Code als letzte Zeile: das Rätsel ist gelöst.
  @override
  bool stelleLoesungHer() {
    if (solved || failed) return false;
    for (var i = 0; i < length; i++) {
      slots[i] = code[i];
    }
    _submit();
    return true;
  }
}
