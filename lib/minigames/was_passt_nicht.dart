import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/world_sprites.dart';

/// Was passt nicht? (ux-spec 10.4, Rang-Tabelle 10.5, D28 Nachtrag 4).
///
/// Nur Logik als reines Dart: Kartenmodell, Bild-Listen, Generator, Regeln,
/// Spielzustand, TalkBack-Text. Die Oberfläche kommt in der nächsten Karte.
///
/// **Farbe ist nie ein Merkmal.** Eine Karte besteht aus Bild, Richtung,
/// Anzahl und Größe. Es gibt keine Farbe im Modell, und kein Bild wird
/// umgefärbt.

// ===========================================================================
// 1. Bilder und Gruppen (ux-spec 10.4)
// ===========================================================================

/// Oberbegriff / Gruppe eines Bildes. `symbole` hat nur das Herz: es ist in
/// keinem der drei Oberbegriffe der Spec und dient nur als „andere Gruppe“.
enum WpnGruppe { tiere, spielsachen, himmel, symbole }

/// Grammatisches Geschlecht (für den TalkBack-Text).
enum _Genus { m, w, s }

/// Wohin das Bild ungespiegelt schaut. Nur für Bilder, die für „Richtung“
/// benutzt werden.
enum WpnBlick { links, rechts }

/// Die 17 Bilder (ux-spec 10.4 „Bilder“: alle vorhanden, neu: keine).
/// Teddy und Roboter gibt es hier absichtlich nicht (MG2-4-09).
enum WpnBild {
  schaf('Schaf', 'Schafe', _Genus.s, WpnGruppe.tiere),
  hund('Hund', 'Hunde', _Genus.m, WpnGruppe.tiere),
  ente('Ente', 'Enten', _Genus.w, WpnGruppe.tiere, WpnBlick.rechts),
  igel('Igel', 'Igel', _Genus.m, WpnGruppe.tiere, WpnBlick.rechts),
  hase('Hase', 'Hasen', _Genus.m, WpnGruppe.tiere),
  eule('Eule', 'Eulen', _Genus.w, WpnGruppe.tiere, WpnBlick.rechts),
  schnecke('Schnecke', 'Schnecken', _Genus.w, WpnGruppe.tiere, WpnBlick.rechts),
  maus('Maus', 'Mäuse', _Genus.w, WpnGruppe.tiere, WpnBlick.links),
  fisch('Fisch', 'Fische', _Genus.m, WpnGruppe.tiere),
  ball('Ball', 'Bälle', _Genus.m, WpnGruppe.spielsachen),
  kreisel('Kreisel', 'Kreisel', _Genus.m, WpnGruppe.spielsachen),
  zug('Zug', 'Züge', _Genus.m, WpnGruppe.spielsachen),
  flugzeug('Flugzeug', 'Flugzeuge', _Genus.s, WpnGruppe.spielsachen),
  mond('Mond', 'Monde', _Genus.m, WpnGruppe.himmel, WpnBlick.rechts),
  wolke('Wolke', 'Wolken', _Genus.w, WpnGruppe.himmel),
  sternKumpel('Stern-Kumpel', 'Stern-Kumpel', _Genus.m, WpnGruppe.himmel),
  herz('Herz', 'Herzen', _Genus.s, WpnGruppe.symbole);

  const WpnBild(
    this.label,
    this.mehrzahl,
    this._genus,
    this.gruppe, [
    this.blick,
  ]);

  /// Name für TalkBack (Einzahl) und Mehrzahl.
  final String label;
  final String mehrzahl;
  final _Genus _genus;
  final WpnGruppe gruppe;

  /// Blickrichtung des ungespiegelten Bildes; null = keine (symmetrisch oder
  /// nicht für „Richtung“ vorgesehen).
  final WpnBlick? blick;

  /// Das vorhandene Bild (`sprites.dart`, `puzzle_sprites.dart`,
  /// `world_sprites.dart`). Nichts ist neu gezeichnet.
  PixelSprite get sprite => switch (this) {
    schaf => sheepSprite,
    hund => dogSprite,
    ente => duckSprite,
    igel => hedgehogSprite,
    hase => bunnySprite,
    eule => owlSprite,
    schnecke => snailSprite,
    maus => mouseA,
    fisch => fischSprite,
    ball => ballSprite,
    kreisel => topA,
    zug => trainSprite,
    flugzeug => planeSprite,
    mond => symbolSprites[0],
    wolke => cloudSprite,
    sternKumpel => starBuddyA,
    herz => symbolSprites[4],
  };

  /// Breite und Höhe des Bildes in Pixeln (1-fach).
  int get breite => sprite.width;
  int get hoehe => sprite.height;

  /// Für „Anzahl“: nur Bilder bis 11 × 10 Pixel, damit 2 nebeneinander und 3
  /// im Dreieck in eine Karte passen (ux-spec 10.4). Die Spec nennt Ente,
  /// Ball, Mond, Herz, Hase, Eule, Wolke, Kreisel, Stern-Kumpel; die Eule ist
  /// aber 10 × 12 und fällt unter der Größen-Regel heraus (Abweichung, siehe
  /// Bericht). Beides muss stimmen: auf der Liste UND bis 11 × 10.
  bool get anzahlBild =>
      _anzahlListe.contains(this) &&
      breite <= wpnAnzahlMaxBreite &&
      hoehe <= wpnAnzahlMaxHoehe;

  /// Für „Richtung“: nur Bilder, die gespiegelt anders aussehen (ux-spec
  /// 10.4: Ente, Hase, Eule, Mond, Maus, Schnecke, Igel). Der Hase sieht
  /// gespiegelt gleich aus (Pixel für Pixel symmetrisch, Test
  /// „Richtung-Bilder“) und ist deshalb NICHT dabei (Abweichung, siehe
  /// Bericht). Ball, Herz, Kreisel nie.
  bool get richtungBild => _richtungListe.contains(this);

  static const _anzahlListe = {
    ente, ball, mond, herz, hase, eule, wolke, kreisel, sternKumpel, //
  };
  static const _richtungListe = {ente, eule, mond, maus, schnecke, igel};

