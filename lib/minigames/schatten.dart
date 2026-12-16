import 'dart:math';
import 'dart:typed_data';

import 'package:dreamfall/minigames/puzzle.dart';

import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/sprites.dart';

/// Schattenbilder (ux-spec 10.1, Rang-Tabelle 10.5, D28 Nachtrag 4).
///
/// Nur Logik als reines Dart: Umriss-Maske, Motive, Generator, Regeln,
/// Spielzustand. Die Oberfläche kommt in der nächsten Karte.

// ===========================================================================
// 1. Umriss-Maske
// ===========================================================================

/// Umriss eines Bildes: alle gefüllten Pixel, auf die Pixel-Box
/// zugeschnitten (ux-spec 10.1 „Verglichen wird die zugeschnittene
/// Pixel-Maske“). Reines Dart, unveränderlich.
///
/// **Herkunft (Technik-Punkt 10.10):** Die Maske entsteht aus
/// `PixelSprite.rows` (`lib/pixel/px.dart:132`). Gefüllt ist jedes Zeichen
/// außer `.` – genau die Zeichen, die `Px.spr` (`px.dart:59–67`) zeichnet,
/// weil in allen 19 Bildern jedes Zeichen außer `.` in der Palette steht
/// (Test „Maske = gezeichnete Pixel“). Es wird kein Bild gerendert und
/// nichts aus `dart:ui` gelesen.
class SchattenMaske {
  /// Maske aus Zeichenreihen (`.` = leer, alles andere gefüllt). Kurze Reihen
  /// gelten rechts als leer. Wird zugeschnitten.
  factory SchattenMaske.ausReihen(List<String> reihen) {
    var breite = 0;
    for (final r in reihen) {
      breite = max(breite, r.length);
    }
    return SchattenMaske.ausPixeln(
      breite,
      reihen.length,
      (x, y) => x < reihen[y].length && reihen[y][x] != '.',
    );
  }

  /// Maske aus einer Pixel-Abfrage ([gefuellt] für x < [breite], y < [hoehe]).
  /// Wird zugeschnitten; eine leere Maske hat Breite und Höhe 0.
  factory SchattenMaske.ausPixeln(
    int breite,
    int hoehe,
    bool Function(int x, int y) gefuellt,
  ) {
    var x0 = breite, x1 = -1, y0 = hoehe, y1 = -1;
    for (var y = 0; y < hoehe; y++) {
      for (var x = 0; x < breite; x++) {
        if (!gefuellt(x, y)) continue;
        x0 = min(x0, x);
        x1 = max(x1, x);
        y0 = min(y0, y);
        y1 = max(y1, y);
      }
    }
    if (x1 < 0) return const SchattenMaske._(0, 0, []);
    final zeilen = <int>[];
    for (var y = y0; y <= y1; y++) {
      var bits = 0;
      for (var x = x0; x <= x1; x++) {
        if (gefuellt(x, y)) bits |= 1 << (x - x0);
      }
      zeilen.add(bits);
    }
    return SchattenMaske._(x1 - x0 + 1, y1 - y0 + 1, zeilen);
  }

  const SchattenMaske._(this.breite, this.hoehe, this._zeilen);

  final int breite;
  final int hoehe;

  /// Je Zeile ein Bit je Spalte (Bit 0 = linke Spalte).
  final List<int> _zeilen;

  /// Anzahl gefüllter Pixel.
  int get pixel => _zeilen.fold(0, (a, z) => a + _bits(z));

  bool gefuellt(int x, int y) =>
      x >= 0 && y >= 0 && x < breite && y < hoehe && (_zeilen[y] >> x) & 1 == 1;

  /// Waagerecht spiegeln (links ↔ rechts).
  SchattenMaske spiegeln() => SchattenMaske.ausPixeln(
    breite,
    hoehe,
    (x, y) => gefuellt(breite - 1 - x, y),
  );

  /// Um 90° im Uhrzeigersinn drehen („liegt“; Breite und Höhe tauschen).
  SchattenMaske drehen90() => SchattenMaske.ausPixeln(
    hoehe,
    breite,
    (x, y) => gefuellt(y, hoehe - 1 - x),
  );

  /// Um 180° drehen.
  SchattenMaske drehen180() => SchattenMaske.ausPixeln(
    breite,
    hoehe,
    (x, y) => gefuellt(breite - 1 - x, hoehe - 1 - y),
  );

  /// Um 270° im Uhrzeigersinn (= 90° dagegen) drehen.
  SchattenMaske drehen270() => SchattenMaske.ausPixeln(
    hoehe,
    breite,
    (x, y) => gefuellt(breite - 1 - y, x),
  );

  /// Alle 8 Lagen (4 Drehungen, jeweils ungespiegelt und gespiegelt).
  List<SchattenMaske> get alleLagen {
    final a = this;
    final b = spiegeln();
    return [
      a,
      a.drehen90(),
      a.drehen180(),
      a.drehen270(),
      b,
      b.drehen90(),
      b.drehen180(),
      b.drehen270(),
    ];
  }

  /// Gleicher Umriss (zugeschnitten, Pixel für Pixel)?
  bool gleich(SchattenMaske o) {
    if (breite != o.breite || hoehe != o.hoehe) return false;
    for (var y = 0; y < hoehe; y++) {
      if (_zeilen[y] != o._zeilen[y]) return false;
    }
    return true;
  }

  /// Gleicher Umriss in irgendeiner der 8 Lagen von [o]?
  bool gleichInIrgendeinerLage(SchattenMaske o) => o.alleLagen.any(gleich);

