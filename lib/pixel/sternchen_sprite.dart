// Sternchen im Labyrinth (UX-Spec 9.3): Mut-Stern 9 × 9 und Funkel-Kreuz.

import 'package:dreamfall/pixel/px.dart';

/// Raster aus der Spec 9.3. o Tinte, h hell, y gelb, d dunkelgelb.
const sternchenRaster = [
  '....o....',
  '...oho...',
  'ooohhyooo',
  'ohhhhyyyo',
  '.ohhyyyo.',
  '..oyyyo..',
  '.oyyyddo.',
  '.oyo.odo.',
  '.oo...oo.',
];

const sternchenFarben = {
  'o': '#2b1c12',
  'h': '#fff6c2',
  'y': '#ffd25e',
  'd': '#d99a2b',
};

final sternchenSprite = PixelSprite(sternchenRaster, sternchenFarben);

/// Funkel-Kreuz (9.1): Plus aus 3 × 3 Pixeln, Mitte `#ffffff`, Arme
/// `#fff6c2`, kein Umriss. [cx], [cy] ist das Mittel-Pixel.
void funkelKreuz(Px g, num cx, num cy) {
  final arm = hex('#fff6c2');
  g.px(cx - 1, cy, arm);
  g.px(cx + 1, cy, arm);
  g.px(cx, cy - 1, arm);
  g.px(cx, cy + 1, arm);
  g.px(cx, cy, hex('#ffffff'));
}
