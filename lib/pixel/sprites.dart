// Sprites aus den abgenommenen Mockups (v4, v5, v7) plus neue
// Traumbewohner für die Ränder. Jedes Zeichen ist ein Pixel, '.' ist leer.

import 'package:dreamfall/pixel/px.dart';

const out = '#2b2420';
const ink = '#2b1c12';

// ---------------------------------------------------------------- Figuren

const _kid = [
  '....oooooo......',
  '...orrrrrrooo...',
  '..orrrrrrrRRRoo.',
  '..orrrrrrrrRRwwo',
  '.owwwwwwwwwwowwo',
  '.ohhsssssshhooo.',
  '.ohssesssseshho.',
  '.ohskssssssksho.',
  '..ossssmmsssso..',
  '...oSssssssSo...',
  '..obbbbbbbbbbo..',
  '.obwbbwbbwbbwbo.',
  '.osbbwbbwbbwbso.',
  '..obBBwBBwBBbo..',
  '...obbbo.obbbo..',
  '...oooo...oooo..',
];
const _kidPal = {
  'o': out, 'r': '#e85a5a', 'R': '#b83f45', 'w': '#fdf8ef', //
  'h': '#7a4a2a', 's': '#ffd6b5', 'S': '#eab08a', 'e': out,
  'k': '#ff9f9f', 'm': '#c4605a', 'b': '#6aa6f0', 'B': '#4a7cc9',
};

const _girl = [
  '....oooooo......',
  '...oppppppooo...',
  '..opppppppPPPoo.',
  '..oppppppppPPwwo',
  '.owwwwwwwwwwowwo',
  '.ohhsssssshhooo.',
  'ohhssesssseshhho',
  'ohhsksssssskshho',
  'ohhosssmmsssohho',
  'oyyoSssssssSoyyo',
  '..oggggggggggo..',
  '.ogwggwggwggwgo.',
  '.osggwggwggwgso.',
  '..ogGGwGGwGGgo..',
  '..oGGGGGGGGGGo..',
  '...ooo....ooo...',
];
const _girlPal = {
  'o': out, 'p': '#ffd25e', 'P': '#d99a2b', 'w': '#fdf8ef', //
  'h': '#c0602a', 's': '#ffd6b5', 'S': '#eab08a', 'e': out,
  'k': '#ff9f9f', 'm': '#c4605a', 'y': '#ff8fb0', 'g': '#ff9fbe',
  'G': '#e07898',
};

/// Haarfarben aus F2: Rot, Blond, Schwarz, Braun.
enum Haarfarbe {
  rot('#c0602a'),
  blond('#e8c05a'),
  schwarz('#3a2a2e'),
  braun('#7a4a2a');

  const Haarfarbe(this.hex);

  final String hex;
}

enum Figur { junge, maedchen }

PixelSprite kidSprite(Figur f, Haarfarbe h) => switch (f) {
  Figur.junge => PixelSprite(_kid, _kidPal),
  Figur.maedchen => PixelSprite(_girl, _girlPal),
}.recolor({'h': h.hex});

// ------------------------------------------------------------- Begleiter

enum Begleiter { schnuffi, baeri, robi }

const _dog = [
  '................',
  '....oooooooo....',
  '..ooffffffffoo..',
  '.oEEffffffffEEo.',
  'oEEEfkffffkfEEEo',
  'oEEEfffwwfffEEEo',
  'oEEEffwnnwffEEEo',
  '.oEEfwwwwwwfEEo.',
  '..oEoffttffoEo..',
  '...oorrryrrroo..',
  '..offffwwffffo..',
  '.offfwwwwwwfffo.',
  '.offfwwwwwwfffo.',
  '.offffffffffffo.',
  '.offwwoffowwffo.',
  '..oooo.oo.oooo..',
];
const _dogPal = {
  'o': out, 'f': '#d9a066', 'E': '#8a5530', 'k': out, 'w': '#fff6ea', //
  'n': out, 't': '#ff8fa8', 'r': '#e8504a', 'y': '#ffd25e',
};

const _teddy = [
  '................',
  '..ooo......ooo..',
  '.obbbo....obbbo.',
  '.obtbooooooBtbo.',
  '..obbbbbbbbbbo..',
  '..obbebbbbebbo..',
  '..obbbttttbbbo..',
  '..obbttnnttbbo..',
  '..oBbbttttbbBo..',
  '...oBBBBBBBBo...',
  '..obbbbbbbbbbo..',
  '.obbbbttttbbbbo.',
  '.obbbbttttbbbbo.',
  '..oBbbbbbbbbBo..',
  '..obbo....obbo..',
  '..oooo....oooo..',
];
const _teddyPal = {
  'o': out, 'b': '#c8864e', 'B': '#9a5f30', 't': '#f2c99a', 'e': out, //
  'n': out,
};