  /// Zwei Umrisse übereinander, beide unten bündig (der Schatten steht auf
  /// dem Boden). [versatz] = Verschiebung der linken Kante von [b] gegenüber
  /// [a] in Bildpixeln (im Spiel mal 3), negativ = [b] liegt weiter links.
  static SchattenMaske uebereinander(
    SchattenMaske a,
    SchattenMaske b,
    int versatz,
  ) {
    final ax = versatz < 0 ? -versatz : 0;
    final bx = versatz < 0 ? 0 : versatz;
    final breite = max(ax + a.breite, bx + b.breite);
    final hoehe = max(a.hoehe, b.hoehe);
    return SchattenMaske.ausPixeln(breite, hoehe, (x, y) {
      final ay = y - (hoehe - a.hoehe);
      final by = y - (hoehe - b.hoehe);
      return a.gefuellt(x - ax, ay) || b.gefuellt(x - bx, by);
    });
  }

  /// ASCII-Bild (`#`/`.`) zum Ausgeben in Tests.
  @override
  String toString() => [
    for (var y = 0; y < hoehe; y++)
      [for (var x = 0; x < breite; x++) gefuellt(x, y) ? '#' : '.'].join(),
  ].join('\n');
}

final _tabelle12 = () {
  final t = Uint8List(4096);
  for (var i = 1; i < 4096; i++) {
    t[i] = t[i >> 1] + (i & 1);
  }
  return t;
}();

int _bits(int z) {
  if (z < 1 << 24) return _tabelle12[z & 0xFFF] + _tabelle12[z >> 12];
  var n = 0;
  while (z != 0) {
    z &= z - 1;
    n++;
  }
  return n;
}

/// Größte Übereinstimmung (gemeinsame Pixel / Vereinigung, 0 bis 1) über alle
/// Verschiebungen. Mit [genug] hört die Suche auf, sobald ein Wert darüber
/// liegt (reicht, um eine Regel zu verwerfen).
double _besteUeberdeckung(SchattenMaske a, SchattenMaske b, [double? genug]) {
  final pa = a.pixel, pb = b.pixel;
  if (pa == 0 || pb == 0) return 0;
  var best = 0.0;
  for (var dy = -(b.hoehe - 1); dy <= a.hoehe - 1; dy++) {
    final y0 = max(0, dy), y1 = min(a.hoehe, b.hoehe + dy);
    for (var dx = -(b.breite - 1); dx <= a.breite - 1; dx++) {
      var gemeinsam = 0;
      for (var y = y0; y < y1; y++) {
        final zb = b._zeilen[y - dy];
        final verschoben = dx >= 0 ? zb << dx : zb >> -dx;
        gemeinsam += _bits(a._zeilen[y] & verschoben);
      }
      if (gemeinsam == 0) continue;
      final r = gemeinsam / (pa + pb - gemeinsam);
      if (r > best) {
        best = r;
        if (genug != null && best > genug) return best;
      }
    }
  }
  return best;
}

/// Abstand zweier Umrisse in Pixeln, die sich unterscheiden, geteilt durch
/// die Vereinigung beider Masken, bei bester Ausrichtung (ux-spec 10.1):
/// 0 = deckungsgleich, 1 = nichts gemeinsam. Die Regel verlangt ≥ 0,2.
double schattenAbstand(SchattenMaske a, SchattenMaske b) =>
    1 - _besteUeberdeckung(a, b);

/// Wie `schattenAbstand(a, b) >= grenze`, bricht aber früh ab.
bool _abstandAb(SchattenMaske a, SchattenMaske b, double grenze) =>
    1 - _besteUeberdeckung(a, b, 1 - grenze) >= grenze;

// ===========================================================================
// 2. Motive und Umriss-Gruppen (ux-spec 10.1)
// ===========================================================================

/// Umriss-Gruppen: „sehr verschieden“ = alle Karten aus verschiedenen
/// Gruppen, „ähnlich“ = aus derselben Gruppe.
enum SchattenGruppe {
  figur('Figur'),
  breit('breit'),
  rund('rund'),
  hoch('hoch'),
  kleinZackig('klein-zackig');

  const SchattenGruppe(this.label);

  final String label;

  /// Nachbargruppen zum Auffüllen, wenn die eigene Gruppe nicht reicht
  /// (Fußnote zu 10.5): Figur ↔ hoch, breit ↔ klein-zackig, rund ↔
  /// klein-zackig.
  List<SchattenGruppe> get nachbarn => switch (this) {
    figur => const [hoch],
    hoch => const [figur],
    breit => const [kleinZackig],
    rund => const [kleinZackig],
    kleinZackig => const [breit, rund],
  };
}

/// Die 19 Bilder, aus denen ein Schatten werden kann (ux-spec 10.1).
/// Reihenfolge = Reihenfolge in der Spec; sie bestimmt die Ziehung.
enum SchattenMotiv {
  teddy('Teddy', SchattenGruppe.figur),
  hund('Hund', SchattenGruppe.figur),
  roboter('Roboter', SchattenGruppe.figur),
  schaf('Schaf', SchattenGruppe.breit),
  igel('Igel', SchattenGruppe.breit),
  schnecke('Schnecke', SchattenGruppe.breit),
  maus('Maus', SchattenGruppe.breit),
  zug('Zug', SchattenGruppe.breit),
  ball('Ball', SchattenGruppe.rund),
  wolke('Wolke', SchattenGruppe.rund),
  herz('Herz', SchattenGruppe.rund),
  mond('Mond', SchattenGruppe.rund),
  kerze('Kerze', SchattenGruppe.hoch),
  hase('Hase', SchattenGruppe.hoch),
  eule('Eule', SchattenGruppe.hoch),
  sternKumpel('Stern-Kumpel', SchattenGruppe.kleinZackig),
  kreisel('Kreisel', SchattenGruppe.kleinZackig),
  ente('Ente', SchattenGruppe.kleinZackig),
  pilz('Pilz', SchattenGruppe.kleinZackig);

