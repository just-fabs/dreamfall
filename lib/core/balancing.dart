import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';

/// Gruselstufe aus dem Eltern-Menü (F28). Standard ist [kuscheltier].
/// Nie Schreckmomente, die Stufe ändert nur das Nebel-Tempo.
enum Gruselstufe {
  kuscheltier('Kuscheltier'),
  abenteuer('Abenteuer'),
  spooky('ein bisschen spooky');

  const Gruselstufe(this.label);

  final String label;
}

/// Alle Balancing-Werte an einer Stelle. Später kommen sie als
/// Remote-Config aus `dreamfall_balancing`, das hier sind die Fallbacks.
class Balancing {
  const Balancing({
    this.playerCellsPerSecond = 4.0,
    this.puzzleSeconds = 20.0,
    this.bufferStart = 1.6,
    this.bufferEnd = 1.1,
    this.lastLevel = 16,
    this.kuscheltierFogSpeed = 0.7,
    this.abenteuerFogSpeed = 0.85,
    this.flashlightPushSeconds = 6.0,
    this.crystalsPerLevel = 2,
  });

  /// Laufgeschwindigkeit der Figur in Zellen pro Sekunde.
  final double playerCellsPerSecond;

  /// Geplante Lösezeit pro Rätsel (Platzhalter, bis es Mindestzeiten
  /// je Minigame-Typ gibt).
  final double puzzleSeconds;

  /// Puffer-Faktor in Level 1 und im letzten Level.
  final double bufferStart;
  final double bufferEnd;
  final int lastLevel;

  /// Nebel-Geschwindigkeit relativ zu „ein bisschen spooky“ (100 %).
  final double kuscheltierFogSpeed;
  final double abenteuerFogSpeed;

  /// Wie viele Sekunden der Lichtstoß der Mut-Taschenlampe den Nebel
  /// zurückschiebt.
  final double flashlightPushSeconds;

  /// Rätsel-Kristalle pro Level (Konzept: 1–2 pro Raum).
  final int crystalsPerLevel;

  /// Mindest-Lösezeit je Minigame und Rang R0–R6 in Sekunden (ux-spec 8.7.3,
  /// ersetzt die drei Werte je Spiel). Wird später Remote-Config.
  static const minigameSeconds = {
    MinigameType.rechnen: [20.0, 24.0, 30.0, 35.0, 40.0, 45.0, 50.0],
    MinigameType.lichterAus: [25.0, 30.0, 40.0, 45.0, 50.0, 55.0, 65.0],
    MinigameType.wasKommt: [15.0, 18.0, 22.0, 26.0, 30.0, 34.0, 38.0],
    MinigameType.spieluhr: [20.0, 24.0, 28.0, 32.0, 36.0, 40.0, 44.0],
    MinigameType.wortraten: [40.0, 45.0, 50.0, 55.0, 60.0, 65.0, 70.0],
    MinigameType.codeKnacker: [60.0, 70.0, 80.0, 90.0, 100.0, 110.0, 120.0],
    MinigameType.sudoku: [45.0, 50.0, 60.0, 75.0, 90.0, 105.0, 120.0],
    MinigameType.logik: [60.0, 70.0, 80.0, 95.0, 110.0, 125.0, 140.0],
    MinigameType.schiebepuzzle: [60.0, 75.0, 90.0, 105.0, 120.0, 150.0, 180.0],
    MinigameType.rohre: [45.0, 60.0, 75.0, 90.0, 105.0, 120.0, 140.0],
    MinigameType.waage: [45.0, 50.0, 55.0, 60.0, 65.0, 70.0, 75.0],
    MinigameType.memory: [40.0, 50.0, 60.0, 75.0, 90.0, 110.0, 130.0],
    // Minispiele 2 (ux-spec 10.5, Zeitlimits je Rang).
    MinigameType.schatten: [30.0, 32.0, 36.0, 40.0, 45.0, 50.0, 60.0],
    MinigameType.spiegel: [25.0, 30.0, 35.0, 45.0, 55.0, 70.0, 85.0],
    MinigameType.sternbild: [20.0, 25.0, 30.0, 40.0, 50.0, 55.0, 65.0],
    MinigameType.wasPasstNicht: [30.0, 32.0, 36.0, 40.0, 45.0, 50.0, 60.0],
  };

  double puzzleSecondsFor(MinigameType t, int rang) =>
      minigameSeconds[t]?[rang.clamp(0, rangMax)] ?? puzzleSeconds;

  double bufferFor(int level) {
    final t = ((level - 1) / (lastLevel - 1)).clamp(0.0, 1.0);
    return bufferStart + (bufferEnd - bufferStart) * t;
  }

  double fogSpeedFor(Gruselstufe stufe) => switch (stufe) {
    Gruselstufe.kuscheltier => kuscheltierFogSpeed,
    Gruselstufe.abenteuer => abenteuerFogSpeed,
    Gruselstufe.spooky => 1.0,
  };
}
