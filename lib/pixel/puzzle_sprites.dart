// Sprites der Minigames aus Mockup v5 plus Herz und Pilz für 6×6-Sudoku.

import 'dart:ui' show Color;

import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';

/// 10×10-Symbole: Mond, Stern, Wolke, Schaf, Herz, Pilz.
final symbolSprites = [
  PixelSprite(
    [
      '...ooo....',
      '..oyyo....',
      '.oyyo.....',
      'oyyyo.....',
      'oyyyo.....',
      'oyyyo.....',
      'oyyyyo....',
      '.oyyyyooo.',
      '..oyyyyyo.',
      '...ooooo..',
    ],
    {'o': out, 'y': '#ffd25e'},
  ),
  PixelSprite(
    [
      '....oo....',
      '...oppo...',
      '...oppo...',
      'oooppppooo',
      'oppppppppo',
      '.oppppppo.',
      '..oppppo..',
      '.oppooppo.',
      'opoo..oopo',
      'oo......oo',
    ],
    {'o': out, 'p': '#ff8fb0'},
  ),
  PixelSprite(
    [
      '..........',
      '...oooo...',
      '..owwwwo..',
      '.oowwwwwo.',
      'owwwwwwwwo',
      'owwwwwwwwo',
      'oWwwwwwwWo',
      '.oWWWWWWo.',
      '..oooooo..',
      '..........',
    ],
    {'o': out, 'w': '#ffffff', 'W': '#a9cdf0'},
  ),
  PixelSprite(
    [
      '..........',
      '..oooooo..',
      '.owwwwwwo.',
      'owwwwwwwwo',
      'owwffffwwo',
      'owfeffefwo',
      'owffffffwo',
      '.owffffwo.',
      '..oWWWWo..',
      '...oooo...',
    ],
    {'o': out, 'w': '#ffffff', 'W': '#d9dfe8', 'f': '#4a3b36', 'e': '#ffffff'},
  ),
  PixelSprite(
    [
      '..........',
      '.ooo..ooo.',
      'oppwoopppo',
      'opwppppppo',
      'opppppppPo',
      '.opppppPo.',
      '..opppPo..',
      '...oPPo...',
      '....oo....',
      '..........',
    ],
    {'o': out, 'p': '#ff6f9a', 'P': '#d9407a', 'w': '#ffd0e0'},
  ),
  PixelSprite(
    [
      '...oooo...',
      '.oorrwroo.',
      'orwrrrrwro',
      'orrrrwrrro',
      'oooooooooo',
      '...owwo...',
      '...owwo...',
      '..owwwwo..',
      '..oooooo..',
      '..........',
    ],
    {'o': out, 'r': '#ff6f7a', 'w': '#fff6ea'},
  ),
];

const _house = [
  '....oo....',
  '...oHHo...',
  '..oHHHHo..',
  '.oHHHHHHo.',
  'oooooooooo',
  '.owwwwwwo.',
  '.owwoowwo.',
  '.owwoowwo.',
  '.owwoowwo.',
  '.oooooooo.',
];

/// Häuser in Rot, Blau, Gelb, Grün, Orange (5 Bewohner ab R6).
final houseSprites = [
  for (final c in ['#e8504a', '#3f86d6', '#f2c14e', '#5fa872', '#ff9a5c'])
    PixelSprite(_house, {'o': out, 'H': c, 'w': '#fff6df'}),
];

/// Spiegelbild (ux-spec 10.2): Glyphen 5 × 5 für Stern-Feld und Mond-Feld,
/// in Tinte auf Gold bzw. Orange. Gleiche Bilder wie im freigegebenen Mockup.
const spiegelSternGlyph = ['..#..', '.###.', '#####', '.###.', '.#.#.'];
const spiegelMondGlyph = ['.###.', '##...', '#....', '##...', '.###.'];

/// Sternbild (ux-spec 10.3): Würfelpunkt-Schild 12 × 12 (Rand Tinte, innen
/// Pergament 10 × 10, Punkte 2 × 2 in Tinte) mit den Punktbildern 1 bis 5.
/// Die Punkte liegen auf (1, 1), (7, 1), (4, 4), (1, 7), (7, 7) im Innenraum,
/// damit die Mitte des Bildes genau mittig sitzt (Mockup `DICE`).
const wuerfelPunktOrte = <int, List<(int, int)>>{
  1: [(4, 4)],
  2: [(1, 1), (7, 7)],
  3: [(1, 1), (4, 4), (7, 7)],
  4: [(1, 1), (7, 1), (1, 7), (7, 7)],
  5: [(1, 1), (7, 1), (4, 4), (1, 7), (7, 7)],
};

