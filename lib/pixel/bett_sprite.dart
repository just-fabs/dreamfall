// Schäfchen-Bett 18 × 8 (Design-Spec 1.5): in allen Welten dieselbe Form, nur
// das Material wechselt.

import 'package:dreamfall/game/world.dart' show DreamWorld;
import 'package:dreamfall/pixel/px.dart';

const bettBreite = 18;

/// Ab dieser Zeile liegt der Bettrand vor den Schäfchen.
const bettRandAb = 5;

const _bett = [
  '..oooooooooooooo..',
  '.oaaaaaaaaaaaaaao.',
  'oaaccccccccccccaao',
  'oaccccccccccccccao',
  'oabccccccccccccbao',
  'oabbbbbbbbbbbbbbao',
  '.obbbbbbbbbbbbbbo.',
  '..oooooooooooooo..',
];

/// Rippen der Muschel.
const _rippen = '.oabaaabaabaaabao.';

const _farben = {
  DreamWorld.wolkenwiese: ('#ffffff', '#bfcbe3', '#ffb3c6'),
  DreamWorld.spielzimmer: ('#f2c14e', '#d39b2a', '#e8504a'),
  DreamWorld.unterwasser: ('#fbd8c4', '#e8a98f', '#e6f2f2'),
  DreamWorld.suesswald: ('#fff0f3', '#f6a7b8', '#fff7ec'),
};

final _sprites = <(DreamWorld, bool), PixelSprite>{};

/// Das Bett der [welt] oder nur sein vorderer Rand (Zeilen ab [bettRandAb]).
PixelSprite bettSprite(DreamWorld welt, {bool nurRand = false}) =>
    _sprites.putIfAbsent((welt, nurRand), () {
      final (rand, schatten, kissen) = _farben[welt]!;
      final rows = [..._bett];
      if (welt == DreamWorld.unterwasser) rows[1] = _rippen;
      return PixelSprite(nurRand ? rows.sublist(bettRandAb) : rows, {
        'o': '#2b1c12',
        'a': rand,
        'b': schatten,
        'c': kissen,
      });
    });