  const SchattenMotiv(this.label, this.gruppe);

  /// Name für TalkBack („Karte Teddy“).
  final String label;
  final SchattenGruppe gruppe;

  /// Das vorhandene Bild (`sprites.dart`, `puzzle_sprites.dart`). Nichts ist
  /// neu gezeichnet; Mond und Herz sind die 10 × 10-Symbole des Sudokus.
  PixelSprite get sprite => switch (this) {
    teddy => teddySprite,
    hund => dogSprite,
    roboter => robotSprite,
    schaf => sheepSprite,
    igel => hedgehogSprite,
    schnecke => snailSprite,
    maus => mouseA,
    zug => trainSprite,
    ball => ballSprite,
    wolke => cloudSprite,
    herz => symbolSprites[4],
    mond => symbolSprites[0],
    kerze => candleLit,
    hase => bunnySprite,
    eule => owlSprite,
    sternKumpel => starBuddyA,
    kreisel => topA,
    ente => duckSprite,
    pilz => mushSprite,
  };

  /// Umriss, zugeschnitten, ungedreht. Einmal berechnet.
  SchattenMaske get maske => _masken[index];

  static final List<SchattenMaske> _masken = [
    for (final m in values) SchattenMaske.ausReihen(m.sprite.rows),
  ];

  /// Alle Motive einer Gruppe, in Spec-Reihenfolge.
  static List<SchattenMotiv> derGruppe(SchattenGruppe g) => [
    for (final m in values)
      if (m.gruppe == g) m,
  ];
}

// ===========================================================================
// 3. Aufgabe und Generator (Tabelle ux-spec 10.5, Regeln 10.1)
// ===========================================================================

/// Wie der Schatten liegt. Die Karten zeigen die Dinge immer ungedreht.
enum SchattenLage {
  /// Wie das Bild.
  gerade,

  /// Links ↔ rechts gespiegelt (ab R4).
  gespiegelt,

  /// Um 90° gedreht, „liegt“ (ab R5).
  gedreht;

  /// Die Maske des Ziels in dieser Lage.
  SchattenMaske anwenden(SchattenMaske m) => switch (this) {
    gerade => m,
    gespiegelt => m.spiegeln(),
    gedreht => m.drehen90(),
  };
}

/// Die Regeln aus ux-spec 10.1 „Lösbarkeit und Eindeutigkeit“. Alle an.
/// Einzeln abschaltbar nur für die Gegenversuche in den Tests.
class SchattenRegeln {
  const SchattenRegeln({
    this.keinGleicherUmriss = true,
    this.mindestAbstand = 0.2,
    this.paareEindeutig = true,
    this.jedesZielTraegtBei = true,
    this.mindestBeitrag = schattenMindestBeitrag,
  });

  /// Kein Ablenker hat denselben Umriss wie ein Ziel, auch nicht gespiegelt
  /// oder um 90°, 180°, 270° gedreht.
  final bool keinGleicherUmriss;

  /// Jeder Ablenker weicht in mindestens so viel der Pixel (Vereinigung
  /// beider Masken, beste Ausrichtung) vom Schatten ab. 0 = Regel aus.
  final double mindestAbstand;

  /// R6: Kein anderes Paar aus zwei Karten ergibt (bis auf [mindestAbstand])
  /// denselben Doppelschatten.
  final bool paareEindeutig;

  /// R6: Jedes der zwei Ziele trägt zum Doppelschatten bei: Der Doppelschatten
  /// ist nicht gleich dem Schatten eines der beiden Ziele allein (keines
  /// deckt das andere ganz, NM1-02).
  final bool jedesZielTraegtBei;

  /// R6: Wie viel jedes der zwei Ziele mindestens zum Doppelschatten
  /// beiträgt (Abstand des Doppelschattens zum Schatten des anderen Ziels
  /// allein, bester Ausrichtung, 0 bis 1). Gilt nur zusammen mit
  /// [jedesZielTraegtBei]; 0 = nur „nicht ganz gedeckt“ (NM1-02).
  final double mindestBeitrag;

  static const alle = SchattenRegeln();
}

/// Eine Zeile der Rang-Tabelle 10.5.
class SchattenRang {
  const SchattenRang({
    required this.karten,
    required this.aehnlich,
    required this.andere,
  });

  /// Karten je Aufgabe (mit den richtigen).
  final int karten;

  /// Ablenker aus der Gruppe des Ziels (Nachbargruppe, wenn sie nicht reicht).
  final int aehnlich;

  /// Ablenker, jeder aus einer anderen Gruppe als das Ziel (alle aus
  /// verschiedenen Gruppen).
  final int andere;
}