  /// Alle Bilder einer Gruppe, in Reihenfolge der Aufzählung.
  static List<WpnBild> derGruppe(WpnGruppe g) => [
    for (final b in values)
      if (b.gruppe == g) b,
  ];
}

/// Größte Breite und Höhe (1-fach) eines Bildes für „Anzahl“.
const wpnAnzahlMaxBreite = 11;
const wpnAnzahlMaxHoehe = 10;

// ===========================================================================
// 2. Karte und Merkmale
// ===========================================================================

enum WpnRichtung { normal, gespiegelt }

/// 2-fach ist die Normalgröße der Bilder auf der Karte, 1-fach die kleine.
enum WpnGroesse {
  gross(2),
  klein(1);

  const WpnGroesse(this.faktor);

  /// Pixel-Vergrößerung auf der Karte.
  final int faktor;
}

/// Die Merkmale, in denen sich eine Karte unterscheiden kann. **Keine
/// Farbe.** Oberbegriff folgt aus dem Bild (ab R5 Ziel-Merkmal).
enum WpnMerkmal { art, richtung, anzahl, groesse, oberbegriff }

/// Eine Karte: Bild, Richtung, Anzahl (1, 2, 3) und Größe.
class WpnKarte {
  const WpnKarte(
    this.bild, {
    this.richtung = WpnRichtung.normal,
    this.anzahl = 1,
    this.groesse = WpnGroesse.gross,
  }) : assert(anzahl >= 1 && anzahl <= 3);

  final WpnBild bild;
  final WpnRichtung richtung;
  final int anzahl;
  final WpnGroesse groesse;

  /// Der Wert der Karte in einem Merkmal (für „allein anders“).
  Object wert(WpnMerkmal m) => switch (m) {
    WpnMerkmal.art => bild,
    WpnMerkmal.richtung => richtung,
    WpnMerkmal.anzahl => anzahl,
    WpnMerkmal.groesse => groesse,
    WpnMerkmal.oberbegriff => bild.gruppe,
  };

  WpnKarte mit({
    WpnBild? bild,
    WpnRichtung? richtung,
    int? anzahl,
    WpnGroesse? groesse,
  }) => WpnKarte(
    bild ?? this.bild,
    richtung: richtung ?? this.richtung,
    anzahl: anzahl ?? this.anzahl,
    groesse: groesse ?? this.groesse,
  );

  @override
  bool operator ==(Object other) =>
      other is WpnKarte &&
      other.bild == bild &&
      other.richtung == richtung &&
      other.anzahl == anzahl &&
      other.groesse == groesse;

  @override
  int get hashCode => Object.hash(bild, richtung, anzahl, groesse);

  @override
  String toString() =>
      'WpnKarte(${bild.name}, ${richtung.name}, $anzahl×, ${groesse.name})';
}

// ===========================================================================
// 3. TalkBack, Platz auf der Karte, Bild der Karte
// ===========================================================================

const _zahlWort = ['', 'ein', 'zwei', 'drei'];

/// Beschreibung einer Karte für TalkBack (ux-spec 10.4: „zwei Enten, schauen
/// nach rechts“, „ein großer Ball“). Nennt **alle** Merkmale: Anzahl, Größe,
/// Art und, bei Bildern mit Blickrichtung, die Richtung.
String wpnKartenBeschreibung(WpnKarte k) {
  final b = k.bild;
  final gross = k.groesse == WpnGroesse.gross;
  final String kern;
  if (k.anzahl == 1) {
    final (artikel, endung) = switch (b._genus) {
      _Genus.m => ('ein', 'er'),
      _Genus.w => ('eine', 'e'),
      _Genus.s => ('ein', 'es'),
    };
    kern = '$artikel ${gross ? 'groß' : 'klein'}$endung ${b.label}';
  } else {
    kern = '${_zahlWort[k.anzahl]} ${gross ? 'große' : 'kleine'} ${b.mehrzahl}';
  }
  final blick = b.blick;
  if (blick == null) return kern;
  final nachRechts =
      (blick == WpnBlick.rechts) == (k.richtung == WpnRichtung.normal);
  final seite = nachRechts ? 'rechts' : 'links';
  final viele = k.anzahl > 1;
  final satz = b == WpnBild.mond
      ? (viele ? 'öffnen sich nach $seite' : 'öffnet sich nach $seite')
      : (viele ? 'schauen nach $seite' : 'schaut nach $seite');
  return '$kern, $satz';
}

/// Karten-Maße (ux-spec 10.4): 48 breit, 46 hoch bei 4 Karten, 44 bei 5 und 6.
const wpnKartenBreite = 48;
const wpnKartenHoeheMin = 44;

/// Abstand zweier Bilder auf der Karte (Pixel).
const wpnBildAbstandX = 2;
const wpnBildAbstandY = 1;

/// Linke obere Ecken der Bilder auf einer Karte der Größe [kartenBreite] ×
/// [kartenHoehe]: 1 mittig, 2 nebeneinander, 3 als Dreieck (eins oben, zwei
/// unten). [bildBreite] und [bildHoehe] sind die 1-fach-Maße, [faktor] die
/// Vergrößerung. Die Gruppe steht mittig. Liefert (x, y) je Bild.
List<(int, int)> wpnPlaetze({
  required int bildBreite,
  required int bildHoehe,
  required int anzahl,
  required int faktor,
  int kartenBreite = wpnKartenBreite,
  int kartenHoehe = wpnKartenHoeheMin,
}) {
  final w = bildBreite * faktor, h = bildHoehe * faktor;
  final zweiBreit = 2 * w + wpnBildAbstandX;
  switch (anzahl) {
    case 1:
      return [((kartenBreite - w) ~/ 2, (kartenHoehe - h) ~/ 2)];
    case 2:
      final x0 = (kartenBreite - zweiBreit) ~/ 2;
      final y = (kartenHoehe - h) ~/ 2;
      return [(x0, y), (x0 + w + wpnBildAbstandX, y)];
    case 3:
      final x0 = (kartenBreite - zweiBreit) ~/ 2;
      final gesamtH = 2 * h + wpnBildAbstandY;
      final y0 = (kartenHoehe - gesamtH) ~/ 2;
      final y1 = y0 + h + wpnBildAbstandY;
      return [
        ((kartenBreite - w) ~/ 2, y0),
        (x0, y1),
        (x0 + w + wpnBildAbstandX, y1),
      ];
  }
  throw ArgumentError.value(anzahl, 'anzahl', 'nur 1, 2 oder 3');
}

