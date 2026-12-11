import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Ein Wort mit optionalem Bild-Hinweis (Schlüssel eines Sprites).
class WortEntry {
  const WortEntry(this.word, [this.picture]);

  final String word;
  final String? picture;
}

/// Parameter eines Rangs (ux-spec 8.7.2, Wortraten).
class WortRang {
  const WortRang({
    required this.minLaenge,
    required this.maxLaenge,
    required this.bild,
    required this.ersterBuchstabe,
    required this.kerzen,
  });

  final int minLaenge;
  final int maxLaenge;

  /// Bild-Hinweis, wo ein Sprite existiert.
  final bool bild;
  final bool ersterBuchstabe;
  final int kerzen;
}

/// Alterskurve (ux-spec 8.7.2): Wortlänge 4 · 5 · 5 · 6 · 6–7 · 7–8 · 8,
/// Bild bis R3, 1. Buchstabe nur in R0–R1, Kerzen 6 (R6: 5).
const wortRaenge = [
  WortRang(
    minLaenge: 4,
    maxLaenge: 4,
    bild: true,
    ersterBuchstabe: true,
    kerzen: 6,
  ),
  WortRang(
    minLaenge: 5,
    maxLaenge: 5,
    bild: true,
    ersterBuchstabe: true,
    kerzen: 6,
  ),
  WortRang(
    minLaenge: 5,
    maxLaenge: 5,
    bild: true,
    ersterBuchstabe: false,
    kerzen: 6,
  ),
  WortRang(
    minLaenge: 6,
    maxLaenge: 6,
    bild: true,
    ersterBuchstabe: false,
    kerzen: 6,
  ),
  WortRang(
    minLaenge: 6,
    maxLaenge: 7,
    bild: false,
    ersterBuchstabe: false,
    kerzen: 6,
  ),
  WortRang(
    minLaenge: 7,
    maxLaenge: 8,
    bild: false,
    ersterBuchstabe: false,
    kerzen: 6,
  ),
  WortRang(
    minLaenge: 8,
    maxLaenge: 8,
    bild: false,
    ersterBuchstabe: false,
    kerzen: 5,
  ),
];

/// Wortlisten je Rang (je ≥ 12 Wörter). Nur A–Z, keine Umlaute (passt zur
/// Tastatur), höchstens 8 Buchstaben, kindgerecht. Ein Bild gibt es nur, wo
/// ein Sprite existiert.
const wortListen = [
  [
    WortEntry('MOND', 'moon'),
    WortEntry('BALL', 'ball'),
    WortEntry('PILZ', 'mush'),
    WortEntry('HUND', 'dog'),
    WortEntry('ENTE', 'duck'),
    WortEntry('EULE', 'owl'),
    WortEntry('IGEL', 'hedgehog'),
    WortEntry('MAUS', 'mouse'),
    WortEntry('HASE', 'bunny'),
    WortEntry('BAUM'),
    WortEntry('HAUS'),
    WortEntry('BETT'),
    WortEntry('ROSE'),
    WortEntry('NASE'),
  ],
  [
    WortEntry('SCHAF', 'sheep'),
    WortEntry('STERN', 'star'),
    WortEntry('WOLKE', 'cloud'),
    WortEntry('TEDDY', 'teddy'),
    WortEntry('VOGEL', 'bird'),
    WortEntry('KATZE'),
    WortEntry('APFEL'),
    WortEntry('BIRNE'),
    WortEntry('ZEBRA'),
    WortEntry('PUPPE'),
    WortEntry('TRAUM'),
    WortEntry('DECKE'),
  ],
  [
    WortEntry('KERZE', 'candle'),
    WortEntry('SCHAF', 'sheep'),
    WortEntry('STERN', 'star'),
    WortEntry('WOLKE', 'cloud'),
    WortEntry('TEDDY', 'teddy'),
    WortEntry('VOGEL', 'bird'),
    WortEntry('BLUME'),
    WortEntry('LAMPE'),
    WortEntry('HONIG'),
    WortEntry('KUGEL'),
    WortEntry('TASSE'),
    WortEntry('RADIO'),
  ],
  [
    WortEntry('KISSEN'),
    WortEntry('DRACHE'),
    WortEntry('RAKETE'),
    WortEntry('BANANE'),
    WortEntry('TOMATE'),
    WortEntry('KAMERA'),
    WortEntry('SCHERE'),
    WortEntry('BAGGER'),
    WortEntry('KAKTUS'),
    WortEntry('MURMEL'),
    WortEntry('FLIEGE'),
    WortEntry('KRABBE'),
  ],
  [
    WortEntry('PLANET'),
    WortEntry('LATERNE'),
    WortEntry('GIRAFFE'),
    WortEntry('KISSEN'),
    WortEntry('DRACHE'),
    WortEntry('RAKETE'),
    WortEntry('BANANE'),
    WortEntry('TOMATE'),
    WortEntry('KAMERA'),
    WortEntry('KAKTUS'),
    WortEntry('ELEFANT'),
    WortEntry('LIBELLE'),
  ],
  [
    WortEntry('SCHNECKE'),
    WortEntry('SCHAUKEL'),
    WortEntry('PINGUIN'),
    WortEntry('GITARRE'),
    WortEntry('ELEFANT'),
    WortEntry('LIBELLE'),
    WortEntry('KROKODIL'),
    WortEntry('GESCHENK'),
    WortEntry('KUSCHELN'),
    WortEntry('ZAUBERER'),
    WortEntry('SEEPFERD'),
    WortEntry('NASHORN'),
  ],
  [
    WortEntry('SCHNECKE'),
    WortEntry('SCHAUKEL'),
    WortEntry('KROKODIL'),
    WortEntry('GESCHENK'),
    WortEntry('KUSCHELN'),
    WortEntry('ZAUBERER'),
    WortEntry('SEEPFERD'),
    WortEntry('FLAMINGO'),
    WortEntry('SEESTERN'),
    WortEntry('KRABBELN'),
    WortEntry('BAUMHAUS'),
    WortEntry('GLITZERN'),
  ],
];