/// Ränge R0 bis R6 (ux-spec 10.5, Schattenbilder, 3 Aufgaben je Rätsel).
/// R6 hat in 1 von 3 Aufgaben zwei Dinge: dort sind 2 der 5 Karten richtig
/// und 3 Ablenker.
const schattenRaenge = [
  SchattenRang(karten: 3, aehnlich: 0, andere: 2), // R0 alle andere Gruppen
  SchattenRang(karten: 4, aehnlich: 0, andere: 3), // R1 alle andere Gruppen
  SchattenRang(karten: 4, aehnlich: 1, andere: 2), // R2
  SchattenRang(karten: 5, aehnlich: 2, andere: 2), // R3
  SchattenRang(karten: 5, aehnlich: 3, andere: 1), // R4, jede 2. gespiegelt
  SchattenRang(karten: 5, aehnlich: 4, andere: 0), // R5 gespiegelt/gedreht
  SchattenRang(karten: 5, aehnlich: 4, andere: 0), // R6 wie R5, 1× doppelt
];

/// Aufgaben je Rätsel.
const schattenAufgabenJeRaetsel = 3;

/// R6 (RN1-07 / NM2-03): Jedes der zwei Ziele trägt mindestens so viel zum
/// Doppelschatten bei: Der Doppelschatten weicht vom Schatten jedes Ziels
/// allein in mindestens diesem Anteil der Pixel ab (Vereinigung beider
/// Masken, beste Ausrichtung). 0,10 = ein sichtbarer Rest statt eines
/// Flecks (vorher bis hinunter zu 2,8 %).
const schattenMindestBeitrag = 0.10;

/// Versatz der zwei Umrisse in R6 in Bildpixeln (Schatten ×3 = 12 oder 15
/// Bühnen-px, ux-spec 10.1: 10 bis 16 px; ein Vielfaches von 3, damit die
/// 3 × 3-Pixel des Schattens im Raster bleiben).
const schattenVersaetze = [-5, -4, 4, 5];

/// Eine Aufgabe: Ziel(e), Lage des Schattens, Karten.
class SchattenAufgabe {
  const SchattenAufgabe({
    required this.ziele,
    required this.lage,
    required this.versatz,
    required this.karten,
    required this.aufgefuellt,
  });

  /// Die Dinge, die den Schatten werfen: 1, in R6 manchmal 2.
  final List<SchattenMotiv> ziele;

  /// Lage des Schattens (bei zwei Zielen für beide).
  final SchattenLage lage;

  /// Nur bei zwei Zielen: Versatz der linken Kante des zweiten Ziels
  /// gegenüber dem ersten, in Bildpixeln (im Spiel ×3). 0 sonst.
  final int versatz;

  /// Die Karten in Anzeige-Reihenfolge (zufällig), ungedreht.
  final List<SchattenMotiv> karten;

  /// Mindestens ein „ähnlicher“ Ablenker kam aus der Nachbargruppe.
  final bool aufgefuellt;

  bool get doppel => ziele.length == 2;

  /// Anzahl richtiger Karten (1, in R6 manchmal 2).
  int get richtigeAnzahl => ziele.length;

  /// Indizes der richtigen Karten in [karten].
  List<int> get richtigeKarten => [
    for (var i = 0; i < karten.length; i++)
      if (ziele.contains(karten[i])) i,
  ];

  bool istRichtig(int karte) => ziele.contains(karten[karte]);

  List<SchattenMotiv> get ablenker => [
    for (final k in karten)
      if (!ziele.contains(k)) k,
  ];

  /// Der Umriss an der Wand (in Bildpixeln; im Spiel ×3).
  SchattenMaske get schatten => _schattenVon(ziele, lage, versatz);
}

SchattenMaske _schattenVon(
  List<SchattenMotiv> ziele,
  SchattenLage lage,
  int versatz,
) {
  final a = lage.anwenden(ziele[0].maske);
  if (ziele.length == 1) return a;
  return SchattenMaske.uebereinander(a, lage.anwenden(ziele[1].maske), versatz);
}

/// Zählung für „Reichen die 19 Bilder?“ (Test).
class SchattenStatistik {
  int aufgaben = 0;

  /// Aufgaben, in denen aus der Nachbargruppe aufgefüllt wurde.
  int aufgefuellt = 0;

  /// Versuche insgesamt, und davon verworfene (Regel verletzt oder zu wenig
  /// passende Bilder → neues Ziel).
  int versuche = 0;
  int verworfen = 0;

  /// Die meisten Versuche, die eine einzelne Aufgabe gebraucht hat.
  int meisteVersuche = 0;

  /// Aufgaben, für die auch nach allen Versuchen nichts Gültiges gefunden
  /// wurde (der Generator wirft dann [SchattenGeneratorFehler]).
  int keineGefunden = 0;
}

/// Nach [schattenMaxVersuche] Versuchen fand der Generator keine Aufgabe,
/// die alle Regeln einhält. Die Regeln werden dann nie gelockert.
class SchattenGeneratorFehler extends StateError {
  SchattenGeneratorFehler(super.message);
}

const schattenMaxVersuche = 400;

// Zwischenspeicher für die Ziehung (nur Rechenergebnisse, keine Zustände).
final _lagenMasken = <SchattenMotiv, Map<SchattenLage, SchattenMaske>>{
  for (final m in SchattenMotiv.values)
    m: {for (final l in SchattenLage.values) l: l.anwenden(m.maske)},
};
final _abstandsCache = <int, double>{};
final _gleichCache = <int, bool>{};

SchattenMaske _inLage(SchattenMotiv m, SchattenLage l) => _lagenMasken[m]![l]!;

