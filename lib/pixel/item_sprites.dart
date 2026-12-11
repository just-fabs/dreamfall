// Pixel-Sprites der 28 Items und des Nachtlichts (ux-spec 8.5.1/8.5.2).
//
// Jedes Item wird als kleines Zeichen-Raster („Innenzeichnung“) von Hand
// gemalt; der dunkle Umriss kommt automatisch dazu, damit alle Items gleich
// lesbar vor Grummels Blaugrau stehen. Daraus entstehen die Sprite-Sätze:
//
// - [ItemSprites.gross]: Master (höchstens 16 × 16 px) für die Auswahl-Kachel
//   und für Grummel ab Radius 20 (alle 7 Slots),
// - [ItemSprites.mittel]: etwa halbe Größe (höchstens 9 × 9 px) für Radius
//   10–19 (nur Kopf, Gesicht, Hand, Daneben); aus dem Master herunter-
//   gerechnet (2 × 2 → 1) und neu umrandet, nie weichgezeichnet,
// - [ItemSprites.klein]: 3 × 3-px-Farbsymbol für Radius < 10 (nur Kopf).
//
// Paar-Items (Füße, Flügel) haben zusätzlich eine linke und rechte Hälfte,
// die Grummel einzeln an die Slot-Positionen setzt.

import 'dart:math';

import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/pixel/px.dart';

/// Farben der Item-Zeichnungen (Spielgrafik, bevorzugt warm; kein Lila).
const _farben = <String, String>{
  'y': '#ffd25e', // Gold
  'Y': '#d99a2b', // Gold dunkel
  'r': '#e0605a', // Rot
  'R': '#b8443f', // Rot dunkel
  'o': '#ff9a5c', // Orange
  'O': '#c9692e', // Orange dunkel
  'c': '#fdf8ef', // Creme
  'C': '#e0d3b8', // Creme Schatten
  'w': '#ffffff', // Glanz
  'k': '#2b1c12', // Tinte (Umriss, Gläser)
  'g': '#8f857a', // Blech/Grau
  'G': '#c4bdb3', // Grau hell
  'd': '#5c544c', // Grau dunkel
  'b': '#c99257', // Holz/Fell
  'B': '#8a5a32', // Braun dunkel
  'p': '#f4a6c0', // Rosa
  'P': '#d97ea0', // Rosa dunkel
  't': '#cfeeee', // Glas
  'T': '#8fd3d8', // Glas dunkel
  'l': '#fff6c2', // helles Gelb
};

/// Größte Kantenlänge des Masters (Innenzeichnung höchstens 14 + Umriss).
const itemGrossMax = 16;

/// Größte Kantenlänge der mittleren Variante.
const itemMittelMax = 9;

/// Kantenlänge des Farbsymbols (Radius < 10).
const itemKleinMass = 3;

/// Der Sprite-Satz eines Items.
class ItemSprites {
  ItemSprites._(
    this.id,
    List<String> innen, {
    this.paar = false,
    this.schwebt = false,
    this.kleinRows,
    this.mitMittel = true,
    this.griff,
  }) : _innen = innen;

  /// Item-ID (`krone` … `nachtlicht`).
  final String id;

  /// Paar-Item (Füße, Flügel): Master ist ein Paar, [links]/[rechts] die
  /// beiden Hälften.
  final bool paar;

  /// Schwebt neben Grummel statt zu stehen (Seifenblasen, Drachen).
  final bool schwebt;

  final List<String> _innen;

  /// Zeichen-Raster des 3 × 3-Symbols (nur Kopf-Items).
  final List<String>? kleinRows;

  /// Spalte des Masters, an der die Hand das Item hält (Standard: Mitte).
  final int? griff;

  /// Griff-Spalte für [bild] ([gross] oder [mittel]).
  int griffFuer(PixelSprite bild) {
    final g = griff;
    if (g == null) return bild.width ~/ 2;
    return identical(bild, gross) ? g : (g + 1) ~/ 2;
  }

  /// Gibt es eine mittlere Variante (Kopf, Gesicht, Hand, Daneben)?
  final bool mitMittel;

  late final List<String> _grossRows = _umranden(_innen);

  /// Master für Auswahl-Kachel und große Grummel.
  late final PixelSprite gross = PixelSprite(_grossRows, _farben);

