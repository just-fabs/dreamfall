import 'dart:ui';

import 'package:dreamfall/pixel/px.dart';
import 'package:flutter_test/flutter_test.dart';

/// Grummels Augen bei Radius 7, abgeschrieben aus der Design-Spec 1.7: Zeilen
/// −4 bis 0 ab seiner Mitte, die mittlere Spalte ist Spalte 0. `o` und `#`
/// Umriss und Pupille, `w` Augenweiß, `W` Glanzpunkt, `i` Iris, `-` Körper.
const augenNeu = [
  '...oww-----wwo...',
  '..oiW#i---iW#io..',
  '..oi##i---i##io..',
  '..oi##i---i##io..',
  '.o--ww-----ww--o.',
];
const augenBisher = [
  '...oo-------oo...',
  '..oowoo---oowoo..',
  '..oWwwo---oWwwo..',
  '.owwiwwo-owwiwwo.',
  '.ooi#io---oi#ioo.',
];

/// Prüft beide Augen Pixel für Pixel. [farbe] liefert die Farbe ab Grummels
/// Mitte. Weiter außen liegt, was er trägt.
void pruefeAugen(
  Color? Function(int x, int y) farbe,
  List<String> raster, {
  required int stufe,
  String wo = '',
}) {
  final farben = {
    'o': hex('#2b2420'),
    '#': hex('#2b2420'),
    'w': hex('#fbf7ee'),
    'W': hex('#ffffff'),
    'i': hex(stufe >= 4 ? '#8fd3ff' : '#ffd25e'),
  };
  for (final (zeile, text) in raster.indexed) {
    for (var x = -5; x <= 5; x++) {
      final y = zeile - 4, soll = farben[text[x + 8]];
      expect(
        farbe(x, y),
        soll ?? isNot(anyOf(null, isIn(farben.values))),
        reason: '$wo Stufe $stufe, $x $y',
      );
    }
  }
}
