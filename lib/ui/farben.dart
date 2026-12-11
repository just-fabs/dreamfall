import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Farb-Token der Kinder-Oberfläche mit belegtem Kontrast (Review R1-08/R1-09).
///
/// Regel (ux-spec 2.1): kein Blau als UI-Akzent — Aktionen sind Gold/Orange.
/// Regel (ux-spec 2.2): Text auf Holz braucht 4,5 : 1, weil `pixelText` bei den
/// üblichen Skalierungen unter 24 px liegt.
abstract final class KinderFarben {
  /// Holzfläche der Schilder (war `#a0703f` = 3,90 : 1 mit Creme).
  static const holz = Color(0xFF8D6136);

  /// Dunkleres Holz für Ränder und Schatten.
  static const holzDunkel = Color(0xFF74492A);

  /// Creme-Schrift auf [holz] = 4,89 : 1.
  static const creme = Color(0xFFFFF3D6);

  /// Sekundär-Text (Statuszeile) auf [holz] = 4,89 : 1.
  static const status = Color(0xFFFFF3D6);

  /// Banderole (war `#e0605a` = 3,18 : 1 mit Creme).
  static const banderole = Color(0xFFB8443F);

  /// Akzent für Aktionen (vorher hellblau `#cfe3ff`).
  static const aktionHex = '#ffd25e';
  static const aktion = Color(0xFFFFD25E);

  /// Schrift auf [aktion] = 8,54 : 1.
  static const aktionText = Color(0xFF4A2F1B);

  /// WCAG-2.1-Kontrastverhältnis zweier Farben (1 … 21).
  static double kontrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hell = math.max(la, lb);
    final dunkel = math.min(la, lb);
    return (hell + 0.05) / (dunkel + 0.05);
  }
}