  /// Halbe Größe für mittlere Grummel (Radius 10–19).
  late final PixelSprite? mittel = mitMittel
      ? PixelSprite(_umranden(_halbieren(_innen)), _farben)
      : null;

  /// Mini-Symbol (höchstens 7 × 7, ohne Umriss) für Reihen wie im Abspann
  /// (8.5.7): jedes Item halbiert, mit Platz für 1 px Abstand im 8er-Raster.
  late final PixelSprite mini = PixelSprite(_halbieren(_innen), _farben);

  /// 3 × 3-Symbol für kleine Grummel (nur Kopf-Items).
  late final PixelSprite? klein = kleinRows == null
      ? null
      : PixelSprite(kleinRows!, _farben);

  /// Linke/rechte Hälfte des Masters (nur Paar-Items), je halb so breit.
  late final PixelSprite links = PixelSprite([
    for (final r in _grossRows) r.substring(0, r.length ~/ 2),
  ], _farben);

  late final PixelSprite rechts = PixelSprite([
    for (final r in _grossRows) r.substring(r.length ~/ 2),
  ], _farben);

  /// Zeichen-Raster des Masters (für Tests).
  List<String> get grossRows => _grossRows;

  /// Zeichen-Raster der mittleren Variante (für Tests).
  List<String>? get mittelRows =>
      mitMittel ? _umranden(_halbieren(_innen)) : null;
}

/// Sprite-Satz zu einer Item-ID (Pool und Nachtlicht); `null` bei
/// unbekannter ID.
ItemSprites? itemSprites(String? id) => id == null ? null : _alle[id];

/// Sprite-Satz eines Items.
ItemSprites spritesVon(Item item) => _alle[item.id]!;

/// Alle IDs mit Sprites (Pool + Nachtlicht).
Iterable<String> get itemSpriteIds => _alle.keys;

// ------------------------------------------------------------- Werkzeuge

/// Raster vereinheitlichen: alle Zeilen gleich breit, `.` = leer.
List<String> _glatt(List<String> rows) {
  var w = 0;
  for (final r in rows) {
    if (r.length > w) w = r.length;
  }
  return [for (final r in rows) r.padRight(w, '.')];
}

/// Dunkler Umriss rundum (8er-Nachbarschaft); das Raster wächst um 1 px je
/// Seite.
List<String> _umranden(List<String> innen) {
  final rows = _glatt(innen);
  final h = rows.length, w = rows.isEmpty ? 0 : rows.first.length;
  bool voll(int x, int y) =>
      x >= 0 && y >= 0 && x < w && y < h && rows[y][x] != '.';
  return [
    for (var y = -1; y <= h; y++)
      [
        for (var x = -1; x <= w; x++)
          if (voll(x, y))
            rows[y][x]
          else if ([
            for (var dy = -1; dy <= 1; dy++)
              for (var dx = -1; dx <= 1; dx++)
                if (dx != 0 || dy != 0) voll(x + dx, y + dy),
          ].contains(true))
            'k'
          else
            '.',
      ].join(),
  ];
}

/// 2 × 2 → 1: ein Block ist gefüllt, wenn mindestens 2 Pixel gefüllt sind;
/// die häufigste Farbe gewinnt (bei Gleichstand die zuerst genannte).
List<String> _halbieren(List<String> innen) {
  final rows = _glatt(innen);
  final h = rows.length, w = rows.first.length;
  String at(int x, int y) => x < w && y < h ? rows[y][x] : '.';
  return [
    for (var y = 0; y < h; y += 2)
      [
        for (var x = 0; x < w; x += 2)
          _blockFarbe([at(x, y), at(x + 1, y), at(x, y + 1), at(x + 1, y + 1)]),
      ].join(),
  ];
}

String _blockFarbe(List<String> block) {
  final voll = [
    for (final c in block)
      if (c != '.') c,
  ];
  if (voll.length < 2) return '.';
  var best = voll.first, bestN = 0;
  for (final c in voll) {
    final n = voll.where((e) => e == c).length;
    if (n > bestN) {
      best = c;
      bestN = n;
    }
  }
  return best;
}

