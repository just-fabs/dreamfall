import 'dart:math';

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/code_knacker.dart';
import 'package:dreamfall/minigames/lichter_aus.dart';
import 'package:dreamfall/minigames/logik.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/minigames/spieluhr.dart';
import 'package:dreamfall/minigames/sudoku.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/minigames/was_kommt.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/minigames/wortraten.dart';

/// Die 16 Minigames (8 aus dem MVP, 4 neu in Feedback-Runde 1, ux-spec 8.1,
/// 4 neu in „Minispiele 2“, ux-spec 10.0: schatten, spiegel, sternbild,
/// wasPasstNicht).
/// Im Spiel stehen die kindgerechten Namen (F25), im Code die Fachbegriffe
/// als Enum-Namen. Neue Typen stehen hinten (gespeichert wird der Name).
enum MinigameType {
  rechnen('Rechenquiz'),
  lichterAus('Lichter aus'),
  wasKommt('Was kommt?'),
  spieluhr('Spieluhr'),
  wortraten('Wortraten'),
  codeKnacker('Code-Knacker'),
  sudoku('Traum-Sudoku'),
  logik('Logikrätsel'),
  schiebepuzzle('Schiebepuzzle'),
  rohre('Rohre verbinden'),
  waage('Waage'),
  memory('Memory'),
  schatten('Schattenbilder'),
  spiegel('Spiegelbild'),
  sternbild('Sternbild'),
  wasPasstNicht('Was passt nicht?');

  const MinigameType(this.label);

  final String label;
}

/// Gemeinsame Schnittstelle aller Minigames.
abstract class Puzzle {
  MinigameType get type;

  /// Rang 0–6 (ux-spec 8.7), bestimmt alle Parameter der Aufgabe. Ersetzt
  /// die Stufe 0–2. Rang 0 kommt ohne Lesen aus.
  int get rang;

  /// Fehler, für die Anpassung der Schwierigkeit.
  int get mistakes;

  bool get solved;

  /// Wortraten und Code-Knacker können scheitern (Kerzen aus, Versuche
  /// aufgebraucht). Dann gibt es ein neues Rätsel derselben Art, ohne
  /// Strafe.
  bool get failed => false;

  /// Hilfe (D15): stellt die Lösung **vollständig** her, danach ist
  /// [solved] wahr. false, wenn es nichts mehr zu lösen gibt. Die Aufrufer
  /// nutzen [loeseMitHilfe]; hier steht nur die Spiel-Logik.
  bool stelleLoesungHer();

  /// Dieses Rätsel wurde mit der Hilfe gelöst (kein Extra-Stern, zählt für
  /// den Rang wie ein Fehler).
  bool mitHilfe = false;

  /// Gibt es noch etwas zu lösen? (Der Reise-Vorrat liegt im Profil.)
  bool get canHint => !solved && !failed;

  /// Hilfe nach der Atemübung: löst das Rätsel vollständig und merkt sich
  /// die Hilfe. true, wenn das Rätsel danach gelöst ist.
  bool loeseMitHilfe() {
    if (!canHint) return false;
    if (!stelleLoesungHer() || !solved) return false;
    mitHilfe = true;
    return true;
  }

  /// „Fehler“ für den adaptiven Rang: eigene Fehler, plus einer für die
  /// Hilfe (D15). Nur so wird ein Hilfe-Rätsel nie als fehlerfrei gewertet.
  int get fehlerFuerRang => mistakes + (mitHilfe ? 1 : 0);
}

Puzzle createPuzzle(MinigameType type, int rang, Random rng) {
  final r = rang.clamp(0, rangMax);
  return switch (type) {
    MinigameType.rechnen => RechenPuzzle.generate(r, rng),
    MinigameType.lichterAus => LichterPuzzle.generate(r, rng),
    MinigameType.wasKommt => MusterPuzzle.generate(r, rng),
    MinigameType.spieluhr => SpieluhrPuzzle.generate(r, rng),
    MinigameType.wortraten => WortPuzzle.generate(r, rng),
    MinigameType.codeKnacker => CodePuzzle.generate(r, rng),
    MinigameType.sudoku => SudokuPuzzle.generate(r, rng),
    MinigameType.logik => LogikPuzzle.generate(r, rng),
    MinigameType.schiebepuzzle => SchiebePuzzle.generate(r, rng),
    MinigameType.rohre => RohrePuzzle.generate(r, rng),
    MinigameType.waage => WaagePuzzle.generate(r, rng),
    MinigameType.memory => MemoryPuzzle.generate(r, rng),
    MinigameType.schatten => SchattenPuzzle.generate(r, rng),
    MinigameType.wasPasstNicht => WasPasstNichtPuzzle.generate(r, rng),
    // Logik gebaut (Teil 2, Schritt 1), Oberfläche noch nicht: nicht im Topf
    // ([neueSpieleImTopf]), also nie erreichbar.
    MinigameType.spiegel => SpiegelPuzzle.generate(r, rng),
    // Angelegt (Enum, Texte, Zeitlimits), aber noch ohne Spiel. Nicht im Topf.
    MinigameType.sternbild => throw UnimplementedError(
      '${type.name}: noch nicht gebaut',
    ),
  };
}

/// Passt den Rang je Minigame an (ux-spec 8.7.5, Konzept F12–F14): viele
/// Fehler → leichter, fehlerfrei → schwerer, Grenzen R0 und R6.
class DifficultyTracker {
  DifficultyTracker({this.alter = 7, Map<MinigameType, int>? raenge}) {
    if (raenge != null) {
      for (final e in raenge.entries) {
        _rang[e.key] = e.value.clamp(0, rangMax);
      }
    }
  }

  /// Alter des Kindes (bestimmt den Startrang).
  final int alter;
  final Map<MinigameType, int> _rang = {};

  /// Gescheiterte Rätsel in Folge je Minigame (Schutz gegen Frust).
  final Map<MinigameType, int> _gescheitert = {};

  /// Alle 12 Ränge (für die Speicherung im Profil).
  Map<MinigameType, int> toMap() => {
    for (final t in MinigameType.values) t: rangFor(t),
  };

  /// Gespeicherter (adaptiver) Rang; ohne Eintrag der Startrang des Alters.
  int rangFor(MinigameType t) => _rang[t] ?? startRang(t, alter);

  /// Rätsel beendet. [schnell]: fehlerfrei in unter 30 % der Zeit (8.7.5,
  /// Schutz gegen Langeweile → Rang +2).
  void record(
    MinigameType t, {
    required int mistakes,
    bool failed = false,
    bool schnell = false,
  }) {
    final r = rangFor(t);
    if (failed) {
      final n = (_gescheitert[t] ?? 0) + 1;
      _gescheitert[t] = n;
      // Nach 2 gescheiterten Aufgaben in Folge: sofort 2 Ränge runter.
      _rang[t] = max(0, r - (n >= 2 ? 2 : 1));
      return;
    }
    _gescheitert[t] = 0;
    if (mistakes >= 3) {
      _rang[t] = max(0, r - 1);
    } else if (mistakes == 0) {
      _rang[t] = min(rangMax, r + (schnell ? 2 : 1));
    }
  }
}
