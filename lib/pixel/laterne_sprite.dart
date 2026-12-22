// Wege-Laterne 8 × 14 und ihr Lichtkreis (Design-Spec 1.6). Umriss, Flamme
// und Licht sind in allen Welten gleich. Der Pfahl hat das Material der Welt,
// im Süßigkeitenwald auch das Dach und das unbeleuchtete Glas.

import 'dart:math';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:dreamfall/game/world.dart' show DreamWorld;
import 'package:dreamfall/pixel/px.dart';

enum LaternenBild { aus, klein, an1, an2, glut }

const _dach = ['...oo...', '.oooooo.', 'orrrrrro', '.oooooo.'];
const _dachZucker = ['...oo...', '.orrrro.', 'orrrrrro', '.oooooo.'];
const _pfahl = [
  '.oooooo.',
  '..oppo..',
  '..oPpo..',
  '..oPPo..',
  '.oPPPPo.',
  '.oooooo.',
];

const _glas = {
  LaternenBild.aus: ['.oHyyyo.', '.oyyyyo.', '.oyyyyo.', '.oykkyo.'],
  LaternenBild.klein: ['.oyyyyo.', '.oyyyyo.', '.oyyyyo.', '.oyhhyo.'],
  LaternenBild.an1: ['.oyhyyo.', '.oyhhyo.', '.ohwwho.', '.oyFFyo.'],
  LaternenBild.an2: ['.oyyhyo.', '.oyhhyo.', '.ohwwho.', '.oyFFyo.'],
  LaternenBild.glut: ['.oyyyyo.', '.oyyyyo.', '.oyyyyo.', '.oyGgyo.'],
};

const _tinte = '#2b1c12';

const _pfahlFarben = {
  DreamWorld.wolkenwiese: ('#fdf8ef', '#c9d2e6'),
  DreamWorld.spielzimmer: ('#f2c14e', '#d39b2a'),
  DreamWorld.unterwasser: ('#fbd8c4', '#e8a98f'),
  DreamWorld.suesswald: ('#ffffff', '#e0605a'),
};

final _sprites = <(DreamWorld, LaternenBild), PixelSprite>{};

PixelSprite laternenSprite(DreamWorld welt, LaternenBild bild) =>
    _sprites.putIfAbsent((welt, bild), () {
      final zucker = welt == DreamWorld.suesswald;
      final leuchtet = bild != LaternenBild.aus && bild != LaternenBild.glut;
      final (hell, dunkel) = _pfahlFarben[welt]!;
      return PixelSprite(
        [...zucker ? _dachZucker : _dach, ..._glas[bild]!, ..._pfahl],
        {
          'o': _tinte,
          'r': zucker ? '#ffffff' : '#74492a',
          'y': leuchtet
              ? '#ffd25e'
              : zucker
              ? _tinte
              : '#8f857a',
          'H': '#bdb3a7',
          'k': zucker ? '#8f857a' : _tinte,
          'h': '#fff6c2',
          'w': '#ffffff',
          'F': '#ff9a5c',
          'G': '#ff9a5c',
          'g': '#d99a2b',
          'p': hell,
          'P': dunkel,
        },
      );
    });

/// Radius des Lichtkreises. Sein Bild ist `2 * lichtkreisRadius + 1` breit.
const lichtkreisRadius = 13;

final _lichtkreise = <(Color, int), ui.Image>{};

/// Lichtkreis in [stufe] 1 (halb) oder 2 (ganz, mit Rand in der Farbe
/// [rand]). Das Muster passt zu einer Kachelmitte: Deren Koordinaten sind
/// immer durch 4 teilbar.
ui.Image lichtkreisBild(Color rand, int stufe) =>
    _lichtkreise.putIfAbsent((rand, stufe), () {
      const m = lichtkreisRadius;
      final licht = hex('#fff6c2');
      final rec = ui.PictureRecorder();
      final g = Px(Canvas(rec));
      for (var y = -m; y <= m; y++) {
        for (var x = -m; x <= m; x++) {
          final d = sqrt(x * x + y * y);
          final grenze = d < 8
              ? 4 * stufe
              : d < 12.5
              ? 2 * stufe
              : 0;
          if (bayer[y & 3][x & 3] < grenze) g.px(m + x, m + y, licht);
        }
      }
      if (stufe == 2) {
        for (var k = 0; k < 24; k++) {
          final a = k * pi / 12;
          g.px((m + cos(a) * m).round(), (m + sin(a) * m).round(), rand);
        }
      }
      g.flush();
      return rec.endRecording().toImageSync(2 * m + 1, 2 * m + 1);
    });