/// Linke Hälfte spiegeln: [mitte] = die letzte Spalte ist die Mittelspalte.
List<String> _sym(List<String> links, {bool mitte = false}) => [
  for (final r in links)
    r +
        String.fromCharCodes(
          (mitte ? r.substring(0, r.length - 1) : r).runes.toList().reversed,
        ),
];

/// Scheibe mit Rand: Füllung [f], Rand [rand], Glanzpunkt oben links.
List<List<String>> _scheibe(int w, int h, double cx, double cy, double r) {
  final g = [
    for (var y = 0; y < h; y++) [for (var x = 0; x < w; x++) '.'],
  ];
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final dx = x - cx, dy = y - cy;
      final d = dx * dx + dy * dy;
      if (d > r * r) continue;
      g[y][x] = d > (r - 1.2) * (r - 1.2)
          ? (dx + dy > 0 ? 'T' : 'w')
          : 't';
    }
  }
  return g;
}

List<String> _seifenblasen() {
  final g = _scheibe(14, 14, 4, 9, 3.8);
  void dazu(List<List<String>> blase) {
    for (var y = 0; y < 14; y++) {
      for (var x = 0; x < 14; x++) {
        if (blase[y][x] != '.') g[y][x] = blase[y][x];
      }
    }
  }

  dazu(_scheibe(14, 14, 10.3, 4, 3));
  dazu(_scheibe(14, 14, 10, 11.5, 1.9));
  // Glanzpunkte
  g[7][3] = 'w';
  g[3][9] = 'w';
  return [for (final r in g) r.join()];
}

List<String> _schwimmring() {
  const n = 14;
  const c = 6.5;
  final rows = <String>[];
  for (var y = 0; y < n; y++) {
    final sb = StringBuffer();
    for (var x = 0; x < n; x++) {
      final dx = x - c, dy = y - c;
      final d = dx * dx + dy * dy;
      if (d > 6.9 * 6.9 || d < 2.9 * 2.9) {
        sb.write('.');
        continue;
      }
      // 8 Streifen nach Winkel
      final a = atan2(dy, dx) + pi;
      sb.write((a * 8 / (2 * pi)).floor().isEven ? 'o' : 'c');
    }
    rows.add(sb.toString());
  }
  return rows;
}

// --------------------------------------------------------------- Zeichnungen