/// Abstand von Karte [d] zum Schatten-Teil [ziel] in [lage] (zwischengespeichert).
double _abstand(SchattenMotiv d, SchattenMotiv ziel, SchattenLage lage) =>
    _abstandsCache[(d.index * 19 + ziel.index) * 3 + lage.index] ??=
        schattenAbstand(d.maske, _inLage(ziel, lage));

bool _umrissGleich(SchattenMotiv d, SchattenMotiv ziel) =>
    _gleichCache[d.index * 19 + ziel.index] ??= d.maske.gleichInIrgendeinerLage(
      ziel.maske,
    );

/// Hält Ablenker [d] gegen die Ziele die Einzel-Regeln ein? Bei zwei Zielen
/// zusätzlich: Das Paar aus [d] und einem Ziel ergibt einen anderen
/// Doppelschatten (früh aussortieren; die ganze Paar-Regel prüft
/// [schattenAufgabeProbleme] zuletzt).
bool _ablenkerOk(
  SchattenMotiv d,
  List<SchattenMotiv> ziele,
  SchattenLage lage,
  int versatz,
  SchattenRegeln regeln,
) {
  for (final z in ziele) {
    if (regeln.keinGleicherUmriss && _umrissGleich(d, z)) return false;
    if (regeln.mindestAbstand > 0 &&
        _abstand(d, z, lage) < regeln.mindestAbstand) {
      return false;
    }
  }
  if (regeln.paareEindeutig && ziele.length == 2) {
    final grenze = max(regeln.mindestAbstand, 1e-9);
    final wahr = _schattenVon(ziele, lage, versatz);
    for (var k = 0; k < 2; k++) {
      final schluessel =
          (((((ziele[0].index * 19 + ziele[1].index) * 3 + lage.index) * 4 +
                          schattenVersaetze.indexOf(versatz)) *
                      2 +
                  k) *
              19 +
          d.index);
      final ok = _paarMitZielCache[schluessel] ??= _paarOk(
        ziele[k],
        d,
        lage,
        wahr,
        grenze,
      );
      if (!ok) return false;
    }
  }
  return true;
}

final _paarMitZielCache = <int, bool>{};

/// Ergibt jeder Doppelschatten aus [x] und [y] (beide Reihenfolgen, alle
/// Versätze) einen Abstand von mindestens [grenze] zum echten [wahr]?
bool _paarOk(
  SchattenMotiv x,
  SchattenMotiv y,
  SchattenLage lage,
  SchattenMaske wahr,
  double grenze,
) {
  for (final v in schattenVersaetze) {
    if (!_abstandAb(_doppel(x, y, lage, v), wahr, grenze)) return false;
  }
  return true;
}

/// Kleinster Abstand des Doppelschattens aus [x] und [y] (beide Reihenfolgen,
/// alle Versätze) zum echten Doppelschatten [wahr], genau gemessen.
double _paarKleinsterAbstand(
  SchattenMotiv x,
  SchattenMotiv y,
  SchattenLage lage,
  SchattenMaske wahr,
) {
  var kleinster = 1.0;
  for (final v in schattenVersaetze) {
    kleinster = min(kleinster, schattenAbstand(_doppel(x, y, lage, v), wahr));
  }
  return kleinster;
}

/// Doppelschatten von [x] und [y] mit Versatz [v] (zwischengespeichert nicht
/// nötig: wird nur in R6 gebraucht).
SchattenMaske _doppel(
  SchattenMotiv x,
  SchattenMotiv y,
  SchattenLage lage,
  int v,
) => SchattenMaske.uebereinander(_inLage(x, lage), _inLage(y, lage), v);

/// Kleinster Abstand eines anderen Paars zum echten Doppelschatten, über
/// beide Reihenfolgen und alle Versätze. 1 (nichts zu prüfen) ohne Ablenker.
double _paarAbstand(SchattenAufgabe a) {
  final wahr = a.schatten;
  var kleinster = 1.0;
  for (var i = 0; i < a.karten.length; i++) {
    for (var j = i + 1; j < a.karten.length; j++) {
      final x = a.karten[i], y = a.karten[j];
      if (a.ziele.contains(x) && a.ziele.contains(y)) continue;
      kleinster = min(kleinster, _paarKleinsterAbstand(x, y, a.lage, wahr));
    }
  }
  return kleinster;
}

bool _alleAnderenPaareOk(SchattenAufgabe a, SchattenRegeln regeln) {
  final wahr = a.schatten;
  final grenze = max(regeln.mindestAbstand, 1e-9);
  for (var i = 0; i < a.karten.length; i++) {
    for (var j = i + 1; j < a.karten.length; j++) {
      final x = a.karten[i], y = a.karten[j];
      if (a.ziele.contains(x) && a.ziele.contains(y)) continue;
      if (!_paarOk(x, y, a.lage, wahr, grenze)) return false;
    }
  }
  return true;
}

/// Trägt jedes Ziel in [ziele] mindestens [mindest] zum Doppelschatten bei?
/// Der Doppelschatten darf sich vom Schatten jedes einzelnen Ziels nicht
/// nur um weniger als [mindest] unterscheiden (Abstand 0 = gleicher Umriss
/// bei bester Ausrichtung = ein Ziel deckt das andere ganz, NM1-02).
bool _beideZieleTragenBei(
  List<SchattenMotiv> ziele,
  SchattenLage lage,
  int versatz,
  double mindest,
) {
  final wahr = _schattenVon(ziele, lage, versatz);
  final grenze = max(mindest, 1e-9);
  for (final z in ziele) {
    if (!_abstandAb(wahr, _inLage(z, lage), grenze)) return false;
  }
  return true;
}