List<String> wuerfelSchildZeilen(int n) {
  final z = [
    for (var y = 0; y < 12; y++)
      [
        for (var x = 0; x < 12; x++)
          (x == 0 || y == 0 || x == 11 || y == 11) ? 'o' : 'p',
      ],
  ];
  for (final (dx, dy) in wuerfelPunktOrte[n]!) {
    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 2; x++) {
        z[1 + dy + y][1 + dx + x] = 'o';
      }
    }
  }
  return [for (final r in z) r.join()];
}

/// Das Würfelpunkt-Schild mit [n] Punkten (1 bis 5).
final wuerfelSchilder = [
  for (var n = 1; n <= 5; n++)
    PixelSprite(wuerfelSchildZeilen(n), {'o': '#2b1c12', 'p': '#f7e9c6'}),
];

const neqGlyph = ['....#..', '#######', '...#...', '#######', '..#....'];
const eqGlyph = ['.......', '#######', '.......', '#######', '.......'];
const checkGlyph = [
  '......#',
  '.....##',
  '#...##.',
  '##.##..',
  '.###...',
  '..#....',
];
const crossGlyph = ['#....#', '.#..#.', '..##..', '..##..', '.#..#.', '#....#'];
const noteGlyph = [
  '..###',
  '..#.#',
  '..#.#',
  '..#..',
  '###..',
  '###..',
  '.#...',
];

const _candleRows = [
  '...o....',
  '..oyo...',
  '..oyyo..',
  '.oyYyo..',
  '.oyYYo..',
  '..oYo...',
  '...k....',
  '..oooo..',
  '.owwwwo.',
  '.owwwWo.',
  '.owwwWo.',
  '.owwwWo.',
  '.owwwWo.',
  '.owwwWo.',
  '.owwwWo.',
  '.owwwWo.',
  'oooooooo',
  '.ogggGo.',
];
const _candlePal = {
  'o': out, 'y': '#ffe07a', 'Y': '#ff9a3c', 'k': '#2b2420', //
  'w': '#fff6ea', 'W': '#e8d6bd', 'g': '#ffd25e', 'G': '#d99a2b',
};
final candleLit = PixelSprite(_candleRows, _candlePal);
final candleOut = PixelSprite(_candleRows.sublist(6), _candlePal);

const _star12 = [
  '.....oo.....',
  '....oyyo....',
  '....oyyo....',
  'oooooyyooooo',
  'oyyyyyyyyyyo',
  '.oyykyykyyo.',
  '..oyyyyyyo..',
  '..oyymmyyo..',
  '.oyyyyyyyyo.',
  '.oyyyooyyyo.',
  'oyyoo..ooyyo',
  'ooo......ooo',
];
final starAwake = PixelSprite(_star12, {
  'o': '#b8772a', 'y': '#ffe07a', 'k': out, 'm': '#d9a93a', //
});
final starAsleep = PixelSprite(_star12, {
  'o': '#16223a', 'y': '#3d5a80', 'k': '#8fb3d9', 'm': '#3d5a80', //
});

const _gem = [
  '..oooo..',
  '.ohwcco.',
  'ohwcccco',
  'occcccco',
  'occcccCo',
  '.oCccCo.',
  '..oCCo..',
  '...oo...',
];

/// Traum-Edelsteine: Rot, Blau, Grün, Gelb, Rosa, Braun (6 Farben, 8.8.1).
final gemSprites = [
  for (final p in [
    ('#ff8f86', '#e8504a', '#a8302c'),
    ('#8fc0f5', '#3f86d6', '#285a9e'),
    ('#8fe0a2', '#3fae5f', '#2a7a42'),
    ('#ffe08a', '#f2b53d', '#b07c1c'),
    ('#ffc4d6', '#ff8fb0', '#c9587c'),
    ('#d8a878', '#8d6136', '#5a3a1c'),
  ])
    PixelSprite(_gem, {
      'o': out, 'h': p.$1, 'w': '#ffffff', 'c': p.$2, 'C': p.$3, //
    }),
];

/// Bild-Hinweise fürs Wortraten.
PixelSprite? wordPicture(String? key) => switch (key) {
  'moon' => symbolSprites[0],
  'star' => symbolSprites[1],
  'cloud' => symbolSprites[2],
  'sheep' => sheepSprite,
  'ball' => ballSprite,
  'mush' => mushSprite,
  'dog' => dogSprite,
  'duck' => duckSprite,
  'owl' => owlSprite,
  'hedgehog' => hedgehogSprite,
  'mouse' => mouseA,
  'teddy' => teddySprite,
  _ => null,
};

