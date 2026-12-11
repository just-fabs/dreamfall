// Sprites für Welt 3 (Unterwasser-Traum) und Welt 4 (Süßigkeitenwald),
// Farben aus UX-Spec (Vault: 2_PROJEKTE/Coding-Projekte/Dreamfall/Dreamfall – UX-Spec.md) 5.1/5.2. Jedes Zeichen ist ein Pixel, '.' ist leer.
// Dekoration ist nie höher als die 16-px-Kachel und trägt nie die Wandfarbe.

import 'dart:math';

import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';

// ============================================================ Unterwasser

// ---- Deko

const _muschel = [
  '...oooooo...',
  '..osrsrsro..',
  '.osrsrsrsro.',
  'osrsrsrsrsro',
  'oooooooooooo',
  'ossspppsssso',
  'osssPPPsssso',
  '.osssssssso.',
  '..oossssoo..',
  '....oooo....',
];
final muschelSprite = PixelSprite(_muschel, {
  'o': '#a8664e', 's': '#fbd8c4', 'r': '#e8a98f', //
  'p': '#ffffff', 'P': '#e6f2f2',
});

final seesternSprite = PixelSprite(
  [
    '.....oo.....',
    '....oyyo....',
    '.ooooyyoooo.',
    'oyyyyyyyyyyo',
    '.oyyyyyyYyo.',
    '..oyykkyyo..',
    '..oyyyyYyo..',
    '.oyyyooyyyo.',
    '.oyyo..oyyo.',
    '.ooo....ooo.',
  ],
  {'o': '#9a6a1a', 'y': '#f2c14e', 'Y': '#d39b2a', 'k': '#6b4510'},
);

const _seegrasPal = {
  'g': '#2e8b57', 'G': '#5fb878', 'd': '#1f5f40', //
};
final seegrasA = PixelSprite([
  '...G......',
  '...g...G..',
  '..gg...g..',
  '..g...gg..',
  '..g..Gg...',
  '..gg.g..G.',
  '...g.g..g.',
  '...gdg.gg.',
  '..dgdgdg..',
  '..dgdgdgd.',
  '.dddddddd.',
], _seegrasPal);
final seegrasB = PixelSprite([
  '..G.......',
  '..g....G..',
  '..g....g..',
  '..gg...gg.',
  '...g..Gg..',
  '..gg..g.G.',
  '..g...g.g.',
  '..g.dg.gg.',
  '..dgdgdg..',
  '..dgdgdgd.',
  '.dddddddd.',
], _seegrasPal);

final sandhaufenSprite = PixelSprite(
  ['...oooo...', '..osSSso..', '.osssssso.', 'oossssssoo'],
  {'o': '#a58b52', 's': '#d9c28a', 'S': '#cdb47a'},
);

const _amphore = [
  '...g.G....',
  '..gGgg.G..',
  '...ggG.g..',
  '...oooo...',
  '..otttTo..',
  '..otttTo..',
  '.ottttttTo',
  'ottttttttT',
  'oTTTTTTTTo',
  'ottttttttT',
  'ottttttttT',
  'oTTTTTTTTo',
  '.otttttTo.',
  '..oooooo..',
];
final amphoreSprite = PixelSprite(_amphore, {
  'o': '#5b3b20', 't': '#b07a48', 'T': '#8a5a32', //
  'g': '#2e8b57', 'G': '#5fb878',
});

final faecherSprite = PixelSprite(
  [
    '.o.o..o.o.',
    '.oco..oco.',
    '.occoocco.',
    'ocCccccCco',
    'occCccCcco',
    '.occCCcco.',
    '..occcco..',
    '...oCCo...',
    '...oCCo...',
    '..oooooo..',
  ],
  {'o': '#4f7a24', 'c': '#b5d86a', 'C': '#7fae3a'},
);

// ---- Traumbewohner

const _turtlePal = {
  'o': out, 's': '#5fa872', 'S': '#3c7f55', 'k': '#a8c77a', 'e': out,
};
final turtleA = PixelSprite([
  '...oooooo.....',
  '..osSsSsSo.oo.',
  '.osSsSsSsSookko',
  'osSsSsSsSsSokeo',
  'oSsSsSsSsSSooo.',
  '.oooooooooo....',
  '..okko..okko...',
  '..ooo....ooo...',
], _turtlePal);
final turtleB = PixelSprite([
  '...oooooo.....',
  '..osSsSsSo.oo.',
  '.osSsSsSsSookko',
  'osSsSsSsSsSokeo',
  'oSsSsSsSsSSooo.',
  '.oooooooooo....',
  '.okko....okko..',
  '.ooo......ooo..',
], _turtlePal);