/// Alle Regeln aus 10.1 an einer fertigen Aufgabe prüfen. Leere Liste =
/// gültig. Unabhängig vom Generator (der Test benutzt nur diese Funktion und
/// eine eigene langsame Rechnung).
List<String> schattenAufgabeProbleme(
  SchattenAufgabe a, {
  SchattenRegeln regeln = SchattenRegeln.alle,
}) {
  final fehler = <String>[];
  if (a.karten.toSet().length != a.karten.length) {
    fehler.add('Karten nicht verschieden');
  }
  for (final z in a.ziele) {
    if (!a.karten.contains(z)) fehler.add('Ziel ${z.name} ist keine Karte');
  }
  if (a.richtigeKarten.length != a.ziele.length) {
    fehler.add('Anzahl richtiger Karten ≠ Ziele');
  }
  for (final d in a.ablenker) {
    for (final z in a.ziele) {
      if (regeln.keinGleicherUmriss && _umrissGleich(d, z)) {
        fehler.add('${d.name} hat den Umriss von ${z.name}');
      }
      final ab = _abstand(d, z, a.lage);
      if (regeln.mindestAbstand > 0 && ab < regeln.mindestAbstand) {
        fehler.add(
          '${d.name} weicht von ${z.name} nur ${(ab * 100).toStringAsFixed(1)} % ab',
        );
      }
    }
  }
  if (regeln.paareEindeutig && a.doppel && !_alleAnderenPaareOk(a, regeln)) {
    final p = _paarAbstand(a);
    fehler.add('anderes Paar weicht nur ${(p * 100).toStringAsFixed(1)} % ab');
  }
  if (regeln.jedesZielTraegtBei &&
      a.doppel &&
      !_beideZieleTragenBei(
        a.ziele,
        a.lage,
        a.versatz,
        regeln.mindestBeitrag,
      )) {
    fehler.add(
      'Ein Ziel trägt zu wenig bei: der Doppelschatten weicht vom Schatten '
      'eines Ziels allein um weniger als ${(regeln.mindestBeitrag * 100).toStringAsFixed(0)} % ab '
      '(deckt ganz bei 0 %)',
    );
  }
  return fehler;
}

/// Kleinster gemessener Abstand der Aufgabe (0 bis 1) über alle Ablenker und
/// (R6) alle Paare, nach den Regeln aus 10.1. Für den Bericht.
double schattenKleinsterAbstand(SchattenAufgabe a) {
  var m = a.doppel ? _paarAbstand(a) : 1.0;
  for (final d in a.ablenker) {
    for (final z in a.ziele) {
      m = min(m, _abstand(d, z, a.lage));
    }
  }
  return m;
}

/// Erzeugt eine Aufgabe für [rang]; [index] = 0, 1, 2 (die Aufgabe im
/// Rätsel; in R4 ist jede zweite gespiegelt), [doppel] = zwei Dinge (nur R6),
/// [benutzt] = Ziele der früheren Aufgaben (kommen nicht noch einmal als
/// Ziel). Reihenfolge: erst Ziel(e), dann Schatten (Lage, Versatz), dann
/// Ablenker, zuletzt die Karten mischen. Findet sich nach
/// [schattenMaxVersuche] Versuchen nichts, wirft sie [SchattenGeneratorFehler].
SchattenAufgabe schattenAufgabe(
  int rang,
  int index,
  Random rng, {
  bool doppel = false,
  Set<SchattenMotiv> benutzt = const {},
  SchattenRegeln regeln = SchattenRegeln.alle,
  SchattenStatistik? statistik,
}) {
  final cfg = schattenRaenge[rang.clamp(0, schattenRaenge.length - 1)];
  statistik?.aufgaben++;
  for (var v = 0; v < schattenMaxVersuche; v++) {
    statistik?.versuche++;
    if (statistik != null && v + 1 > statistik.meisteVersuche) {
      statistik.meisteVersuche = v + 1;
    }
    final a = _versuch(cfg, rang, index, doppel, benutzt, rng, regeln);
    if (a == null) {
      statistik?.verworfen++;
      continue;
    }
    // Letzte Sicherung: nie eine Aufgabe ausgeben, die eine Regel verletzt.
    final probleme = schattenAufgabeProbleme(a, regeln: regeln);
    if (probleme.isNotEmpty) {
      statistik?.verworfen++;
      continue;
    }
    if (a.aufgefuellt) statistik?.aufgefuellt++;
    return a;
  }
  statistik?.keineGefunden++;
  throw SchattenGeneratorFehler(
    'Schattenbilder R$rang, Aufgabe ${index + 1}: nach $schattenMaxVersuche '
    'Versuchen keine regelgerechte Aufgabe',
  );
}

T _zieheAus<T>(List<T> l, Random rng) => l[rng.nextInt(l.length)];

