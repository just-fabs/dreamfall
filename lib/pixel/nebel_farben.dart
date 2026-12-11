// Regenbogen-Nebel (ux-spec 8.3.1): Farbzyklus als reine Funktion.
//
// 7 Pastellphasen, Zyklus 24 s. Die Farbe einer Spalte ist eine Funktion
// von (x, t): Die Phase wandert über die Bühnenbreite (Versatz 9 s). Der
// Übergang zur nächsten Phase ist ein Bayer-Dither (4 × 4) im letzten
// Drittel der Phase, nie ein Verlauf. Nichts hier kennt Flame oder Canvas,
// damit der Zyklus ohne Spiel getestet werden kann.

import 'dart:ui';

import 'package:dreamfall/pixel/px.dart';

/// Eine Phase des Nebelzyklus.
class NebelPhase {
  const NebelPhase(
    this.name,
    this._fuellung,
    this._wirbel,
    this._kante,
    this.dauer, {
    this.blauLila = false,
  });

  final String name;
  final String _fuellung;
  final String _wirbel;
  final String _kante;

  /// Dauer in Sekunden.
  final double dauer;

  /// Blau und Lila: Spielgrafik, höchstens 25 % der Zykluszeit (Farbregel 2.1).
  final bool blauLila;

  /// Opake Fläche unter der Kante.
  Color get fuellung => hex(_fuellung);

  /// Hellere Farbe der Wirbel-Blöcke.
  Color get wirbel => hex(_wirbel);

  /// Helle Kantenfarbe (2 px unter dem braunen Umriss).
  Color get kante => hex(_kante);

  /// Rohe Hex-Werte für Tests (Sättigung/Helligkeit).
  String get fuellungHex => _fuellung;
}

/// Die 7 Phasen aus ux-spec 8.3.1 (Reihenfolge = Zyklus).
const nebelPhasen = <NebelPhase>[
  NebelPhase('Rosa', '#f4a6c0', '#f9c6d8', '#ffe3ee', 3.6),
  NebelPhase('Koralle', '#ffb27a', '#ffcaa0', '#ffe6d0', 3.6),
  NebelPhase('Gelb', '#ffe07a', '#ffeca8', '#fff6d6', 3.6),
  NebelPhase('Mint', '#8fe3b0', '#b4efcb', '#dcf8e8', 3.6),
  NebelPhase('Türkis', '#7fd6d0', '#a6e4df', '#d2f3f0', 3.6),
  NebelPhase('Blau', '#8fc4f0', '#b4d8f6', '#daeafb', 3.0, blauLila: true),
  NebelPhase('Lila', '#b9a6ec', '#d0c3f4', '#e8e0fa', 3.0, blauLila: true),
];

/// Indizes der Phasen, die in Szenen gern gezeigt werden (Pfützen u. Ä.).
const nebelRosa = 0;
const nebelKoralle = 1;
const nebelGelb = 2;
const nebelMint = 3;
const nebelTuerkis = 4;

/// Umriss der Wolkenkante: immer Braun, nie Blau/Lila (8.3.1 Regel 4).
const nebelUmrissHex = '#4a2f1b';

/// Zykluslänge in Sekunden (7 Phasen).
final double nebelZyklus = nebelPhasen.fold(0.0, (s, p) => s + p.dauer);

/// Der Zyklus braucht über die ganze Bühnenbreite so viele Sekunden Versatz.
const nebelVersatzSekunden = 9.0;

/// Der Dither beginnt nach diesem Anteil der Phase (letztes Drittel).
const nebelDitherAb = 2 / 3;

/// Anteil von Blau + Lila an der Zykluszeit (soll ≤ 0,25 sein).
double nebelAnteilBlauLila() =>
    nebelPhasen.where((p) => p.blauLila).fold(0.0, (s, p) => s + p.dauer) /
    nebelZyklus;

/// Position im Zyklus: Phase und Fortschritt 0…1 in dieser Phase.
({int phase, double fortschritt}) nebelStand(double sekunden) {
  var z = sekunden % nebelZyklus;
  if (z < 0) z += nebelZyklus;
  for (var i = 0; i < nebelPhasen.length; i++) {
    final d = nebelPhasen[i].dauer;
    if (z < d) return (phase: i, fortschritt: z / d);
    z -= d;
  }
  return (phase: nebelPhasen.length - 1, fortschritt: 1);
}

/// Phasen-Index des Pixels ([x], [y]) zur Zeit [t] — die Kernfunktion.
///
/// [x01] ist die Lage über die Bühnenbreite (0 links … 1 rechts). Die Phase
/// wandert von links nach rechts: Wer weiter rechts steht, sieht die Farbe
/// erst später (Versatz [nebelVersatzSekunden] über die Breite). Im letzten
/// Drittel der Phase mischt ein Bayer-Dither die nächste Phase ein.
///
/// [x] und [y] sind Pixelkoordinaten und wählen nur die Dither-Zelle.
int nebelPhaseAn(double t, double x01, int x, int y) {
  final st = nebelStand(t - nebelVersatzSekunden * x01);
  if (st.fortschritt <= nebelDitherAb) return st.phase;
  final mix = (st.fortschritt - nebelDitherAb) / (1 - nebelDitherAb);
  final naechste = (st.phase + 1) % nebelPhasen.length;
  return bayer[y & 3][x & 3] < mix * 16 ? naechste : st.phase;
}

/// „Animationen entfernen“ (8.3.1): Der Zyklus steht, links Gelb, mittig
/// Mint, rechts Türkis, ohne Dither. [x01] 0…1.
int nebelPhaseStatisch(double x01) => x01 < 1 / 3
    ? nebelGelb
    : x01 < 2 / 3
    ? nebelMint
    : nebelTuerkis;

/// Die Farben je Spalte für Bühnenspalten [x0] … [x1] (einschließlich), vier
/// Dither-Zeilen: `result[x - x0][y & 3]` ist ein Phasenindex.
///
/// Das ist die Performance-Vorgabe aus 8.15 Punkt 6: Die Farbe hängt nur von
/// (x, t, y & 3) ab, die Fläche darunter ist ein vertikal gekacheltes
/// 4-Zeilen-Band. Pro Bild müssen nur die Kantenzeilen neu gezeichnet werden.
List<List<int>> nebelBand(
  double t,
  int x0,
  int x1,
  double breite, {
  bool statisch = false,
}) => [
  for (var x = x0; x <= x1; x++)
    [
      for (var y = 0; y < 4; y++)
        statisch
            ? nebelPhaseStatisch((x / breite).clamp(0.0, 1.0).toDouble())
            : nebelPhaseAn(t, (x / breite).clamp(0.0, 1.0).toDouble(), x, y),
    ],
];