/// Platz-Bedarf der Bilder einer Karte (Breite, Höhe) in Pixeln.
(int, int) wpnBedarf(WpnKarte k) {
  final w = k.bild.breite * k.groesse.faktor;
  final h = k.bild.hoehe * k.groesse.faktor;
  return switch (k.anzahl) {
    1 => (w, h),
    2 => (2 * w + wpnBildAbstandX, h),
    _ => (2 * w + wpnBildAbstandX, 2 * h + wpnBildAbstandY),
  };
}

/// Passen die Bilder der Karte in die Karte, mit 1 Pixel Rand?
bool wpnPasstInKarte(
  WpnKarte k, {
  int kartenBreite = wpnKartenBreite,
  int kartenHoehe = wpnKartenHoeheMin,
}) {
  final (b, h) = wpnBedarf(k);
  return b <= kartenBreite - 2 && h <= kartenHoehe - 2;
}

final _bildCache = <int, List<int>>{};

/// Das gezeichnete Bild einer Karte als Zahlenliste (je Bildpixel x, y,
/// Farbwert), auf einer Karte von 48 × 44. Mit [grau] ist der Farbwert die
/// Helligkeit (0 bis 255, Graustufen-Probe). Zwei Karten sehen gleich aus,
/// wenn die Listen gleich sind. Mit [grau] false ist der Farbwert die echte
/// Farbe (ARGB).
List<int> wpnKartenBild(WpnKarte k, {bool grau = false}) {
  final schluessel =
      (((k.bild.index * 2 + k.richtung.index) * 3 + (k.anzahl - 1)) * 2 +
              k.groesse.index) *
          2 +
      (grau ? 1 : 0);
  return _bildCache[schluessel] ??= _kartenBildBerechnen(k, grau);
}

List<int> _kartenBildBerechnen(WpnKarte k, bool grau) {
  final s = k.bild.sprite;
  final f = k.groesse.faktor;
  final plaetze = wpnPlaetze(
    bildBreite: s.width,
    bildHoehe: s.height,
    anzahl: k.anzahl,
    faktor: f,
  );
  final aus = <int>[];
  for (final (ox, oy) in plaetze) {
    for (var y = 0; y < s.height; y++) {
      final reihe = s.rows[y];
      for (var x = 0; x < reihe.length; x++) {
        final c = reihe[x];
        if (c == '.') continue;
        final farbe = s.pal[c];
        if (farbe == null) continue;
        final sx = k.richtung == WpnRichtung.gespiegelt ? s.width - 1 - x : x;
        final argb = farbe.toARGB32();
        final wert = grau ? _helligkeit(argb) : argb;
        aus
          ..add(ox + sx * f)
          ..add(oy + y * f)
          ..add(wert);
      }
    }
  }
  // Reihenfolge der Pixel hängt von Spiegeln ab: nach Ort ordnen.
  final n = aus.length ~/ 3;
  final idx = List<int>.generate(n, (i) => i)
    ..sort((a, b) {
      final dy = aus[a * 3 + 1] - aus[b * 3 + 1];
      return dy != 0 ? dy : aus[a * 3] - aus[b * 3];
    });
  return List.unmodifiable([
    for (final i in idx) ...[aus[i * 3], aus[i * 3 + 1], aus[i * 3 + 2]],
  ]);
}

int _helligkeit(int argb) {
  final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
  return ((299 * r + 587 * g + 114 * b) / 1000).round();
}

/// Anzahl Pixel, in denen sich die Bilder zweier Karten unterscheiden (an
/// einer Stelle nur eine Karte gefüllt, oder anderer Farb- bzw. Grauwert).
/// Mit [grau] ohne Farbe.
int wpnKartenUnterschied(WpnKarte a, WpnKarte b, {bool grau = false}) {
  final x = wpnKartenBild(a, grau: grau), y = wpnKartenBild(b, grau: grau);
  var i = 0, j = 0, n = 0;
  while (i < x.length || j < y.length) {
    if (i >= x.length) {
      n++;
      j += 3;
    } else if (j >= y.length) {
      n++;
      i += 3;
    } else {
      final ox = x[i + 1] * 1000 + x[i], oy = y[j + 1] * 1000 + y[j];
      if (ox == oy) {
        if (x[i + 2] != y[j + 2]) n++;
        i += 3;
        j += 3;
      } else if (ox < oy) {
        n++;
        i += 3;
      } else {
        n++;
        j += 3;
      }
    }
  }
  return n;
}

/// Mindestens so viele Pixel müssen sich unterscheiden, damit ein Kind den
/// Unterschied zweier Karten sieht (Regel 3). Ein einzelner anderer Pixel
/// (z. B. beim Kreisel) zählt nicht.
const wpnMindestUnterschied = 6;

/// Sehen zwei Karten gleich aus (Pixel für Pixel)? Mit [grau] ohne Farbe.
bool wpnSehenGleichAus(WpnKarte a, WpnKarte b, {bool grau = false}) =>
    wpnKartenUnterschied(a, b, grau: grau) == 0;

/// Wie viele Pixel unterscheiden das Bild von seinem Spiegelbild (Farbe und
/// Ort)? 0 = symmetrisch. Für den Test „Richtung-Bilder“.
int wpnSpiegelUnterschied(WpnBild b) {
  final s = b.sprite;
  var n = 0;
  for (var y = 0; y < s.height; y++) {
    for (var x = 0; x < s.width; x++) {
      final a = x < s.rows[y].length ? s.rows[y][x] : '.';
      final c = s.width - 1 - x < s.rows[y].length
          ? s.rows[y][s.width - 1 - x]
          : '.';
      if (a != c && !(a == '.' && c == '.')) n++;
    }
  }
  return n;
}

// ===========================================================================
// 4. Rang-Tabelle (ux-spec 10.5) und Regeln (10.4)
// ===========================================================================