SchattenAufgabe? _versuch(
  SchattenRang cfg,
  int rang,
  int index,
  bool doppel,
  Set<SchattenMotiv> benutzt,
  Random rng,
  SchattenRegeln regeln,
) {
  // 1. Ziel(e).
  final frei = [
    for (final m in SchattenMotiv.values)
      if (!benutzt.contains(m)) m,
  ];
  final z0 = _zieheAus(frei, rng);
  final ziele = [z0];
  if (doppel) {
    final rest = [
      for (final m in frei)
        if (m != z0) m,
    ];
    ziele.add(_zieheAus(rest, rng));
  }

  // 2. Schatten: Lage (und Versatz).
  final lage = switch (rang) {
    < 4 => SchattenLage.gerade,
    4 => index.isOdd ? SchattenLage.gespiegelt : SchattenLage.gerade,
    _ => SchattenLage.values[rng.nextInt(SchattenLage.values.length)],
  };
  final versatz = doppel ? _zieheAus(schattenVersaetze, rng) : 0;
  if (doppel &&
      regeln.jedesZielTraegtBei &&
      !_beideZieleTragenBei(ziele, lage, versatz, regeln.mindestBeitrag)) {
    return null;
  }

  // 3. Ablenker. Die Zahl ändert sich bei zwei Dingen: 5 Karten, 2 richtig.
  final ablenkerZahl = cfg.karten - ziele.length;
  final aehnlich = cfg.aehnlich - (doppel ? ziele.length - 1 : 0);
  final andere = ablenkerZahl - aehnlich;
  final gewaehlt = <SchattenMotiv>[];
  var aufgefuellt = false;

  bool belegt(SchattenMotiv m) => ziele.contains(m) || gewaehlt.contains(m);

  // Ähnliche: Gruppe eines Ziels (bei zwei Zielen abwechselnd), reicht sie
  // nicht, die Nachbargruppe.
  for (var k = 0; k < aehnlich; k++) {
    final g = ziele[k % ziele.length].gruppe;
    var pool = [
      for (final m in SchattenMotiv.derGruppe(g))
        if (!belegt(m) && _ablenkerOk(m, ziele, lage, versatz, regeln)) m,
    ];
    if (pool.isEmpty) {
      aufgefuellt = true;
      pool = [
        for (final n in g.nachbarn)
          for (final m in SchattenMotiv.derGruppe(n))
            if (!belegt(m) && _ablenkerOk(m, ziele, lage, versatz, regeln)) m,
      ];
    }
    if (pool.isEmpty) return null;
    gewaehlt.add(_zieheAus(pool, rng));
  }

  // Andere: je eine aus einer anderen Gruppe als das Ziel, alle aus
  // verschiedenen Gruppen.
  if (andere > 0) {
    final gruppen = [
      for (final g in SchattenGruppe.values)
        if (g != z0.gruppe) g,
    ]..shuffle(rng);
    var geholt = 0;
    for (final g in gruppen) {
      if (geholt == andere) break;
      final pool = [
        for (final m in SchattenMotiv.derGruppe(g))
          if (!belegt(m) && _ablenkerOk(m, ziele, lage, versatz, regeln)) m,
      ];
      if (pool.isEmpty) continue;
      gewaehlt.add(_zieheAus(pool, rng));
      geholt++;
    }
    if (geholt < andere) return null;
  }

  // 4. Karten mischen (Fisher-Yates mit dem Zufallsstart des Rätsels).
  final karten = [...ziele, ...gewaehlt];
  for (var i = karten.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final t = karten[i];
    karten[i] = karten[j];
    karten[j] = t;
  }
  return SchattenAufgabe(
    ziele: List.unmodifiable(ziele),
    lage: lage,
    versatz: versatz,
    karten: List.unmodifiable(karten),
    aufgefuellt: aufgefuellt,
  );
}

// ===========================================================================
// 4. Spielzustand (ux-spec 10.1, Regel 6 im Nachtrag 4)
// ===========================================================================

/// Zustand einer Karte in der laufenden Aufgabe.
enum SchattenKarte {
  /// Antippbar.
  offen,

  /// Falsch getippt: liegt weg, nicht mehr antippbar („Karte Teddy,
  /// weggelegt“).
  weggelegt,

  /// Richtig (Goldrahmen, Häkchen), nicht mehr antippbar.
  richtig,
}

/// Ergebnis eines Tipps auf eine Karte.
enum SchattenTipp {
  /// Richtige Karte. Bei zwei Dingen (R6) ist die Aufgabe erst nach der
  /// zweiten richtigen Karte gelöst ([SchattenPuzzle.aufgabeGeloest]).
  richtig,

  /// Falsche Karte: zählt als Fehler, die Karte wird weggelegt.
  falsch,

  /// Nichts passiert (Karte schon getippt, Aufgabe oder Rätsel schon gelöst,
  /// Nummer außerhalb).
  nichts,
}

/// Schattenbilder: 3 Aufgaben je Rätsel, je Aufgabe ein Schatten und 3 bis 5
/// Karten. Tipp auf eine Karte, bis die richtige(n) gefunden sind.
///
/// Ablauf für die Oberfläche: [tippe] → bei [SchattenTipp.richtig] und
/// [aufgabeGeloest] zeigt sie den Schatten als farbiges Bild und ruft nach
/// 800 ms [weiter]. Nach der dritten Aufgabe ist [solved] wahr.
class SchattenPuzzle extends Puzzle {
  SchattenPuzzle._(this.rang, this.aufgaben);

  /// Drei Aufgaben für [rang] (0 bis 6). Gleicher Zufallsstart → gleiches
  /// Rätsel. R6: in 1 von 3 Aufgaben zwei Dinge. Wirft
  /// [SchattenGeneratorFehler], wenn keine regelgerechte Aufgabe zu finden ist.
  factory SchattenPuzzle.generate(
    int rang,
    Random rng, {
    SchattenRegeln regeln = SchattenRegeln.alle,
    SchattenStatistik? statistik,
  }) {
    final r = rang.clamp(0, schattenRaenge.length - 1);
    final doppelAn = r == 6 ? rng.nextInt(schattenAufgabenJeRaetsel) : -1;
    final benutzt = <SchattenMotiv>{};
    final aufgaben = <SchattenAufgabe>[];
    for (var i = 0; i < schattenAufgabenJeRaetsel; i++) {
      final a = schattenAufgabe(
        r,
        i,
        rng,
        doppel: i == doppelAn,
        benutzt: benutzt,
        regeln: regeln,
        statistik: statistik,
      );
      benutzt.addAll(a.ziele);
      aufgaben.add(a);
    }
    return SchattenPuzzle._(r, List.unmodifiable(aufgaben));
  }

