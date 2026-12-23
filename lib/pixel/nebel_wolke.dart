import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';

/// Nebelwölkchen 10 × 8, zu dem Grummel nach dem Finden wird (Design-Spec
/// 1.7): die Form der Wolke am Himmel, dazu zwei Augenpunkte.
const nebelWolke = [
  '...oooo...',
  '..owwwwo..',
  '.oowwwwwo.',
  'owwwwwwwwo',
  'owwkwwkwwo',
  'oWwwwwwwWo',
  '.oWWWWWWo.',
  '..oooooo..',
];

/// Zeichnet das Wölkchen in den Farben von [phase], linke obere Ecke
/// ([x], [y]). Von je 16 Pixeln bleiben [dichte] stehen; das Muster hängt am
/// Wölkchen, damit beim Sinken nichts flimmert.
void drawNebelWolke(Px g, int x, int y, NebelPhase phase, {int dichte = 16}) {
  final farben = {
    'o': hex(nebelUmrissHex),
    'w': phase.kante,
    'W': phase.fuellung,
    'k': hex('#2b2420'),
  };
  for (final (dy, zeile) in nebelWolke.indexed) {
    for (var dx = 0; dx < zeile.length; dx++) {
      final farbe = farben[zeile[dx]];
      if (farbe == null || bayer[dy & 3][dx & 3] >= dichte) continue;
      g.px(x + dx, y + dy, farbe);
    }
  }
}