/// Eine Zeile der Rang-Tabelle 10.5.
class WpnRang {
  const WpnRang({
    required this.karten,
    required this.ziele,
    required this.ablenkung,
    this.gleicheGruppe = true,
    this.anzahlWerte = const [1, 2, 3],
  });

  /// Karten je Aufgabe (mit der einen, die nicht passt).
  final int karten;

  /// Erlaubte Ziel-Merkmale.
  final List<WpnMerkmal> ziele;

  /// Wie viele andere Merkmale wechseln (0, 1, 2).
  final int ablenkung;

  /// Art: false (R0–R1) = anderes Ding aus einer anderen Gruppe, true (ab
  /// R2) = aus derselben Gruppe.
  final bool gleicheGruppe;

  /// Werte, die „Anzahl“ als Ziel-Merkmal annehmen darf (R1: 1 und 2).
  final List<int> anzahlWerte;
}

const _a = WpnMerkmal.art;
const _r = WpnMerkmal.richtung;
const _z = WpnMerkmal.anzahl;
const _g = WpnMerkmal.groesse;
const _o = WpnMerkmal.oberbegriff;

/// Ränge R0 bis R6 (ux-spec 10.5, 3 Aufgaben je Rätsel).
const wpnRaenge = [
  WpnRang(karten: 4, ziele: [_a], ablenkung: 0, gleicheGruppe: false), // R0
  WpnRang(
    karten: 4,
    ziele: [_a, _z],
    ablenkung: 0,
    gleicheGruppe: false,
    anzahlWerte: [1, 2],
  ), // R1
  WpnRang(karten: 5, ziele: [_a, _r, _z], ablenkung: 0), // R2
  WpnRang(karten: 5, ziele: [_a, _r, _z, _g], ablenkung: 0), // R3
  WpnRang(karten: 6, ziele: [_a, _r, _z, _g], ablenkung: 1), // R4
  WpnRang(karten: 6, ziele: [_a, _r, _z, _g, _o], ablenkung: 1), // R5
  WpnRang(karten: 6, ziele: [_a, _r, _z, _g, _o], ablenkung: 2), // R6
];

/// Aufgaben je Rätsel.
const wpnAufgabenJeRaetsel = 3;

/// Die Regeln aus ux-spec 10.4 „Lösbarkeit und Eindeutigkeit“. Alle an.
/// Einzeln abschaltbar nur für die Gegenversuche in den Tests.
class WpnRegeln {
  const WpnRegeln({
    this.zielEinheitlich = true,
    this.ablenkungMindestensZwei = true,
    this.sichtbarOhneFarbe = true,
    this.oberbegriffRein = true,
  });

  /// (1) Im Ziel-Merkmal haben alle Karten bis auf eine denselben Wert.
  final bool zielEinheitlich;

  /// (2) Jeder Wert eines Ablenk-Merkmals steht auf mindestens zwei Karten,
  /// und kein anderes Merkmal lässt eine Karte allein anders sein.
  final bool ablenkungMindestensZwei;

  /// (3) Der Unterschied im Ziel-Merkmal ist ohne Farbe sichtbar (Graustufen-
  /// Probe), und Richtung und Anzahl stehen nur auf Bildern, bei denen man
  /// sie sieht.
  final bool sichtbarOhneFarbe;

  /// (4) Oberbegriff: das Spielzeug ist das einzige Nicht-Tier, alle Tiere
  /// sind verschieden.
  final bool oberbegriffRein;

  static const alle = WpnRegeln();
}

// ===========================================================================
// 5. Aufgabe
// ===========================================================================

/// Eine Aufgabe: Karten in Anzeige-Reihenfolge, genau eine passt nicht.
class WpnAufgabe {
  const WpnAufgabe({
    required this.karten,
    required this.zielIndex,
    required this.ziel,
    required this.ablenkung,
    required this.gemeinsam,
    required this.abweichend,
  });

  final List<WpnKarte> karten;

  /// Die Karte, die nicht passt (die richtige Antwort).
  final int zielIndex;

  /// Das Merkmal, in dem sie sich unterscheidet.
  final WpnMerkmal ziel;

  /// Die anderen Merkmale, die wechseln (R4: 1, R6: 2, sonst leer).
  final List<WpnMerkmal> ablenkung;

  /// Gemeinsamer Wert aller anderen Karten im Ziel-Merkmal (Bild, Richtung,
  /// Anzahl, Größe; beim Oberbegriff die Gruppe) und der andere Wert.
  final Object gemeinsam;
  final Object abweichend;

  WpnKarte get zielKarte => karten[zielIndex];
  bool istRichtig(int i) => i == zielIndex;
}

/// Zählung für „Findet der Generator zuverlässig Aufgaben?“ (Test).
class WpnStatistik {
  int aufgaben = 0;

  /// Versuche insgesamt, davon verworfene (Regel verletzt oder nichts
  /// Passendes zu ziehen → von vorn mit neuem Ziel-Merkmal).
  int versuche = 0;
  int verworfen = 0;
  int meisteVersuche = 0;

  /// Aufgaben, für die nach allen Versuchen nichts Gültiges gefunden wurde.
  int keineGefunden = 0;

  /// Ziel-Merkmale der gelieferten Aufgaben.
  final ziele = {for (final m in WpnMerkmal.values) m: 0};
}

/// Nach [wpnMaxVersuche] Versuchen fand der Generator keine Aufgabe, die alle
/// Regeln einhält. Die Regeln werden dann nie gelockert.
class WpnGeneratorFehler extends StateError {
  WpnGeneratorFehler(super.message);
}

const wpnMaxVersuche = 400;

// ===========================================================================
// 6. Prüfen (unabhängig vom Generator benutzbar)
// ===========================================================================

/// Karten, die in [m] allein anders sind: alle anderen haben denselben Wert,
/// diese Karte einen anderen. Leer, wenn es das nicht gibt.
List<int> wpnAlleinAnders(List<WpnKarte> karten, WpnMerkmal m) {
  final n = karten.length;
  if (n < 3) return const [];
  final zaehler = <Object, int>{};
  for (final k in karten) {
    zaehler.update(k.wert(m), (c) => c + 1, ifAbsent: () => 1);
  }
  if (zaehler.length != 2) return const [];
  return [
    for (var i = 0; i < n; i++)
      if (zaehler[karten[i].wert(m)] == 1 &&
          n - 1 == zaehler.values.reduce(max))
        i,
  ];
}