const _robot = [
  '.......oo.......',
  '......oyyo......',
  '.......oo.......',
  '....oooooooo....',
  '...oggggggggo...',
  '..oggddddddggo..',
  '..ogdbddddbdgo..',
  '..ogdddmmdddgo..',
  '..oggddddddggo..',
  '...oggggggggo...',
  '..oooGGGGGGooo..',
  '.ogoGGrGGyGGogo.',
  '.ogoGGGGGGGGogo.',
  '..ooGGGGGGGGoo..',
  '...oGGooooGGo...',
  '...oooo..oooo...',
];
const _robotPal = {
  'o': out, 'g': '#cfe3ef', 'G': '#9fc0d6', 'd': '#24384a', //
  'b': '#7ff0ff', 'm': '#7ff0ff', 'r': '#e8504a', 'y': '#ffd25e',
};

PixelSprite buddySprite(Begleiter b) => switch (b) {
  Begleiter.schnuffi => dogSprite,
  Begleiter.baeri => teddySprite,
  Begleiter.robi => robotSprite,
};

final dogSprite = PixelSprite(_dog, _dogPal);
final teddySprite = PixelSprite(_teddy, _teddyPal);
final robotSprite = PixelSprite(_robot, _robotPal);

// ------------------------------------------------------- Level-Objekte

const _crystal = [
  '.......oo.......',
  '......owco......',
  '.....owccCo.....',
  '.....owcCCo.....',
  '....owccCCdo....',
  '....owcCCCdo....',
  '....occCCddo....',
  '.....ocCCdo.....',
  '.....ocCddo.....',
  '......oCdo......',
  '.......oo.......',
  '.....oyyyyo.....',
  '....oyyyyyYo....',
  '...oyyyyyyYYo...',
  '...oYYYYYYYYo...',
  '....oooooooo....',
];
final crystalOpen = PixelSprite(_crystal, {
  'o': out, 'w': '#ffffff', 'c': '#c8f6ff', 'C': '#5fd0e8', //
  'd': '#2f8fb0', 'y': '#ffd25e', 'Y': '#d99a2b',
});
final crystalDone = PixelSprite(_crystal, {
  'o': out, 'w': '#ffffff', 'c': '#dcffd4', 'C': '#7fe08a', //
  'd': '#3c9f5a', 'y': '#ffd25e', 'Y': '#d99a2b',
});
final crystalGrey = PixelSprite(_crystal, {
  'o': ink, 'w': '#d8cfc4', 'c': '#bdb3a7', 'C': '#8f857a', //
  'd': '#6b6259', 'y': '#8f857a', 'Y': '#6b6259',
});

const _door = [
  '....oooooooo....',
  '...oaaaaaaaao...',
  '..oaAAAAAAAAqo..',
  '..oaAnnnnnnAqo..',
  '.oaAAnyynnnAAqo.',
  '.oaAAnynnnnAAqo.',
  '.oaAAnyynnnAAqo.',
  '.oaAAAnnnnAAAqo.',
  '.oaAqAAAAAAqAqo.',
  '.oaAqAAAAAAqAqo.',
  '.oaAqAAAAyYqAqo.',
  '.oaAqAAAAAAqAqo.',
  '.oaAqAAAAAAqAqo.',
  '.oaAAAAAAAAAAqo.',
  '.oqqqqqqqqqqqqo.',
  'oooooooooooooooo',
];
const _doorPal = {
  'o': out, 'a': '#dc9a5e', 'A': '#b06c3a', 'q': '#7e4a26', //
  'n': '#2a3550', 'y': '#ffe07a', 'Y': '#d9a93a',
};
final doorClosed = PixelSprite(_door, _doorPal);

/// Offene Tür: Fenster und Türblatt leuchten.
final doorOpen = PixelSprite(_door, {
  ..._doorPal,
  'n': '#fff6c2',
  'A': '#ffd25e',
  'q': '#d99a2b',
});
final lockSprite = PixelSprite(
  ['.oooo.', '.o..o.', 'oooooo', 'oyyyyo', 'oyooyo', 'oyyyyo', 'oooooo'],
  {'o': out, 'y': '#ffd25e'},
);

final sheepSprite = PixelSprite(
  [
    '....ooooo.......',
    '...owwwwwoooo...',
    '..owwwwwwwwwwo..',
    '.owwwwwwwwwoffo.',
    '.owwwwwwwwwfffo.',
    '.oWwwwwwwwwfFfo.',
    '.oWWwwwwwwWoffo.',
    '..oWWWWWWWWoo...',
    '...ofo..ofo.....',
    '...oo....oo.....',
  ],
  {'o': out, 'w': '#ffffff', 'W': '#d9dfe8', 'f': '#4a3b36', 'F': '#8a7670'},
);