/// Code-Knacker (Spec 8.8.1): Farben in Spec-Reihenfolge, je Farbe ein
/// eigenes 5 × 5-Symbol, damit die Information **nie nur über Farbe** läuft
/// (Spec 2.7). Index = Farbnummer im Rätsel (Rot, Gelb, Grün, Blau, Rosa,
/// Braun).
const codeFarbNamen = ['Rot', 'Gelb', 'Grün', 'Blau', 'Rosa', 'Braun'];
const codeSymbolNamen = [
  'Punkt',
  'Plus',
  'Kreuz',
  'Quadrat',
  'Herz',
  'Dreieck',
];

/// Welcher Edelstein (Index in [gemSprites]) zur Code-Farbe gehört.
const codeGemIndex = [0, 3, 2, 1, 4, 5];

/// Symbole, je 5 Zeilen à 5 Zeichen (`#` = gezeichnet).
const codeSymbole = <List<String>>[
  ['.....', '.###.', '.###.', '.###.', '.....'], // Punkt (3 × 3, R4a-01)
  ['..#..', '..#..', '#####', '..#..', '..#..'], // Plus
  ['#...#', '.#.#.', '..#..', '.#.#.', '#...#'], // Kreuz
  ['#####', '#...#', '#...#', '#...#', '#####'], // Quadrat
  ['.#.#.', '#####', '#####', '.###.', '..#..'], // Herz (nicht wie Punkt)
  ['..#..', '.###.', '.###.', '#####', '#####'], // Dreieck
];

/// Farbe des Symbols auf dem Stein: Creme auf Braun, sonst dunkel (Kontrast
/// mindestens 3 : 1 für Grafik).
const codeSymbolFarben = [
  '#2b1c12',
  '#2b1c12',
  '#2b1c12',
  '#2b1c12',
  '#2b1c12',
  '#fff3d6',
];

/// Grundfarben der flachen Code-Knacker-Steine, Index = Farbnummer im Rätsel
/// (Rot, Gelb, Grün, Blau, Rosa, Braun).
const codeSteinFarben = [
  '#e8504a',
  '#f2b53d',
  '#3fae5f',
  '#3f86d6',
  '#ff8fb0',
  '#8d6136',
];

/// Randfarbe der Steine (Spec 8.8.1: Umriss `#2b2420`).
const codeSteinRand = '#2b2420';

/// Ist (spalte, zeile) Teil der runden Scheibe mit Kantenlänge [n]?
/// Bei n = 8 ergibt das 52 Pixel (Ecken abgeschnitten).
bool inCodeScheibe(int spalte, int zeile, int n) {
  final m = (n - 1) / 2;
  final dx = spalte - m, dy = zeile - m;
  return dx * dx + dy * dy <= (n / 2) * (n / 2) - 0.5;
}

void _scheibe(Px g, double x, double y, int n, Color farbe) {
  for (var r = 0; r < n; r++) {
    var c = 0;
    while (c < n) {
      if (!inCodeScheibe(c, r, n)) {
        c++;
        continue;
      }
      final von = c;
      while (c < n && inCodeScheibe(c, r, n)) {
        c++;
      }
      g.rect(x + von, y + r, c - von, 1, farbe);
    }
  }
}

/// Code-Knacker-Stein (R4a-01): flache Scheibe in der Farbe der Spielfarbe
/// [farbe], 5 × 5-Symbol mittig darauf. Die Farbe überwiegt (Symbol höchstens
/// 17 der 52 Pixel bei [n] = 8); das Symbol liegt immer innerhalb der Scheibe.
/// [n] ist die Kantenlänge der Scheibe (8 in den Zeilen, 11 in der Palette).
/// [rand] zeichnet einen 1 px breiten dunklen Rand außen herum.
void zeichneCodeStein(Px g, double x, double y, int farbe, {int n = 8, bool rand = false}) {
  if (rand) _scheibe(g, x - 1, y - 1, n + 2, hex(codeSteinRand));
  _scheibe(g, x, y, n, hex(codeSteinFarben[farbe]));
  final v = ((n - 5 + 1) ~/ 2).toDouble();
  glyph(g, codeSymbole[farbe], x + v, y + v, codeSymbolFarben[farbe]);
}
