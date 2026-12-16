import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';

/// Schwierigkeit nach Alter (ux-spec 8.7): jedes Minigame hat 7 Ränge R0–R6.
/// Ersetzt die drei Stufen aus 3.13.
const rangMax = 6;

/// Anzahl der Ränge.
const rangAnzahl = rangMax + 1;

/// Startrang aus dem Alter (8.7.1): 4 → R0, 5 → R1, … 9 → R5. R6 („Meister“)
/// erreicht ein Kind nur adaptiv oder über den Level-Bonus.
int startRangFuerAlter(int alter) => (alter - 4).clamp(0, 5);

/// „Lichter aus“ gibt es erst ab 8 Jahren (8.1.6).
const lichterAusMindestalter = 8;

bool lichterAusErlaubt(int alter) => alter >= lichterAusMindestalter;

/// „Wortraten“ gibt es erst ab 7 Jahren (D16): Nichtleser können es nicht.
const wortratenMindestalter = 7;

bool wortratenErlaubt(int alter) => alter >= wortratenMindestalter;

/// Startrang je Minigame. Lichter aus: 8 → R0, 9 → R1 (8.1.6); für jüngere
/// Kinder wird R0 gespeichert, aber nie genutzt.
int startRang(MinigameType t, int alter) {
  if (t == MinigameType.lichterAus) {
    return lichterAusErlaubt(alter) ? alter - lichterAusMindestalter : 0;
  }
  return startRangFuerAlter(alter);
}

/// Level-Bonus (8.7.1), wird nur beim Erzeugen der Aufgabe aufgeschlagen:
/// Level 1–8 +0, 9–12 +1, 13–16 +2 (Alter ≥ 6) bzw. +1 (Alter 4–5).
int levelBonus(int level, int alter) {
  if (level <= 8) return 0;
  if (level <= 12) return 1;
  return alter >= 6 ? 2 : 1;
}

/// Rang, mit dem die Aufgabe erzeugt wird: gespeicherter Rang plus Bonus,
/// höchstens R6. Der gespeicherte (adaptive) Rang bleibt unverändert.
int effektiverRang(int gespeichert, int level, int alter) =>
    min(rangMax, gespeichert.clamp(0, rangMax) + levelBonus(level, alter));

/// Erklärtext-Gruppe zum Rang (8.1.0): R0–R1 → 0, R2–R3 → 1, R4–R6 → 2.
int erklaerungStufe(int rang) => rang <= 1 ? 0 : (rang <= 3 ? 1 : 2);

/// Migration (8.10, Punkt 1): alte Stufe 0–2 → Rang. Wer schon adaptiv
/// hochgestuft war, behält das (höchstens R5), wer zu niedrig stand, wird
/// mindestens auf den Rang des Alters gehoben.
int rangAusAlterStufe(int altStufe, int startRang) =>
    max(startRang, const [1, 3, 5][altStufe.clamp(0, 2)]);

/// Startränge für alle Minigames.
Map<MinigameType, int> startRaenge(int alter) => {
  for (final t in MinigameType.values) t: startRang(t, alter),
};

/// Die neuen Spiele aus „Minispiele 2“ (schatten, spiegel, sternbild,
/// wasPasstNicht), die schon ziehbar sind, weil ihre Oberfläche gebaut ist.
/// Ein Spiel kommt mit einer Zeile hier in den Topf. Solange es hier fehlt,
/// steht es weder in [minigamesFuerAlter] noch im Level-Plan.
const neueSpieleImTopf = <MinigameType>[
  MinigameType.schatten,
  MinigameType.spiegel,
  MinigameType.sternbild,
  MinigameType.wasPasstNicht,
];

/// Die vier neuen Spiele aus „Minispiele 2“ (Eingabe „neue Spiele“ für
/// `mischPlan`; gezogen werden nur die, die auch im Topf stehen).
const neueMinigames = <MinigameType>[
  MinigameType.schatten,
  MinigameType.spiegel,
  MinigameType.sternbild,
  MinigameType.wasPasstNicht,
];

/// Alle Spiele, die es als Rätsel gibt (alter Kreis plus [neueSpieleImTopf]),
/// unabhängig vom Alter. Nur für diese gilt: `createPuzzle` und die
/// Oberfläche funktionieren.
List<MinigameType> get topfMinigames => [
  ...planReihenfolge,
  ...neueSpieleImTopf,
];

/// Die Minigame-Typen, die für dieses Alter gezogen werden dürfen.
List<MinigameType> minigamesFuerAlter(int alter) => [
  for (final t in topfMinigames)
    if ((t != MinigameType.lichterAus || lichterAusErlaubt(alter)) &&
        (t != MinigameType.wortraten || wortratenErlaubt(alter)))
      t,
];

/// Reihenfolge der Ziehung im Level-Plan: leichte und neue Spiele
/// wechseln sich ab, nach 6 Leveln hat das Kind alle gesehen.
const planReihenfolge = [
  MinigameType.rechnen,
  MinigameType.memory,
  MinigameType.lichterAus,
  MinigameType.wasKommt,
  MinigameType.schiebepuzzle,
  MinigameType.spieluhr,
  MinigameType.rohre,
  MinigameType.wortraten,
  MinigameType.waage,
  MinigameType.codeKnacker,
  MinigameType.sudoku,
  MinigameType.logik,
];