const _seahorsePal = {'o': '#9a6a1a', 'y': '#f2c14e', 'b': '#fff3a0', 'k': out};
final seahorseSprite = PixelSprite([
  '...oo.....',
  '..oyyo....',
  '..oykyoo..',
  '..oyyyyyo.',
  '..oyyyooo.',
  '...oyyo...',
  '..obbyo...',
  '..obbyo...',
  '...obbo...',
  '...oybo...',
  '...oyyo...',
  '..oyyo....',
  '.oyyo.oo..',
  '.oyo.oyyo.',
  '.ooo..ooo.',
], _seahorsePal);

const _jellyPal = {'o': '#b8707f', 's': '#f7a6b0', 'w': '#fff0f3', 'k': out};
final jellyA = PixelSprite([
  '...oooooo...',
  '..osswwsso..',
  '.osswwsssso.',
  'osssssssssso',
  'oskssssskso.',
  '.oooooooooo.',
  '..s.s..s.s..',
  '..s..s.s....',
  '...s.s..s...',
  '....s.......',
], _jellyPal);
final jellyB = PixelSprite([
  '............',
  '..oooooooo..',
  '.osswwsssso.',
  'osssssssssso',
  'oskssssskso.',
  '.oooooooooo.',
  '...s..s.s...',
  '..s.s..s.s..',
  '...s..s.....',
  '..s....s....',
], _jellyPal);

const _crabPal = {
  'o': out, 'r': '#e8504a', 'R': '#b83a35', 'h': '#fbd8c4', //
  'H': '#e8a98f', 'w': '#ffffff', 'k': out,
};
const _crabBody = [
  '...oooooo...',
  '..ohHhHhHo..',
  '.oHhhhhhhHo.',
  'orrrwkrwkrro',
  'orrrrrrrrrro',
  '.oRrrrrrrRo.',
];
final crabA = PixelSprite([
  ..._crabBody,
  '.o.o.oo.o.o.',
  'o.o......o.o',
], _crabPal);
final crabB = PixelSprite([
  ..._crabBody,
  '..o.o..o.o..',
  '.o.o....o.o.',
], _crabPal);
final crabBlink = PixelSprite([
  '...oooooo...',
  '..ohHhHhHo..',
  '.oHhhhhhhHo.',
  'orrrkkrkkrro',
  'orrrrrrrrrro',
  '.oRrrrrrrRo.',
  '.o.o.oo.o.o.',
  'o.o......o.o',
], _crabPal);

final fischSprite = PixelSprite(
  ['..oo....', '.oyyo.oo', 'oyykyoyo', '.oyyyooo', '..ooo...'],
  {'o': '#b8772a', 'y': '#ffd25e', 'k': out},
);
final fisch2Sprite = fischSprite.recolor({'y': '#ff9a5c', 'o': '#a8501f'});

const _octoPal = {
  'o': '#a8504a', 'p': '#f08a82', 'P': '#c9605a', 'w': '#fff0f3', 'k': out,
};
const _octoHead = [
  '...oooooo...',
  '..oppppppo..',
  '.opppppppPo.',
  '.opwkppwkpo.',
  '.opppppppPo.',
  '..oppppppo..',
];
final octopusA = PixelSprite([
  ..._octoHead,
  '.opPoppoPpo.',
  '.opo.oo.opo.',
  '.ow......wo.',
  '..o......o..',
], _octoPal);
final octopusWaveA = PixelSprite([
  '.........oo.',
  '........opwo',
  '........opo.',
  '...ooooopo..',
  '..oppppppo..',
  '.opppppppPo.',
  '.opwkppwkpo.',
  '.opppppppPo.',
  '..oppppppo..',
  '.opPoppoPpo.',
  '.opo.oo.opo.',
  '.ow......wo.',
], _octoPal);
final octopusWaveB = PixelSprite([
  '.......oo...',
  '......opwo..',
  '.......opo..',
  '...ooooopo..',
  '..oppppppo..',
  '.opppppppPo.',
  '.opwkppwkpo.',
  '.opppppppPo.',
  '..oppppppo..',
  '.opPoppoPpo.',
  '.opo.oo.opo.',
  '.ow......wo.',
], _octoPal);

// ---- Himmel/Hintergrund: schlafender Wal