/// Alle Regeln aus 10.4 an einer fertigen Aufgabe prüfen. Leere Liste =
/// gültig. Der Test benutzt außerdem einen eigenen Löser.
List<String> wpnAufgabeProbleme(
  WpnAufgabe a, {
  WpnRegeln regeln = WpnRegeln.alle,
}) {
  final fehler = <String>[];
  final karten = a.karten;
  final n = karten.length;
  if (a.zielIndex < 0 || a.zielIndex >= n) {
    return ['Zielkarte fehlt'];
  }

  // (1) Im Ziel-Merkmal alle bis auf eine gleich.
  if (regeln.zielEinheitlich) {
    final lone = wpnAlleinAnders(karten, a.ziel);
    if (!lone.contains(a.zielIndex) || lone.length != 1) {
      fehler.add('Ziel-Merkmal ${a.ziel.name}: nicht alle bis auf eine gleich');
    }
  }

  // (2) Ablenkung: Werte auf mindestens 2 Karten; keine andere Karte allein
  // anders, in keinem Merkmal.
  if (regeln.ablenkungMindestensZwei) {
    for (final m in a.ablenkung) {
      final zaehler = <Object, int>{};
      for (final k in karten) {
        zaehler.update(k.wert(m), (c) => c + 1, ifAbsent: () => 1);
      }
      if (zaehler.length < 2) {
        fehler.add('Ablenk-Merkmal ${m.name} wechselt nicht');
      }
      for (final e in zaehler.entries) {
        if (e.value < 2) {
          fehler.add('Ablenk-Merkmal ${m.name}: Wert ${e.key} nur einmal');
        }
      }
    }
    for (final m in WpnMerkmal.values) {
      for (final i in wpnAlleinAnders(karten, m)) {
        if (i != a.zielIndex) {
          fehler.add('Karte $i ist in ${m.name} allein anders');
        }
      }
    }
    final wechselnd = <WpnMerkmal>{a.ziel, ...a.ablenkung};
    for (final m in [
      WpnMerkmal.art,
      WpnMerkmal.richtung,
      WpnMerkmal.anzahl,
      WpnMerkmal.groesse,
    ]) {
      // Beim Oberbegriff wechselt die Art von selbst (fünf Tiere, ein Spielzeug).
      if (wechselnd.contains(m) ||
          (m == WpnMerkmal.art && a.ziel == WpnMerkmal.oberbegriff)) {
        continue;
      }
      final werte = {for (final k in karten) k.wert(m)};
      if (werte.length > 1) {
        fehler.add('${m.name} wechselt, ist aber nicht angesagt');
      }
    }
  }

  // (3) Ohne Farbe sichtbar.
  if (regeln.sichtbarOhneFarbe) {
    for (final k in karten) {
      if (k.richtung == WpnRichtung.gespiegelt && !k.bild.richtungBild) {
        fehler.add('${k.bild.name} gespiegelt ist kein Richtung-Bild');
      }
      if (k.anzahl > 1 && !k.bild.anzahlBild) {
        fehler.add('${k.bild.name} ×${k.anzahl} ist kein Anzahl-Bild');
      }
    }
    final z = karten[a.zielIndex];
    for (var i = 0; i < n; i++) {
      if (i == a.zielIndex || karten[i].wert(a.ziel) == z.wert(a.ziel)) {
        continue;
      }
      final d = wpnKartenUnterschied(z, karten[i], grau: true);
      if (d < wpnMindestUnterschied) {
        fehler.add(
          'Zielkarte unterscheidet sich ohne Farbe nur in $d Pixeln '
          'von Karte $i',
        );
      }
    }
  }

  // Immer: Bilder passen in die Karte, nie Teddy oder Roboter (gibt es im
  // Modell nicht), Kartenzahl gleich.
  for (final k in karten) {
    if (!wpnPasstInKarte(k)) {
      fehler.add('${k.bild.name} passt nicht in die Karte');
    }
  }

  // (4) Oberbegriff.
  if (regeln.oberbegriffRein && a.ziel == WpnMerkmal.oberbegriff) {
    final nichtTiere = [
      for (final k in karten)
        if (k.bild.gruppe != WpnGruppe.tiere) k,
    ];
    if (nichtTiere.length != 1 ||
        nichtTiere.single.bild.gruppe != WpnGruppe.spielsachen) {
      fehler.add('Oberbegriff: das Spielzeug ist nicht das einzige Nicht-Tier');
    }
    final tiere = [
      for (final k in karten)
        if (k.bild.gruppe == WpnGruppe.tiere) k.bild,
    ];
    if (tiere.toSet().length != tiere.length) {
      fehler.add('Oberbegriff: zwei Tiere gleicher Art');
    }
  }
  return fehler;
}

// ===========================================================================
// 7. Generator
// ===========================================================================

T _zieheAus<T>(List<T> l, Random rng) => l[rng.nextInt(l.length)];

/// Zerlegt [n] in [k] Teile, jeder mindestens [mind].
List<int> _zerlege(int n, int k, int mind, Random rng) {
  final teile = List.filled(k, mind);
  for (var rest = n - k * mind; rest > 0; rest--) {
    teile[rng.nextInt(k)]++;
  }
  return teile;
}