final mushSprite = PixelSprite(
  [
    '.....oooooo.....',
    '...oopppwppoo...',
    '..opwpppppppPo..',
    '.opppppwwpppPPo.',
    '.oppwpppppppPPo.',
    '.oPPPPPPPPPPPPo.',
    '..oooossssoooo..',
    '......osSo......',
    '......osSo......',
    '.....ossSSo.....',
    '.....oooooo.....',
  ],
  {
    'o': out, 'p': '#ff8fa8', 'P': '#d9607e', 'w': '#fff6f0', //
    's': '#fff0d6', 'S': '#e3c9a0',
  },
);

final ballSprite = PixelSprite(
  [
    '..oooooo..',
    '.orrrrrro.',
    'orwwrrrrro',
    'orwrrrrrro',
    'orrrrrrrro',
    'oyyyyyyyyo',
    'orrrrrrrRo',
    'orrrrrrRRo',
    '.oRRRRRRo.',
    '..oooooo..',
  ],
  {'o': out, 'r': '#ef6a5f', 'R': '#c24a42', 'w': '#ffffff', 'y': '#ffd25e'},
);

final starSprite = PixelSprite(
  ['...o...', '..oyo..', 'oooyooo', 'oyyyyyo', '.oyyyo.', 'oyyoyyo', 'oo...oo'],
  {'o': '#b8772a', 'y': '#ffe07a'},
);

final hourglassSprite = PixelSprite(
  [
    'ooooooo',
    '.oyyyo.',
    '.oyyyo.',
    '..oyo..',
    '...o...',
    '..owo..',
    '.owywo.',
    '.oyyyo.',
    'ooooooo',
  ],
  {'o': ink, 'y': '#ffd25e', 'w': '#fff3d6'},
);

const moonRows = [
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
];

final cloudSprite = PixelSprite(
  [
    '...oooo...',
    '..owwwwo..',
    '.oowwwwwo.',
    'owwwwwwwwo',
    'owwwwwwwwo',
    'oWwwwwwwWo',
    '.oWWWWWWo.',
    '..oooooo..',
  ],
  {'o': '#4d5a78', 'w': '#eef3fc', 'W': '#bfcbe3'},
);

// ------------------------------------------- Traumbewohner: Wolkenwiese

final snailSprite = PixelSprite(
  [
    '.........o..o',
    '.........k..k',
    '...ooooo..oo.',
    '..oppppPo.oso',
    '.oppoooppooso',
    '.opopPpopsso.',
    '.oppooopPsso.',
    'ossssssssssso',
    '.ooooooooooo.',
  ],
  {'o': out, 'k': out, 'p': '#c79bf2', 'P': '#9a6fd0', 's': '#ffe6b0'},
);

final hedgehogSprite = PixelSprite(
  [
    '....o.o.o.o...',
    '...obobobobo..',
    '..obbbbbbbbbo.',
    '.obbBbbBbbBbbo',
    'obbbbbbbbbbsso',
    'obBbbBbbbbsssn',
    'obbbbbbbbssqso',
    '.ooossoooosso.',
    '....oo....oo..',
  ],
  {
    'o': out, 'b': '#8a6a4a', 'B': '#6a4e34', 's': '#f2d2a8', //
    'n': out, 'q': out,
  },
);

final bunnySprite = PixelSprite(
  [
    '.oo...oo.',
    '.owo.owo.',
    '.opo.opo.',
    '.owo.owo.',
    'ooowwwooo',
    'owwwwwwwo',
    'owkwwwkwo',
    'opwwnwwpo',
    '.owwwwwo.',
    '..ooooo..',
  ],
  {'o': out, 'w': '#fdf8ef', 'p': '#ffb3c6', 'k': out, 'n': '#ff8fa8'},
);

const _owl = [
  'o........o',
  'oo.oooo.oo',
  'obobbbbobo',
  'obbbbbbbbo',
  'owwobbowwo',
  'owkwbbwkwo',
  'owwobyowwo',
  'obbbbybbbo',
  'obttttttbo',
  'obtvtvttbo',
  '.obttttbo.',
  '..oyooyo..',
];
const _owlPal = {
  'o': out, 'b': '#8a6fb0', 't': '#e9d8f5', 'v': '#c7b2e0', //
  'w': '#fdf8ef', 'k': out, 'y': '#ffd25e',
};
final owlSprite = PixelSprite(_owl, _owlPal);
final owlBlinkSprite = PixelSprite(_owl, {..._owlPal, 'w': '#8a6fb0'});

