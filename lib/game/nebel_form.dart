// Form der Nebelkante, solange eine Wege-Laterne den Nebel hält (Design-Spec
// 1.6, „Nebelkante am Licht“): Das Licht drückt sie ein, daneben staut sich
// der Nebel. Das ist nur Optik, alle Regeln rechnen mit der Haltelinie.

import 'dart:math';

/// Halbe Breite der Delle und des Fußes der Lichtglocke in px.
const nebelDelleBreite = 24;

/// So hoch reicht der gestaute Nebel höchstens über die Haltelinie, in px.
const nebelStauHoehe = 8;

/// Versatz der Kante zur Haltelinie im Abstand [u] px von der Kreuzungsmitte.
/// Positiv ist nach unten.
int nebelVersatz(int u) => _versatz[min(u.abs(), _versatz.length - 1)];

// Ab 60 px bleibt der Versatz gleich.
final _versatz = [for (var d = 0; d <= 60; d++) _versatzBei(d)];

int _versatzBei(int d) {
  if (d <= nebelDelleBreite) {
    return (3 * sqrt(1 - d * d / (nebelDelleBreite * nebelDelleBreite)))
        .round();
  }
  if (d <= 32) return -(nebelStauHoehe * sin((d - 24) / 16 * pi)).round();
  return -(nebelStauHoehe - min<int>(4, ((d - 32) / 5).round()));
}

/// Acht Wirbel-Blöcke (2 × 2 px) an den Flanken: linke obere Ecke, gemessen
/// von Kreuzungsmitte und Haltelinie.
const nebelStauWirbel = [
  (-31, -4),
  (-28, -1),
  (-34, -1),
  (-25, 4),
  (-38, -3),
  (-42, 0),
  (26, 1),
  (24, 4),
];

/// Die Kante während eines Halts, in ganzen Welt-Pixeln.
class NebelForm {
  const NebelForm({
    required this.linie,
    required this.mitte,
    required this.anteil,
    required this.welle,
  });

  /// Haltelinie: So hoch läge die Kante ohne Welle und ohne Licht.
  final int linie;

  /// Spalte der Kreuzungsmitte.
  final int mitte;

  /// Übergang von der Welle (0) in die ganze Form (1).
  final double anteil;

  /// Versatz der gewöhnlichen Wellenkante in einer Spalte.
  final int Function(int x) welle;

  /// Steht die Kante still in ihrer ganzen Form?
  bool get steht => anteil >= 1;

  /// So weit ist die Kante in Spalte [x] durch das Licht verschoben.
  int hub(int x) => (nebelVersatz(x - mitte) * anteil).round();

  /// Oberste Nebelzeile in Spalte [x]. Der Umriss liegt 1 px darüber.
  int kante(int x) {
    final ziel = nebelVersatz(x - mitte);
    if (steht) return linie + ziel;
    final w = welle(x);
    return linie + (w + (ziel - w) * anteil).round();
  }
}