/// Verteilt Werte aus [wertebereich] auf [n] Karten: mindestens 2 (bei
/// [mindestensZwei], sonst 1) verschiedene Werte, jeder benutzte Wert auf
/// mindestens zwei Karten. [erlaubt] sagt, ob Karte i den Wert tragen darf.
/// null, wenn nach vielen Versuchen nichts passt.
List<T>? _verteile<T>(
  int n,
  List<T> wertebereich,
  bool Function(int karte, T wert) erlaubt,
  Random rng, {
  required bool mindestensZwei,
}) {
  for (var versuch = 0; versuch < 300; versuch++) {
    final maxK = mindestensZwei ? min(wertebereich.length, n ~/ 2) : 2;
    final k = 2 + (maxK > 2 ? rng.nextInt(maxK - 1) : 0);
    if (wertebereich.length < k) return null;
    final werte = ([...wertebereich]..shuffle(rng)).take(k).toList();
    final teile = mindestensZwei
        ? _zerlege(n, k, 2, rng)
        : _zerlege(n, k, 1, rng);
    final liste = <T>[];
    for (var i = 0; i < k; i++) {
      liste.addAll(List.filled(teile[i], werte[i]));
    }
    liste.shuffle(rng);
    var ok = true;
    for (var i = 0; i < n && ok; i++) {
      ok = erlaubt(i, liste[i]);
    }
    if (ok) return liste;
  }
  return null;
}

/// Erzeugt eine Aufgabe für [rang]. [ziel] (optional) erzwingt das
/// Ziel-Merkmal (muss im Rang erlaubt sein). [benutzt] sind Bilder, die in
/// früheren Aufgaben des Rätsels die „gemeinsame“ Art waren (nicht noch
/// einmal). Reihenfolge: Ziel-Merkmal, Ablenk-Merkmale, gemeinsamer Wert,
/// der andere Wert, Werte der Ablenk-Merkmale, zuletzt Karten mischen
/// (die Zielkarte steht an einer zufälligen Stelle). Findet sich nach
/// [wpnMaxVersuche] Versuchen nichts, wirft sie [WpnGeneratorFehler].
WpnAufgabe wpnAufgabe(
  int rang,
  Random rng, {
  WpnMerkmal? ziel,
  Set<WpnBild> benutzt = const {},
  WpnRegeln regeln = WpnRegeln.alle,
  WpnStatistik? statistik,
}) {
  final cfg = wpnRaenge[rang.clamp(0, wpnRaenge.length - 1)];
  statistik?.aufgaben++;
  for (var v = 0; v < wpnMaxVersuche; v++) {
    statistik?.versuche++;
    if (statistik != null && v + 1 > statistik.meisteVersuche) {
      statistik.meisteVersuche = v + 1;
    }
    final a = _versuch(cfg, ziel, benutzt, rng, regeln);
    if (a == null || wpnAufgabeProbleme(a, regeln: regeln).isNotEmpty) {
      statistik?.verworfen++;
      continue;
    }
    statistik?.ziele.update(a.ziel, (c) => c + 1);
    return a;
  }
  statistik?.keineGefunden++;
  throw WpnGeneratorFehler(
    'Was passt nicht? R${wpnRaenge.indexOf(cfg)}: nach $wpnMaxVersuche '
    'Versuchen keine regelgerechte Aufgabe',
  );
}

/// Bild, das auf der Mehrheit der Karten steht (für [benutzt]); null, wenn
/// es keines gibt.
WpnBild? wpnKernBild(WpnAufgabe a) {
  if (a.ziel == WpnMerkmal.oberbegriff ||
      a.ablenkung.contains(WpnMerkmal.art)) {
    return null;
  }
  return a.gemeinsam is WpnBild
      ? a.gemeinsam as WpnBild
      : a.karten[(a.zielIndex + 1) % a.karten.length].bild;
}

