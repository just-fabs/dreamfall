// Schäfchen 16 × 10 und seine Zzz (Design-Spec 1.4). In allen Welten gleich.
// Das goldene Glöckchen sitzt in jedem Bild an derselben Stelle.

import 'package:dreamfall/pixel/px.dart';

enum SchafBild {
  steht,
  tapst,
  wackelt,
  schlaeft1,

  /// Ausgeatmet, eine Zeile flacher.
  schlaeft2,
}

const _farben = {
  'o': '#2b1c12',
  'w': '#ffffff',
  'W': '#d9dfe8',
  'f': '#4a3b36',
  'c': '#d9dfe8',
  'e': '#ffffff',
  'y': '#ffd25e',
  'Y': '#d99a2b',
};

final Map<SchafBild, PixelSprite> _bilder = {
  SchafBild.steht: PixelSprite(const [
    '..ooo.ooo.......',
    '.owwwowwwooooo..',
    'owwwwwwwwwofffo.',
    'owwwwwwwwffffffo',
    '.owwwwwwwwffeffo',
    'owwwwwwwwwyffffo',
    'owwwwwwwwwyyooo.',
    '.oWWWWWWWWWYo...',
    '..ofo....ofo....',
    '.oo.oo..oo.oo...',
  ], _farben),
  SchafBild.tapst: PixelSprite(const [
    '..ooo.ooo.......',
    '.owwwowwwooooo..',
    'owwwwwwwwwofffo.',
    'owwwwwwwwffffffo',
    '.owwwwwwwwffeffo',
    'owwwwwwwwwyffffo',
    'owwwwwwwwwyyooo.',
    '.oWWWWWWWWWYo...',
    '..ofo....ofo....',
    '..ooo....ooo....',
  ], _farben),
  SchafBild.wackelt: PixelSprite(const [
    '..ooo.ooo.......',
    '.owwwowwwooooo..',
    'owwwwwwwwwofffo.',
    'owwwwwwwwffffffo',
    'owwwwwwwwwffeffo',
    '.owwwwwwwwyffffo',
    'owwwwwwwwwyyooo.',
    '.oWWWWWWWWWYo...',
    '..ofo....ofo....',
    '.oo.oo..oo.oo...',
  ], _farben),
  SchafBild.schlaeft1: PixelSprite(const [
    '..ooo.ooo.......',
    '.owwwowwwooooo..',
    'owwwwwwwwwofffo.',
    'owwwwwwwwffffffo',
    '.owwwwwwwwfccffo',
    'owwwwwwwwwyffffo',
    'owwwwwwwwwyyooo.',
    'owwwwwwwwwwYo...',
    '.oWWWWffWWWoo...',
    '..ooooooooo.....',
  ], _farben),
  SchafBild.schlaeft2: PixelSprite(const [
    '..ooo.ooo.......',
    '.owwwowwwooooo..',
    'owwwwwwwwwofffo.',
    'owwwwwwwwffffffo',
    '.owwwwwwwwfccffo',
    'owwwwwwwwwyffffo',
    'owwwwwwwwwyYooo.',
    '.oWWWWffWWWoo...',
    '..ooooooooo.....',
  ], _farben),
};

PixelSprite schafSprite(SchafBild bild) => _bilder[bild]!;

/// Zzz, weiß mit rundum 1 px Tinte.
final _zKlein = PixelSprite(const [
  'ooooo',
  'owwwo',
  'oowoo',
  'owooo',
  'owwwo',
  'ooooo',
], _farben);
final _zGross = PixelSprite(const [
  'ooooo',
  'owwwo',
  'ooowo',
  'oowoo',
  'owooo',
  'owwwo',
  'ooooo',
], _farben);

/// Zeichnet ein Z. ([x], [y]) ist sein linkes oberes weißes Pixel.
void zeichneSchafZ(Px g, num x, num y, {required bool gross}) =>
    g.image((gross ? _zGross : _zKlein).image, x - 1, y - 1);
