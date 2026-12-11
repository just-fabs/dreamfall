// Weiter- und Zweit-Knöpfe der Bildszenen (ux-spec 8.4): echte Knöpfe mit
// Hintergrund statt eines nackten Pfeils. Maße, Ort und Mindestgrößen an
// einer Stelle, damit Screens und Test dieselben Werte benutzen.

import 'dart:math';

import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:flutter/widgets.dart';

/// „Weiter“ kompakt (K): Breite in Bühnen-Pixeln.
const weiterBreite = 72.0;

/// „Weiter“ kompakt (K): linke Kante. Rechts bleiben 6 px Rand
/// (x = 128 − 6 − 72 = 50); der Lautsprecher links (6, 240, 18, 18) bleibt
/// frei.
const weiterX = 50.0;

/// Höhe K: `max(22, ceil(56 / s))` Bühnen-px (bei 3× = 22 = 66 dp, bei 2,5×
/// = 23), damit die Fläche auch auf kleinen Geräten ≥ 56 dp hoch ist.
double weiterHoehe(double s) => max(22.0, (56 / s).ceilToDouble());

/// Oben-Kante K: 6 px über dem unteren Bühnenrand (bei 22 hoch: y = 238).
double weiterY(double s) => buehneH - 6 - weiterHoehe(s);

/// Zweitknopf (Z): Mindesthöhe 20 Bühnen-px, nie unter 48 dp (8.4).
double zweitHoehe(double s) => knopfKante(20, s);

/// Setzt den „Weiter“-Knopf (K) an seinen Platz unten rechts.
Widget weiterKnopfAn(
  BuehneMass m, {
  required VoidCallback onTap,
  Key? key = const ValueKey('weiter'),
}) {
  final s = m.s;
  return m.at(
    weiterX,
    weiterY(s),
    weiterBreite,
    weiterHoehe(s),
    KinderKnopf(
      key: key,
      s: s,
      label: 'Weiter',
      semantik: 'Weiter',
      w: weiterBreite,
      h: weiterHoehe(s),
      stil: KnopfStil.weiter,
      pfeil: true,
      onTap: onTap,
    ),
  );
}