WpnAufgabe? _versuch(
  WpnRang cfg,
  WpnMerkmal? erzwungen,
  Set<WpnBild> benutzt,
  Random rng,
  WpnRegeln regeln,
) {
  final n = cfg.karten;
  final sicht = regeln.sichtbarOhneFarbe;

  // 1. Ziel-Merkmal.
  final WpnMerkmal z = erzwungen ?? cfg.ziele[rng.nextInt(cfg.ziele.length)];

  // 2. Ablenk-Merkmale (Oberbegriff folgt aus dem Bild und wechselt nie als
  // Ablenkung; ist Art das Ziel, kann Art nicht auch Ablenkung sein).
  final kandidaten = [
    for (final m in [
      WpnMerkmal.art,
      WpnMerkmal.richtung,
      WpnMerkmal.anzahl,
      WpnMerkmal.groesse,
    ])
      if (m != z && !(z == WpnMerkmal.oberbegriff && m == WpnMerkmal.art)) m,
  ]..shuffle(rng);
  final ablenkung = kandidaten.take(cfg.ablenkung).toList();
  final artWechselt = ablenkung.contains(WpnMerkmal.art);

  // 3. Gemeinsamer Wert und der andere Wert im Ziel-Merkmal; dabei die Bilder.
  final zielIdx = rng.nextInt(n);
  final bilder = List<WpnBild?>.filled(n, null);
  var richtung = List.filled(n, WpnRichtung.normal);
  var anzahl = List.filled(n, 1);
  var groesse = List.filled(n, WpnGroesse.gross);
  Object gemeinsam, abweichend;

  // Bilder, die das Ziel-Merkmal selbst verlangt.
  bool bildTauglich(WpnBild b) {
    if (!sicht) return true;
    if (z == WpnMerkmal.richtung && !b.richtungBild) return false;
    if (z == WpnMerkmal.anzahl && !b.anzahlBild) return false;
    return true;
  }

  final frei = [
    for (final b in WpnBild.values)
      if (bildTauglich(b)) b,
  ];

  switch (z) {
    case WpnMerkmal.art:
      // Gemeinsame Art und andere Art. Wechselt Richtung oder Anzahl, muss die
      // gemeinsame Art das auch zeigen können (sonst gäbe es keine zwei
      // Karten mit dem zweiten Wert).
      final artPool = [
        for (final b in frei)
          if (!benutzt.contains(b) &&
              (!sicht ||
                  !ablenkung.contains(WpnMerkmal.richtung) ||
                  b.richtungBild) &&
              (!sicht ||
                  !ablenkung.contains(WpnMerkmal.anzahl) ||
                  b.anzahlBild))
            b,
      ];
      if (artPool.isEmpty) return null;
      final c = _zieheAus(artPool, rng);
      final andere = [
        for (final b in frei)
          if (b != c &&
              (cfg.gleicheGruppe ? b.gruppe == c.gruppe : b.gruppe != c.gruppe))
            b,
      ];
      if (andere.isEmpty) return null;
      final o = _zieheAus(andere, rng);
      for (var i = 0; i < n; i++) {
        bilder[i] = i == zielIdx ? o : c;
      }
      if (!regeln.zielEinheitlich) {
        bilder[(zielIdx + 1 + rng.nextInt(n - 1)) % n] = o;
      }
      gemeinsam = c;
      abweichend = o;
    case WpnMerkmal.oberbegriff:
      // Fünf Tiere verschiedener Art und ein Spielzeug (ux-spec 10.4).
      final tiere = WpnBild.derGruppe(WpnGruppe.tiere);
      final spiel = WpnBild.derGruppe(WpnGruppe.spielsachen);
      final gezogen = regeln.oberbegriffRein
          ? ([...tiere]..shuffle(rng)).take(n - 1).toList()
          : [for (var i = 0; i < n - 1; i++) _zieheAus(tiere, rng)];
      final s = _zieheAus(spiel, rng);
      var t = 0;
      for (var i = 0; i < n; i++) {
        bilder[i] = i == zielIdx ? s : gezogen[t++];
      }
      if (!regeln.zielEinheitlich) {
        // Gegenversuch Regel 1: ein zweites, anderes Spielzeug.
        final zweites = [
          for (final x in spiel)
            if (x != s) x,
        ];
        bilder[(zielIdx + 1) % n] = _zieheAus(zweites, rng);
      }
      gemeinsam = WpnGruppe.tiere;
      abweichend = WpnGruppe.spielsachen;
    case WpnMerkmal.richtung:
      final c = _zieheAus(WpnRichtung.values, rng);
      final o = c == WpnRichtung.normal
          ? WpnRichtung.gespiegelt
          : WpnRichtung.normal;
      richtung = List.filled(n, c);
      richtung[zielIdx] = o;
      if (!regeln.zielEinheitlich) {
        richtung[(zielIdx + 1 + rng.nextInt(n - 1)) % n] = o;
      }
      gemeinsam = c;
      abweichend = o;
    case WpnMerkmal.anzahl:
      final c = _zieheAus(cfg.anzahlWerte, rng);
      final o = _zieheAus([
        for (final w in cfg.anzahlWerte)
          if (w != c) w,
      ], rng);
      anzahl = List.filled(n, c);
      anzahl[zielIdx] = o;
      if (!regeln.zielEinheitlich) {
        anzahl[(zielIdx + 1 + rng.nextInt(n - 1)) % n] = o;
      }
      gemeinsam = c;
      abweichend = o;
    case WpnMerkmal.groesse:
      final c = _zieheAus(WpnGroesse.values, rng);
      final o = c == WpnGroesse.gross ? WpnGroesse.klein : WpnGroesse.gross;
      groesse = List.filled(n, c);
      groesse[zielIdx] = o;
      if (!regeln.zielEinheitlich) {
        groesse[(zielIdx + 1 + rng.nextInt(n - 1)) % n] = o;
      }
      gemeinsam = c;
      abweichend = o;
  }

  // Bilder, wenn die Art nicht selbst das Ziel ist.
  if (bilder[0] == null) {
    final pool = [
      for (final b in frei)
        if (!benutzt.contains(b)) b,
    ];
    if (artWechselt) {
      // Art wechselt: 2 (bei 6 Karten auch 3) Bilder, jedes auf mindestens
      // zwei Karten.
      final liste = _verteile<WpnBild>(
        n,
        pool,
        (_, _) => true,
        rng,
        mindestensZwei: regeln.ablenkungMindestensZwei,
      );
      if (liste == null) return null;
      for (var i = 0; i < n; i++) {
        bilder[i] = liste[i];
      }
    } else {
      if (pool.isEmpty) return null;
      final c = _zieheAus(pool, rng);
      for (var i = 0; i < n; i++) {
        bilder[i] = c;
      }
    }
  }
  final b = [for (final x in bilder) x!];

  // 4. Werte der Ablenk-Merkmale. Richtung und Anzahl nur dort, wo man sie auf
  // dem Bild sieht; die anderen Karten behalten den Normalwert.
  for (final m in ablenkung) {
    switch (m) {
      case WpnMerkmal.richtung:
        final l = _verteile<WpnRichtung>(
          n,
          WpnRichtung.values,
          (i, w) => w == WpnRichtung.normal || !sicht || b[i].richtungBild,
          rng,
          mindestensZwei: regeln.ablenkungMindestensZwei,
        );
        if (l == null) return null;
        richtung = l;
      case WpnMerkmal.anzahl:
        final l = _verteile<int>(
          n,
          const [1, 2, 3],
          (i, w) => w == 1 || !sicht || b[i].anzahlBild,
          rng,
          mindestensZwei: regeln.ablenkungMindestensZwei,
        );
        if (l == null) return null;
        anzahl = l;
      case WpnMerkmal.groesse:
        final l = _verteile<WpnGroesse>(
          n,
          WpnGroesse.values,
          (_, _) => true,
          rng,
          mindestensZwei: regeln.ablenkungMindestensZwei,
        );
        if (l == null) return null;
        groesse = l;
      case WpnMerkmal.art:
      case WpnMerkmal.oberbegriff:
        break; // oben bei den Bildern erledigt
    }
  }

  return WpnAufgabe(
    karten: List.unmodifiable([
      for (var i = 0; i < n; i++)
        WpnKarte(
          b[i],
          richtung: richtung[i],
          anzahl: anzahl[i],
          groesse: groesse[i],
        ),
    ]),
    zielIndex: zielIdx,
    ziel: z,
    ablenkung: List.unmodifiable(ablenkung),
    gemeinsam: gemeinsam,
    abweichend: abweichend,
  );
}

// ===========================================================================
// 8. Spielzustand (ux-spec 10.4, Regel 6 im Nachtrag 4)
// ===========================================================================

/// Zustand einer Karte in der laufenden Aufgabe.
enum WpnKartenZustand {
  /// Antippbar.
  offen,

  /// Falsch getippt: liegt weg, nicht mehr antippbar.
  weggelegt,

  /// Richtig (Goldrahmen, Häkchen), nicht mehr antippbar.
  richtig,
}

