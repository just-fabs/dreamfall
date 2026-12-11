import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Die 18 Motive (ux-spec 8.1.4), Index = Motiv-Nummer.
const memoryMotive = [
  'Mond',
  'Stern',
  'Pilz',
  'Herz',
  'Wolke',
  'Ball',
  'Blume',
  'Fisch',
  'Schaf',
  'Eule',
  'Igel',
  'Ente',
  'Kerze',
  'Ballon',
  'Krebs',
  'Schildkröte',
  'Bonbon',
  'Gummibär',
];

/// Ähnliche Motive (ab R4): Mond/Ball, Fisch/Schildkröte, Eule/Igel.
const memoryAehnlich = [(0, 5), (7, 15), (9, 10)];

/// Parameter eines Rangs (ux-spec 8.7.2, Memory).
class MemoryRang {
  const MemoryRang({
    required this.spalten,
    required this.reihen,
    required this.paare,
    this.aehnlich = false,
  });

  final int spalten;
  final int reihen;
  final int paare;

  /// Mindestens 2 Ähnlichkeitsgruppen im Rätsel (ab R4).
  final bool aehnlich;

  /// Zeit, die ein Fehlpaar sichtbar bleibt: 900 ms (R0–R2), sonst 700 ms.
  int get fehlpaarMs => paare <= 6 ? 900 : 700;
}

enum MemoryAusgang { ignoriert, aufgedeckt, paar, fehlpaar }

/// Memory: Gleiche Bilder als Paar finden (ux-spec 8.1.4).
class MemoryPuzzle extends Puzzle {
  MemoryPuzzle._(this.rang, this.cfg, this.cards)
    : faceUp = List.filled(cards.length, false),
      matched = List.filled(cards.length, false);

  /// Karten (Spalten × Reihen) / Paare: R0 2×3/3 · R1 2×4/4 · R2 3×4/6 ·
  /// R3 4×4/8 (700 ms) · R4 4×5/10 · R5 4×6/12 · R6 5×6/15 (R4–R6 mit
  /// ähnlichen Motiven).
  static const tabelle = [
    MemoryRang(spalten: 2, reihen: 3, paare: 3),
    MemoryRang(spalten: 2, reihen: 4, paare: 4),
    MemoryRang(spalten: 3, reihen: 4, paare: 6),
    MemoryRang(spalten: 4, reihen: 4, paare: 8),
    MemoryRang(spalten: 4, reihen: 5, paare: 10, aehnlich: true),
    MemoryRang(spalten: 4, reihen: 6, paare: 12, aehnlich: true),
    MemoryRang(spalten: 5, reihen: 6, paare: 15, aehnlich: true),
  ];

  factory MemoryPuzzle.generate(int rang, Random rng) {
    final cfg = tabelle[rang];
    final motive = <int>{};
    if (cfg.aehnlich) {
      final gruppen = [...memoryAehnlich]..shuffle(rng);
      for (final g in gruppen.take(2)) {
        motive
          ..add(g.$1)
          ..add(g.$2);
      }
    }
    final rest = List.generate(memoryMotive.length, (i) => i)..shuffle(rng);
    for (final m in rest) {
      if (motive.length >= cfg.paare) break;
      motive.add(m);
    }
    final cards = [...motive, ...motive]..shuffle(rng);
    return MemoryPuzzle._(rang, cfg, cards);
  }

  @override
  MinigameType get type => MinigameType.memory;
  @override
  final int rang;
  final MemoryRang cfg;

  /// Motiv je Karte.
  final List<int> cards;
  final List<bool> faceUp;
  final List<bool> matched;

  /// Erste aufgedeckte Karte eines Zuges (oder null).
  int? first;

  /// Fehlpaar, das noch sichtbar ist (bis [verdecken]).
  final List<int> pending = [];

  int fehlpaare = 0;

  int get paare => cfg.paare;
  int get gefunden => matched.where((m) => m).length ~/ 2;

  /// Solange ein Fehlpaar sichtbar ist, sind Tipps gesperrt
  /// (kein Doppeltipp-Fehler).
  bool get gesperrt => pending.isNotEmpty;

  MemoryAusgang flip(int i) {
    if (solved || gesperrt || matched[i] || faceUp[i]) {
      return MemoryAusgang.ignoriert;
    }
    faceUp[i] = true;
    final f = first;
    if (f == null) {
      first = i;
      return MemoryAusgang.aufgedeckt;
    }
    first = null;
    if (cards[f] == cards[i]) {
      matched[f] = true;
      matched[i] = true;
      return MemoryAusgang.paar;
    }
    pending
      ..add(f)
      ..add(i);
    fehlpaare++;
    return MemoryAusgang.fehlpaar;
  }

  /// Dreht ein Fehlpaar wieder um (die View ruft das nach 700/900 ms).
  void verdecken() {
    for (final i in pending) {
      faceUp[i] = false;
    }
    pending.clear();
  }

  /// Fehlpaare F gegenüber Paaren P: F ≤ P → 0, ≤ 1,5·P → 1, ≤ 2·P → 2,
  /// sonst 3.
  @override
  int get mistakes {
    final p = cfg.paare;
    final base = fehlpaare <= p
        ? 0
        : fehlpaare <= 1.5 * p
        ? 1
        : fehlpaare <= 2 * p
        ? 2
        : 3;
    return base;
  }

  @override
  bool get solved => matched.every((m) => m);

  /// Die Hilfe deckt alle Paare auf.
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    for (var i = 0; i < cards.length; i++) {
      matched[i] = true;
      faceUp[i] = true;
    }
    first = null;
    pending.clear();
    return true;
  }
}