/// Wortraten: Hangman ohne Galgen. Pro Fehler geht eine Kerze aus (6, in
/// R6 nur 5). R0–R1: der erste Buchstabe ist vorgegeben.
class WortPuzzle extends Puzzle {
  WortPuzzle._(this.rang, this.entry) {
    if (wortRaenge[rang].ersterBuchstabe) guessed.add(entry.word[0]);
  }

  factory WortPuzzle.generate(int rang, Random rng) {
    final cfg = wortRaenge[rang];
    final list = wortListen[rang]
        .where(
          (e) =>
              e.word.length >= cfg.minLaenge &&
              e.word.length <= cfg.maxLaenge &&
              e.word.length <= maxLength,
        )
        .toList();
    return WortPuzzle._(rang, list[rng.nextInt(list.length)]);
  }

  /// Längstes Wort (Spec 8.7.2): Buchstabenfeld ≤ 8 × 12 px.
  static const maxLength = 8;

  @override
  MinigameType get type => MinigameType.wortraten;
  @override
  final int rang;
  final WortEntry entry;
  final Set<String> guessed = {};
  final Set<String> wrongLetters = {};

  /// Anzahl der Kerzen (Fehlversuche), 6, in R6 nur 5.
  int get candles => wortRaenge[rang].kerzen;

  /// Zeigt dieser Rang ein Bild (wenn das Wort eins hat)?
  bool get bildErlaubt => wortRaenge[rang].bild;

  String get word => entry.word;
  int get candlesLeft => candles - wrongLetters.length;

  @override
  int get mistakes => wrongLetters.length;

  bool isRevealed(int i) => guessed.contains(word[i]);

  bool guess(String letter) {
    final l = letter.toUpperCase();
    if (solved || failed || guessed.contains(l) || wrongLetters.contains(l)) {
      return false;
    }
    if (word.contains(l)) {
      guessed.add(l);
      return true;
    }
    wrongLetters.add(l);
    return false;
  }

  @override
  bool get solved => word.split('').every(guessed.contains);

  @override
  bool get failed => candlesLeft <= 0 && !solved;

  @override
  bool stelleLoesungHer() {
    if (solved || failed) return false;
    guessed.addAll(word.split(''));
    return true;
  }
}