/// Ergebnis eines Tipps auf eine Karte.
enum WpnTipp {
  /// Richtige Karte: die Aufgabe ist gelöst.
  richtig,

  /// Falsche Karte: zählt als Fehler, die Karte wird weggelegt.
  falsch,

  /// Nichts passiert (Karte schon getippt, Aufgabe oder Rätsel schon gelöst,
  /// Nummer außerhalb).
  nichts,
}

/// Was passt nicht?: 3 Aufgaben je Rätsel, je Aufgabe 4 bis 6 Karten. Tipp
/// auf eine Karte, bis die richtige gefunden ist.
///
/// Ablauf für die Oberfläche: [tippe] → bei [WpnTipp.richtig] nicken die
/// anderen Karten, nach 800 ms ruft sie [weiter]. Nach der dritten Aufgabe
/// ist [solved] wahr.
class WasPasstNichtPuzzle extends Puzzle {
  WasPasstNichtPuzzle._(this.rang, this.aufgaben);

  /// Drei Aufgaben für [rang] (0 bis 6). Gleicher Zufallsstart → gleiches
  /// Rätsel. Die Ziel-Merkmale der drei Aufgaben sind möglichst verschieden,
  /// die gemeinsame Art kommt nicht zweimal vor. Wirft
  /// [WpnGeneratorFehler], wenn keine regelgerechte Aufgabe zu finden ist.
  factory WasPasstNichtPuzzle.generate(
    int rang,
    Random rng, {
    WpnRegeln regeln = WpnRegeln.alle,
    WpnStatistik? statistik,
  }) {
    final r = rang.clamp(0, wpnRaenge.length - 1);
    final cfg = wpnRaenge[r];
    final benutzt = <WpnBild>{};
    final gesehen = <WpnMerkmal>{};
    final aufgaben = <WpnAufgabe>[];
    for (var i = 0; i < wpnAufgabenJeRaetsel; i++) {
      final neu = [
        for (final m in cfg.ziele)
          if (!gesehen.contains(m)) m,
      ];
      final a = wpnAufgabe(
        r,
        rng,
        ziel: _zieheAus(neu.isEmpty ? cfg.ziele : neu, rng),
        benutzt: benutzt,
        regeln: regeln,
        statistik: statistik,
      );
      gesehen.add(a.ziel);
      final kern = wpnKernBild(a);
      if (kern != null) benutzt.add(kern);
      aufgaben.add(a);
    }
    return WasPasstNichtPuzzle._(r, List.unmodifiable(aufgaben));
  }

  @override
  MinigameType get type => MinigameType.wasPasstNicht;
  @override
  final int rang;

  /// Alle drei Aufgaben (steht beim Erzeugen fest).
  final List<WpnAufgabe> aufgaben;

  int _nr = 0;
  int _fortschritt = 0;
  int _fehler = 0;
  int _fehlerInAufgabe = 0;
  bool _aufgabeGeloest = false;
  final Set<int> _weggelegt = {};
  int? _richtig;

  /// Nummer der laufenden Aufgabe, 0 bis 2. Bleibt auf der gelösten Aufgabe
  /// stehen, bis [weiter] gerufen wird.
  int get aufgabeNr => _nr;

  /// Die laufende Aufgabe.
  WpnAufgabe get aufgabe => aufgaben[_nr];

  /// Gelöste Aufgaben, 0 bis 3 (für die Fortschrittsanzeige).
  int get fortschritt => _fortschritt;

  /// Ist die laufende Aufgabe gelöst (richtige Karte getippt oder per Hilfe
  /// gezeigt)? Dann bleibt sie so lesbar, bis [weiter] kommt.
  bool get aufgabeGeloest => _aufgabeGeloest;

  /// Falsche Tipps in der laufenden Aufgabe.
  int get fehlerInAufgabe => _fehlerInAufgabe;

  /// Falsche Tipps über alle 3 Aufgaben (Fehler für den Rang, 10.5).
  @override
  int get mistakes => _fehler;

  /// Alle drei Aufgaben gelöst, oder per Hilfe.
  @override
  bool get solved => _fortschritt >= wpnAufgabenJeRaetsel;

  WpnKartenZustand karte(int i) => _richtig == i
      ? WpnKartenZustand.richtig
      : _weggelegt.contains(i)
      ? WpnKartenZustand.weggelegt
      : WpnKartenZustand.offen;

  /// Darf die Karte [i] jetzt getippt werden?
  bool kannTippen(int i) =>
      !solved &&
      !_aufgabeGeloest &&
      i >= 0 &&
      i < aufgabe.karten.length &&
      karte(i) == WpnKartenZustand.offen;

  /// Tipp auf Karte [i] der laufenden Aufgabe.
  WpnTipp tippe(int i) {
    if (!kannTippen(i)) return WpnTipp.nichts;
    if (!aufgabe.istRichtig(i)) {
      _weggelegt.add(i);
      _fehler++;
      _fehlerInAufgabe++;
      return WpnTipp.falsch;
    }
    _richtig = i;
    _aufgabeGeloest = true;
    _fortschritt++;
    return WpnTipp.richtig;
  }

  /// Nach der gelösten Aufgabe zur nächsten. false, wenn es nichts zu tun
  /// gibt (Aufgabe nicht gelöst oder Rätsel fertig).
  bool weiter() {
    if (!_aufgabeGeloest || solved) return false;
    _nr++;
    _aufgabeGeloest = false;
    _fehlerInAufgabe = 0;
    _weggelegt.clear();
    _richtig = null;
    return true;
  }

  /// Hilfe (D15, Regel 6 im Nachtrag 4): löst das GANZE Rätsel. Die laufende
  /// Aufgabe zeigt die richtige Karte und bleibt als gelöst stehen, die
  /// übrigen Aufgaben entfallen ([fortschritt] = 3). Falsche Karten bleiben
  /// weggelegt; es zählt kein Fehler dazu (den „1 Fehler“ der Hilfe zählt
  /// `fehlerFuerRang`).
  @override
  bool stelleLoesungHer() {
    if (solved) return false;
    _richtig = aufgabe.zielIndex;
    _aufgabeGeloest = true;
    _fortschritt = wpnAufgabenJeRaetsel;
    return true;
  }
}