final walSprite = PixelSprite(
  [
    '..................oooooooooo.....................',
    '...............ooowwwwwwwwwwwooo.................',
    '............oowwwwwwwwwwwwwwwwwwoo...............',
    '.........ooowwwwwwwwwwwwwwwwwwwwwwwoo............',
    '.......oowwwwwwwwwwwwwwwwwwwwwwwwwwwwwoo.........',
    '.....oowwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwo.......',
    '....owwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwkkwwo.....',
    '..ooowwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwo....',
    '.owwoowwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwo...',
    'owwwwoowwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwo...',
    'oowwwwwooooooooooooooooooooooooooooooooooooooo...',
    '.oowwwwwbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbo...',
    '..owwwwoobbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbo....',
    '...ooooo..ooobbbbbbbbbbbbbbbbbbbbbbbbbbbooo......',
    '..........oowwwwoooooooooooooooooooooooo.........',
  ],
  {'o': '#2c5a60', 'w': '#3f7f86', 'b': '#6fa9a8', 'k': '#1b3a3f'},
);

// ============================================================ Süßigkeitenwald

// ---- Deko

/// Liegende Zuckerstange mit Haken (rot-weiß gestreift, 1-px-Umriss).
List<String> _zuckerstangeRows() {
  const w = 16, h = 8;
  final f = List.generate(h, (_) => List.filled(w, false));
  for (var y = 3; y <= 6; y++) {
    for (var x = 0; x <= 11; x++) {
      f[y][x] = true;
    }
  }
  // Haken: Halbring um (11.5, 3.5), rechts oben
  for (var y = 0; y < h; y++) {
    for (var x = 8; x < w; x++) {
      final d = sqrt(pow(x + 0.5 - 11.5, 2) + pow(y + 0.5 - 3.5, 2));
      if (d >= 1.6 && d <= 3.6 && (y <= 3 || x >= 12)) f[y][x] = true;
    }
  }
  bool at(int x, int y) => x >= 0 && y >= 0 && x < w && y < h && f[y][x];
  return [
    for (var y = 0; y < h; y++)
      [
        for (var x = 0; x < w; x++)
          if (f[y][x])
            ((x + y) ~/ 2).isEven ? 'w' : 'r'
          else if (at(x - 1, y) || at(x + 1, y) || at(x, y - 1) || at(x, y + 1))
            'o'
          else
            '.',
      ].join(),
  ];
}

final zuckerstangeSprite = PixelSprite(_zuckerstangeRows(), {
  'w': '#ffffff', 'r': '#e0605a', 'o': '#8f2f2b',
});

final gummibaerGruppeSprite = PixelSprite(
  [
    'o...oo...oo...o',
    'oaaaoobbbooccco',
    'okakookbkookcko',
    'oaaaoobbbooccco',
    'oaaaoobbbooccco',
    '.ooo..ooo..ooo.',
  ],
  {'o': '#2b2420', 'a': '#5fb878', 'b': '#ff9a5c', 'c': '#e0605a', 'k': '#2b2420'},
);

/// Lollipop-Spirale (12 × 12) auf Stiel; [shift] dreht die Spirale.
List<String> _lollipopRows(int shift) {
  const n = 12;
  final rows = <String>[];
  for (var y = 0; y < n; y++) {
    final b = StringBuffer();
    for (var x = 0; x < n; x++) {
      final dx = x + 0.5 - n / 2, dy = y + 0.5 - n / 2;
      final d = sqrt(dx * dx + dy * dy);
      if (d > 6) {
        b.write('.');
      } else if (d > 5) {
        b.write('o');
      } else {
        final a = atan2(dy, dx) / (2 * pi) * 4 + d / 1.4 + shift * 0.5;
        b.write(a - a.floorToDouble() < 0.5 ? 'p' : 'w');
      }
    }
    rows.add(b.toString());
  }
  rows.addAll(['.....ss.....', '.....ss.....', '.....ss.....']);
  return rows;
}

const _lolliPal = {'o': '#b8707f', 'p': '#f08a82', 'w': '#fff0f3', 's': '#fff7ec'};
final lollipopA = PixelSprite(_lollipopRows(0), {..._lolliPal, 's': '#e8d6b8'});
final lollipopB = PixelSprite(_lollipopRows(1), {..._lolliPal, 's': '#e8d6b8'});