  @override
  MinigameType get type => MinigameType.schatten;
  @override
  final int rang;

  /// Alle drei Aufgaben (steht beim Erzeugen fest).
  final List<SchattenAufgabe> aufgaben;

  int _nr = 0;
  int _fortschritt = 0;
  int _fehler = 0;
  int _fehlerInAufgabe = 0;
  bool _aufgabeGeloest = false;
  final Set<int> _weggelegt = {};
  final Set<int> _richtig = {};

  /// Nummer der laufenden Aufgabe, 0 bis 2. Bleibt auf der gelösten Aufgabe
  /// stehen, bis [weiter] gerufen wird (damit sie als „gelöst gezeigt“
  /// ablesbar ist).
  int get aufgabeNr => _nr;

  /// Die laufende Aufgabe.
  SchattenAufgabe get aufgabe => aufgaben[_nr];

  /// Gelöste Aufgaben, 0 bis 3 (für die Fortschrittsanzeige).
  int get fortschritt => _fortschritt;

  /// Ist die laufende Aufgabe gelöst (alle richtigen Karten gefunden oder
  /// per Hilfe gezeigt)? Dann bleibt sie so lesbar, bis [weiter] kommt.
  bool get aufgabeGeloest => _aufgabeGeloest;

  /// Falsche Tipps in der laufenden Aufgabe.
  int get fehlerInAufgabe => _fehlerInAufgabe;

  /// Richtige Karten, die in der laufenden Aufgabe schon gefunden sind.
  int get gefunden => _richtig.length;

  /// Falsche Tipps über alle 3 Aufgaben (Fehler für den Rang, 10.5).
  @override
  int get mistakes => _fehler;

  /// Alle drei Aufgaben gelöst, oder per Hilfe.
  @override
  bool get solved => _fortschritt >= schattenAufgabenJeRaetsel;

  SchattenKarte karte(int i) => _richtig.contains(i)
      ? SchattenKarte.richtig
      : _weggelegt.contains(i)
      ? SchattenKarte.weggelegt
      : SchattenKarte.offen;

  /// Darf die Karte [i] jetzt getippt werden?
  bool kannTippen(int i) =>
      !solved &&
      !_aufgabeGeloest &&
      i >= 0 &&
      i < aufgabe.karten.length &&
      karte(i) == SchattenKarte.offen;

  /// Tipp auf Karte [i] der laufenden Aufgabe.
  SchattenTipp tippe(int i) {
    if (!kannTippen(i)) return SchattenTipp.nichts;
    if (!aufgabe.istRichtig(i)) {
      _weggelegt.add(i);
      _fehler++;
      _fehlerInAufgabe++;
      return SchattenTipp.falsch;
    }
    _richtig.add(i);
    if (_richtig.length >= aufgabe.richtigeAnzahl) {
      _aufgabeGeloest = true;
      _fortschritt++;
    }
    return SchattenTipp.richtig;
  }

  /// Nach dem gelösten Bild zur nächsten Aufgabe. false, wenn es nichts zu
  /// tun gibt (Aufgabe nicht gelöst oder Rätsel fertig).
  bool weiter() {
    if (!_aufgabeGeloest || solved) return false;
    _nr++;
    _aufgabeGeloest = false;
    _fehlerInAufgabe = 0;
    _weggelegt.clear();
    _richtig.clear();
    return true;
  }

  /// Hilfe (D15, Regel 6 im Nachtrag 4): löst das GANZE Rätsel. Die laufende
  /// Aufgabe zeigt alle richtigen Karten und bleibt als gelöst stehen, die
  /// übrigen Aufgaben entfallen ([fortschritt] = 3). Falsche Karten bleiben
  /// weggelegt; es zählt kein Fehler dazu (den „1 Fehler“ der Hilfe zählt
  /// `fehlerFuerRang`).
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    _richtig
      ..clear()
      ..addAll(aufgabe.richtigeKarten);
    _aufgabeGeloest = true;
    _fortschritt = schattenAufgabenJeRaetsel;
    return true;
  }
}

/// `schatten_aha` („Siehst du? Es war nur ein Schatten!“, ux-spec 10.1 und
/// 10.8) in den ersten 3 Rätseln je Profil.
///
/// [erklaerungenSchatten] ist `erklaerungen[schatten]` **im Moment des
/// Lösens**. Der Zähler zählt bei „Los!“ in der Erklärung hoch
/// (`DreamfallGame.erklaerungGestartet`, `dreamfall_game.dart:1016`), also
/// **vor** dem Rätsel: Beim 1. Rätsel steht er beim Lösen auf 1, beim 4. auf
/// 4. Darum gilt genau `≤ 3`. Wer stattdessen den Wert vom Öffnen liest
/// (`ErklaerungKontext.zaehler`, `minigame_view.dart:245`, der Stand vor dem
/// Hochzählen), muss 1 addieren.
bool schattenAhaZeigen(int erklaerungenSchatten) => erklaerungenSchatten <= 3;
