import 'package:dreamfall/minigames/puzzle.dart';

/// Ab diesem Zähler-Stand (`erklaerungen[minigame]`, ab dem 3. Mal) zeigt
/// die Erklärung die Kurzversion (ux-spec 6.3, F33).
const kurzAbZaehler = 2;

/// Kurzversion der Erklärung (ux-spec 6.4, `mg_<typ>_kurz`), ≤ 20 Zeichen
/// pro Zeile.
String minigameKurz(MinigameType type) => switch (type) {
  MinigameType.rechnen => 'Rechne und tippe\ndie Zahl!',
  MinigameType.lichterAus => 'Bring alle Sterne\nins Bett!',
  MinigameType.wasKommt => 'Was kommt als\nNächstes?',
  MinigameType.spieluhr => 'Hör zu und\nspiel nach!',
  MinigameType.wortraten => 'Rate das Wort!',
  MinigameType.codeKnacker => 'Knack den Code!',
  MinigameType.sudoku => 'Jedes Bild nur\neinmal!',
  MinigameType.logik => 'Wer wohnt wo?',
  MinigameType.schiebepuzzle => 'Leg das Bild\nwieder ganz!',
  MinigameType.rohre => 'Verbinde Mond\nund Glas!',
  MinigameType.waage => 'Welches Gewicht\nfehlt?',
  MinigameType.memory => 'Finde alle Paare!',
  MinigameType.schatten => 'Wer macht den\nSchatten?',
  MinigameType.spiegel => 'Spiegle das Bild\nim Teich!',
  MinigameType.sternbild => 'Verbinde die\nSterne!',
  MinigameType.wasPasstNicht => 'Was passt nicht?',
};

/// Soll die Kurzversion gezeigt werden?
bool zeigeKurz(int erklaerungenZaehler) => erklaerungenZaehler >= kurzAbZaehler;