final _alle = <String, ItemSprites>{
  // ---------------------------------------------------------------- Kopf
  'krone': ItemSprites._(
    'krone',
    _sym(const [
      'y.....y',
      'yy...yy',
      'yyy.yyy',
      'yyyyyyy',
      'yyryyyr',
      'YYYYYYY',
    ], mitte: true),
    kleinRows: const ['y.y', 'yry', 'YYY'],
  ),
  'partyhut': ItemSprites._(
    'partyhut',
    const [
      '...yyy...',
      '...yyy...',
      '....o....',
      '...ooo...',
      '...owo...',
      '..ooooo..',
      '..oooow..',
      '.owooooo.',
      '.ooooowo.',
      'oooowoooo',
      'ooooooooo',
      'OOOOOOOOO',
    ],
    kleinRows: const ['.y.', '.o.', 'ooo'],
  ),
  'kochmuetze': ItemSprites._(
    'kochmuetze',
    _sym(const [
      '..cccc.',
      '.cccccc',
      'ccccccc',
      'ccCcccc',
      'ccccccc',
      '..ccccc',
      '...cccc',
      '...cccc',
      '...CCCC',
    ], mitte: true),
    kleinRows: const ['ccc', 'ccc', 'CCC'],
  ),
  'eimer': ItemSprites._(
    'eimer',
    _sym(const [
      '..dddd',
      '.d....',
      '.d....',
      'GGGGGG',
      '.Ggggg',
      '.Ggggg',
      '.ggggg',
      '.ggggg',
      '..gggg',
      '...ddd',
    ]),
    kleinRows: const ['ddd', 'ggg', '.d.'],
  ),
  // ------------------------------------------------------------- Gesicht
  'sonnenbrille': ItemSprites._('sonnenbrille', const [
    'oooooooooooooo',
    'okwkkkookwkkko',
    'okkkkkookkkkko',
    '.ooooo..ooooo.',
  ]),
  'clownsnase': ItemSprites._('clownsnase', const [
    '..rrrr..',
    '.rwrrrr.',
    'rrwrrrrr',
    'rrrrrrrr',
    'rrrrrrrR',
    'rrrrrrRR',
    '.rrRRRR.',
    '..RRRR..',
  ]),
  'taucherbrille': ItemSprites._('taucherbrille', const [
    '.oooo.' '..' '.oooo.',
    'otttto' 'oo' 'otttto',
    'otwtto' 'oo' 'otwtto',
    'otttto' '..' 'otttto',
    '.oooo.' '..' '.oooo.',
  ]),
  'schnuller': ItemSprites._('schnuller', const [
    '...yyyy...',
    '..y....y..',
    '..y....y..',
    '..y....y..',
    'pppppppppp',
    'ppwppppPpp',
    'pppppppppP',
    '.PPPPPPPP.',
    '...pppp...',
    '...pppp...',
    '....pp....',
  ]),
  // ---------------------------------------------------------------- Hals
  'schal': ItemSprites._('schal', const [
    'ooccooccooccoo',
    'ooccooccooccoo',
    'ooccooccooccoo',
    'ooccooccooccoo',
    '..........oocc',
    '..........ccoo',
    '..........oocc',
    '..........CcCc',
  ], mitMittel: false),
  'fliege': ItemSprites._(
    'fliege',
    _sym(const [
      'r.....',
      'rrr...',
      'rwrrRR',
      'rrrrRR',
      'rrr...',
      'r.....',
    ]),
    mitMittel: false,
  ),
  'medaille': ItemSprites._(
    'medaille',
    _sym(const [
      'rr...',
      '.rr..',
      '..rr.',
      '...rr',
      '..yyy',
      '.yyyy',
      'yyyyl',
      'yyyll',
      'yyyyl',
      '.yyyY',
      '..YYY',
    ]),
    mitMittel: false,
  ),
  'glocke': ItemSprites._('glocke', const [
    'oooooooooooooo',
    'OOOOOOOOOOOOOO',
    '.....yyyy.....',
    '....yyyyyy....',
    '...yyylyyyy...',
    '...yyyyyyyy...',
    '...YYYYYYYY...',
    '......kk......',
  ], mitMittel: false),
  // ------------------------------------------------------------- Körper
  'rucksack': ItemSprites._(
    'rucksack',
    _sym(const [
      '..OOOOO',
      '.oooooo',
      '.oooooo',
      '.OOOOOO',
      '.oooooy',
      '.oooooy',
      '.oooooo',
      '.oOOOOO',
      '.oooooo',
      '.oooooo',
      '.oooooo',
      '..OOOOO',
    ]),
    mitMittel: false,
  ),
  'schwimmring': ItemSprites._(
    'schwimmring',
    _schwimmring(),
    mitMittel: false,
  ),
  'feenfluegel': ItemSprites._(
    'feenfluegel',
    _sym(const [
      '..ccc..',
      '.ccccc.',
      'cwcccc.',
      'ccccccy',
      'ccccccy',
      '.cccccy',
      '..ccccy',
      '..cCcc.',
      '.ccCcc.',
      '.cccc..',
      '..cc...',
    ]),
    paar: true,
    mitMittel: false,
  ),
  'sternenpulli': ItemSprites._(
    'sternenpulli',
    _sym(const [
      '...GGoo',
      '.GGGGGG',
      'GGGGGGG',
      'GGGGGGy',
      'ooGyyyy',
      '..GGyyy',
      '..GGyGy',
      '..GGGGG',
      '..ooooo',
    ]),
    mitMittel: false,
  ),
  // ---------------------------------------------------------------- Hand
  'zauberstab': ItemSprites._('zauberstab', const [
    '..........y...',
    '.........yyy..',
    '.......yyyyyyy',
    '........yyyyy.',
    '........yy.yy.',
    '.........b....',
    '........b.....',
    '.......b......',
    '......b.......',
    '.....b........',
    '....b.........',
    '...b..........',
    '..B...........',
  ], griff: 3),
  'luftballon': ItemSprites._('luftballon', const [
    '..rrrrrr..',
    '.rrrrrrrr.',
    'rrwwrrrrrR',
    'rrwrrrrrrR',
    'rrrrrrrrrR',
    'rrrrrrrrRR',
    '.rrrrrrrR.',
    '..rrrrRR..',
    '...rrRR...',
    '....RR....',
    '.....c....',
    '....c.....',
    '.....c....',
    '....c.....',
  ]),
  'eis': ItemSprites._('eis', const [
    '...ppp...',
    '..ppppp..',
    '.pwppppp.',
    'ppwpppppP',
    'pppppppPP',
    '.PPPPPPP.',
    '.bbbbbbb.',
    '..bBbBb..',
    '...bBb...',
    '...BbB...',
    '....b....',
    '....B....',
  ]),
  'gummiente': ItemSprites._('gummiente', const [
    '...yyyyy....',
    '..yyyyyyy...',
    '..yykyyyooo.',
    '..yyyyyyoooo',
    '..yyyyyyyoo.',
    '...yyyyyy...',
    'y..yyyyyyy..',
    'yy.yyyyyyyy.',
    'yyyyyyyyyyy.',
    '.yyyyyyyyy..',
    '..YYYYYYY...',
  ]),
  // --------------------------------------------------------------- Füße
  'gummistiefel': ItemSprites._(
    'gummistiefel',
    _sym(const [
      '..yyyy.',
      '..yyyy.',
      '..ylyy.',
      '..yyyy.',
      'yyyyyy.',
      'yyyyyy.',
      'YYYYYY.',
    ]),
    paar: true,
    mitMittel: false,
  ),
  'hausschuhe': ItemSprites._(
    'hausschuhe',
    _sym(const [
      '.p..p..',
      '.p..p..',
      'GGGGGG.',
      'GkGGkG.',
      'GGpGGG.',
      'gggggg.',
    ]),
    paar: true,
    mitMittel: false,
  ),
  'flossen': ItemSprites._(
    'flossen',
    _sym(const [
      '...ooo.',
      '..oOoo.',
      '.oooOo.',
      'ooOooo.',
      'oooooo.',
      'OOOOOO.',
    ]),
    paar: true,
    mitMittel: false,
  ),
  'rollschuhe': ItemSprites._(
    'rollschuhe',
    _sym(const [
      '...rrr.',
      '...rwr.',
      '...rrr.',
      'rrrrrr.',
      'rrrrrr.',
      'RRRRRR.',
      '.cc.cc.',
      '.cc.cc.',
    ]),
    paar: true,
    mitMittel: false,
  ),
  // ------------------------------------------------------------- Daneben
  'kuscheltier': ItemSprites._(
    'kuscheltier',
    _sym(const [
      '.bb....',
      'bbbb...',
      '.bbbbbb',
      '.bbbbbb',
      '.bbkbbb',
      '.bbcccc',
      '.bbccck',
      '..bbbbb',
      '.bbbbbb',
      'bbbbbbb',
      'bbbcccc',
      'bbbcccc',
      '.bbbbbb',
      '.BBBB..',
    ]),
  ),
  'seifenblasen': ItemSprites._('seifenblasen', _seifenblasen(), schwebt: true),
  'drachen': ItemSprites._('drachen', const [
    '....B....',
    '...oBc...',
    '..ooBcc..',
    '.oooBccc.',
    'BBBBBBBBB',
    '.oooBccc.',
    '..ooBcc..',
    '...oBc...',
    '....B....',
    '....B....',
    '...rr....',
    '....yy...',
    '...rr....',
  ], schwebt: true),
  'kakaotasse': ItemSprites._('kakaotasse', const [
    '...C...C....',
    '....C...C...',
    '...C...C....',
    '.cccccccc...',
    '.BBBBBBBB...',
    '.gGggggggg..',
    '.gGgggggg.g.',
    '.gGgggggg.g.',
    '.gggggggggg.',
    '..gggggggg..',
    '...dddddd...',
  ]),
  // ---------------------------------------------------------- Nachtlicht
  nachtlichtId: ItemSprites._('nachtlicht', const [
    '...dddd...',
    '...d..d...',
    '.dddddddd.',
    '.dyyyyyyd.',
    '.dyllllyd.',
    '.dyllllyd.',
    '.dyllllyd.',
    '.dyyyyyyd.',
    '.dddddddd.',
  ]),
};