const _bonbonRows = [
  '.w.ooo.w.',
  'wwoCccoww',
  'wWoccCoWw',
  '.w.ooo.w.',
];
PixelSprite _bonbon(String body, String light, String ol) => PixelSprite(
  _bonbonRows,
  {'o': ol, 'c': body, 'C': light, 'w': '#ffffff', 'W': '#d9cdb5'},
);
final bonbonRosa = _bonbon('#f08a82', '#ffb3ac', '#b8443f');
final bonbonGelb = _bonbon('#fff3a0', '#fffbd0', '#b8963a');
final bonbonGruen = _bonbon('#8fd3a8', '#c4ecd2', '#3f8f66');

final marshmallowSprite = PixelSprite(
  [
    '..oooooo..',
    '.ohhphhho.',
    'ohphhhhpho',
    'ohhhhphhho',
    'oooooooooo',
    '..osssso..',
    '..osSsso..',
    '..osssso..',
    '..oooooo..',
  ],
  {
    'o': '#b8707f', 'h': '#fff0f3', 'p': '#f6a7b8', 's': '#fff7ec', //
    'S': '#e8d6b8',
  },
);

// ---- Traumbewohner

const _gummiPal = {
  'o': '#a8501f', 'a': '#ff9a5c', 'b': '#ffb27a', 'k': out,
};
const _gummiCore = [
  '.oo....oo.',
  'oaaooooaao',
  'oaaaaaaaao',
  '.oakaakao.',
  '.oaabbaao.',
  '..oaaaao..',
  '.oaaaaaao.',
  'oaaaaaaaao',
  'oaaaaaaaao',
  'ooaaaaaaoo',
  '.oaaooaao.',
  '.oooooooo.',
];
final gummiA = PixelSprite(_gummiCore, _gummiPal);
final gummiWink = PixelSprite([
  '.oo....oo.oo',
  'oaaooooaaoao',
  'oaaaaaaaaoao',
  '.oakaakaoao.',
  '.oaabbaaooo.',
  '..oaaaao....',
  '.oaaaaaao...',
  'oaaaaaaaao..',
  'oaaaaaaaao..',
  'ooaaaaaaoo..',
  '.oaaooaao...',
  '.oooooooo...',
], _gummiPal);

const _lebkuchenPal = {
  'o': '#6e3c22', 'g': '#a8643a', 'G': '#8e5030', 'z': '#fff7ec', //
  'k': '#2b1c12', 'r': '#e0605a',
};
final lebkuchenA = PixelSprite([
  '...ooooo...',
  '..ogggggo..',
  '..ogkgkgo..',
  '..ogzzzgo..',
  '...ogggo...',
  'oooogggoooo',
  'ozgggrgggzo',
  'ooogggggooo',
  '..oggoggo..',
  '..ozo.ozo..',
  '..ooo.ooo..',
], _lebkuchenPal);
final lebkuchenBlink = PixelSprite([
  '...ooooo...',
  '..ogggggo..',
  '..ogggggo..',
  '..ogzzzgo..',
  '...ogggo...',
  'oooogggoooo',
  'ozgggrgggzo',
  'ooogggggooo',
  '..oggoggo..',
  '..ozo.ozo..',
  '..ooo.ooo..',
], _lebkuchenPal);

/// Bonbon-Schnecke: gleiches Raster wie die Schnecke der Wiese, rosa Haus.
final bonbonSchnecke = snailSprite.recolor({
  'p': '#f08a82', 'P': '#c9605a', 's': '#fbd6dc',
});
final zuckerwatteSchaf = sheepSprite.recolor({'w': '#fff0f3', 'W': '#fbd6dc'});

final eulePralin = owlSprite.recolor({
  'b': '#c99a6a', 't': '#f3dfc2', 'v': '#d8b890',
});
final eulePralinBlink = owlSprite.recolor({
  'b': '#c99a6a', 't': '#f3dfc2', 'v': '#d8b890', 'w': '#c99a6a',
});

const _kaeferPal = {'o': out, 'r': '#e0605a', 'k': '#2b1c12'};
final kaeferA = PixelSprite([
  '...o.o...',
  '..ookoo..',
  '.orrkrro.',
  'orkrkrkro',
  'orrrkrrro',
  'orkrkrkro',
  '.orrkrro.',
  '..ooooo..',
  '.o..o..o.',
], _kaeferPal);
final kaeferB = PixelSprite([
  '...o.o...',
  '..ookoo..',
  '.orrkrro.',
  'orkrkrkro',
  'orrrkrrro',
  'orkrkrkro',
  '.orrkrro.',
  '..ooooo..',
  '..o..o..o',
], _kaeferPal);