const _butterflyPal = {'o': out, 'p': '#ffb3c6', 'P': '#ff6f9a'};
final butterflyOpen = PixelSprite([
  'pp.o.pp',
  'pPpopPp',
  '.ppopp.',
  'pPpopPp',
  'pp...pp',
], _butterflyPal);
final butterflyClosed = PixelSprite([
  '..pop..',
  '..pop..',
  '...o...',
  '..pop..',
  '..p.p..',
], _butterflyPal);

final birdSprite = PixelSprite(
  ['..ooo..', '.obbbo.', 'obkbbyy', 'obbbbo.', '.otto..', '..o.o..'],
  {'o': out, 'b': '#6aa6f0', 'k': out, 'y': '#ffd25e', 't': '#fdf8ef'},
);

// ------------------------------------------ Traumbewohner: Spielzimmer

const _mousePal = {
  'o': out, 'g': '#b8c0cc', 'G': '#8f98a8', 'n': '#ff8fa8', //
  'k': out, 'y': '#ffd25e',
};
final mouseA = PixelSprite([
  '....oo......',
  '...oggoooo..',
  '..ogggggggo.',
  '.okgggggggo.',
  'ongggggGGgoy',
  '.ooooooooo.y',
  '..o..o.....',
], _mousePal);
final mouseB = PixelSprite([
  '....oo......',
  '...oggoooo..',
  '..ogggggggo.',
  '.okgggggggo.',
  'ongggggGGgoy',
  '.ooooooooo.y',
  '...o..o....',
], _mousePal);

final duckSprite = PixelSprite(
  [
    '...ooo....',
    '..oyyyo...',
    '..oykyyoo.',
    '..oyyyoaao',
    '.ooyyyyoo.',
    'oyyyyyyyyo',
    'oyYyyyyyyo',
    '.oYYYYYYo.',
    '..oooooo..',
  ],
  {'o': out, 'y': '#ffe07a', 'Y': '#e0b23a', 'k': out, 'a': '#ff9a5c'},
);

const _topPal = {'o': out, 'r': '#e8504a', 'y': '#ffd25e', 'b': '#6aa6f0'};
final topA = PixelSprite([
  '....o....',
  '....o....',
  '..ooooo..',
  '.orryrro.',
  'oryrbyrro',
  '.orryrro.',
  '..ooooo..',
  '...ooo...',
  '....o....',
], _topPal);
final topB = PixelSprite([
  '....o....',
  '....o....',
  '..ooooo..',
  '.oyyryyo.',
  'oyrybryyo',
  '.oyyryyo.',
  '..ooooo..',
  '...ooo...',
  '....o....',
], _topPal);

const _starBuddyPal = {
  'o': '#b8772a', 'y': '#ffe07a', 'k': out, 'p': '#ff8fa8', //
};
final starBuddyA = PixelSprite([
  '....o....',
  '...oyo...',
  'ooooyoooo',
  'oyykyykyo',
  '.oyyyyyo.',
  '..oypyo..',
  '.oyyoyyo.',
  'oyo...oyo',
  'oo.....oo',
], _starBuddyPal);
final starBuddyB = PixelSprite([
  '....o....',
  'o..oyo..o',
  'oyooyoooy',
  '.oykyykyo',
  '.oyyyyyo.',
  '..oypyo..',
  '.oyyoyyo.',
  'oyo...oyo',
  'oo.....oo',
], _starBuddyPal);

final planeSprite = PixelSprite(
  [
    'oo........',
    'owoo......',
    '.owwoooo..',
    '.owwwwwwoo',
    '.oWWWoooo.',
    'oWoo......',
    'oo........',
  ],
  {'o': '#4d5a78', 'w': '#fdf8ef', 'W': '#bfcbe3'},
);

final trainSprite = PixelSprite(
  [
    '..ooo.........',
    '..oso..ooooo..',
    '.ooooooorrrro.',
    '.orrrrrorwwro.',
    '.orrrrrorwwro.',
    '.orrrrrorrrro.',
    'oyyyyyyyyyyyyo',
    'oooooooooooooo',
    '.obbo.obbo.obo',
    '..oo...oo...o.',
  ],
  {
    'o': out,
    's': '#fdf8ef',
    'r': '#e8504a',
    'w': '#fff6c2',
    'y': '#ffd25e',
    'b': '#4a7cc9',
  },
);

final wagonSprite = PixelSprite(
  [
    '..........',
    '..........',
    '.oooooooo.',
    '.obbbbbbo.',
    '.obsbbsbo.',
    '.obbbbbbo.',
    'oyyyyyyyyo',
    'oooooooooo',
    '.obbo.obbo',
    '..oo...oo.',
  ],
  {'o': out, 'b': '#6aa6f0', 's': '#fff6c2', 'y': '#ffd25e'},
);
