import 'dart:math';

import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/item_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/world_sprites.dart';

/// Sternbild (ux-spec 10.3, Rang-Tabelle 10.5, D28 Nachtrag 4).
///
/// Nur Logik als reines Dart: 12 Vorlagen, Rang-Tabelle, Generator, Regeln,
/// Spielzustand. Die Oberfläche (Himmel, Sterne, Schilder, Linien, Bild)
/// kommt in Schritt 4. Alle Maße sind Bühnen-Pixel (Bühne 128 × 266).
///
/// Aufbau: Ein Stück Nachthimmel mit schlafenden Sternen. Jeder Stern trägt
/// ein Schild (Würfelpunkte oder Zahl). Das Kind tippt die Sterne in der
/// Reihenfolge des Schilder-Zahlenwerts an; ist der letzte verbunden, erscheint
/// das Bild.

// ===========================================================================
// 1. Maße des Himmels (ux-spec 10.3)
// ===========================================================================

/// Der Himmel (Fläche samt Holzrahmen), Bühnen-Pixel.
const sternbildHimmelLinks = 12;
const sternbildHimmelOben = 56;
const sternbildHimmelRechts = 116;
const sternbildHimmelUnten = 214;

/// Mitte des Himmels. Auf ihr liegt die Mitte der Punkt-Umrandung einer
/// Vorlage; von dort aus gilt die Verschiebung.
const sternbildMitteX = 64;
const sternbildMitteY = 135;

/// Der Stern (`starAsleep`/`starAwake`) ist 12 × 12.
const sternbildSternGroesse = 12;

/// Trefferfläche: Stern plus Schild, 22 breit, 26 hoch. Sie reicht 6 px über
/// und 20 px unter die Sternmitte (Stern 6 + Abstand 2 + Schild 12).
const sternbildTrefferBreite = 22;
const sternbildTrefferHoehe = 26;
const _trefferOben = 6;
const _trefferUnten = 20;

/// Mindestabstand der Sternmitten und Mindestabstand der Mitte zum Rand.
const sternbildMindestAbstand = 24;
const sternbildMindestRand = 10;

/// Verschiebung der Vorlage um höchstens so viele Pixel (je Achse).
const sternbildMaxVerschiebung = 6;

/// Abstand zwischen Stern und Schild.
const sternbildSchildAbstand = 2;

/// Das Lösungsbild steht frei im Umriss: Jedes seiner Pixel liegt mindestens
/// so weit (Bühnen-Pixel) von der Mitte jeder Verbindungslinie entfernt. Die
/// Linie ist 2 px breit und wird auf ganze Pixel gerundet gezeichnet: Zwischen
/// Linienrand und Bild bleibt mindestens 1 px Himmel (der Test misst ab der
/// Linienmitte). Gemessen sind es bei allen 12 Vorlagen mindestens 3,62 px
/// ab der Linienmitte (Drachen), also gezeichnet 2 px Himmel.
const sternbildBildMindestabstand = 3;

/// Das Lösungsbild stößt auch an keinen Stern: Zwischen jedem seiner Pixel
/// und der Sternfläche (12 × 12) liegen mindestens so viele Bühnen-Pixel.
const sternbildBildSternAbstand = 2;

/// Die Himmelsfläche ohne Holzrahmen (2 px). Schilder müssen ganz hier
/// liegen (strenger gelesen als „im Himmel“, damit sie nie den Rahmen
/// berühren; siehe Annahmen im Bericht).
const _flaecheLinks = sternbildHimmelLinks + 2;
const _flaecheOben = sternbildHimmelOben + 2;
const _flaecheRechts = sternbildHimmelRechts - 2;
const _flaecheUnten = sternbildHimmelUnten - 2;

/// Ein Rechteck in Bühnen-Pixeln (Hilfe für Treffer- und Schildflächen).
class SternRechteck {
  const SternRechteck(this.links, this.oben, this.rechts, this.unten);

  final double links;
  final double oben;
  final double rechts;
  final double unten;

  /// Überlappen sich beide Flächen (nur Berühren zählt nicht)?
  bool ueberlappt(SternRechteck o) =>
      links < o.rechts && o.links < rechts && oben < o.unten && o.oben < unten;

  bool enthaelt(double x, double y) =>
      x >= links && x <= rechts && y >= oben && y <= unten;

  /// Liegt dieses Rechteck ganz in [aussen]?
  bool liegtIn(SternRechteck aussen) =>
      links >= aussen.links &&
      rechts <= aussen.rechts &&
      oben >= aussen.oben &&
      unten <= aussen.unten;

  /// Trifft die Strecke (x0,y0)–(x1,y1) das Rechteck (Berühren zählt)?
  bool schneidetStrecke(double x0, double y0, double x1, double y1) {
    var t0 = 0.0;
    var t1 = 1.0;
    final dx = x1 - x0;
    final dy = y1 - y0;
    final p = [-dx, dx, -dy, dy];
    final q = [x0 - links, rechts - x0, y0 - oben, unten - y0];
    for (var i = 0; i < 4; i++) {
      if (p[i] == 0) {
        if (q[i] < 0) return false;
      } else {
        final t = q[i] / p[i];
        if (p[i] < 0) {
          if (t > t1) return false;
          if (t > t0) t0 = t;
        } else {
          if (t < t0) return false;
          if (t < t1) t1 = t;
        }
      }
    }
    return t0 <= t1;
  }

  @override
  String toString() => '[$links,$oben–$rechts,$unten]';
}

const _himmelFlaeche = SternRechteck(
  _flaecheLinks + 0.0,
  _flaecheOben + 0.0,
  _flaecheRechts + 0.0,
  _flaecheUnten + 0.0,
);

// ===========================================================================
// 2. Bilder und die 12 Vorlagen
// ===========================================================================

/// Das Lösungsbild: vorhandenes Sprite, ganzzahlig vergrößert (10.3
/// „Gewinnen“). [SternbildBild.faktor] ist der Standard (4 oder 5); wie groß
/// das Bild in einer Vorlage steht, sagt [SternbildVorlage.bildFaktor] (2 bis
/// 5, damit es frei im Umriss steht). Schaf und „Schaf groß“ zeigen dasselbe
/// Bild.
enum SternbildBild {
  kreisel('Kreisel', 5),
  drachen('Drachen', 4),
  fisch('Fisch', 5),
  haus('Haus', 5),
  partyhut('Partyhut', 4),
  mond('Mond', 4),
  pilz('Pilz', 4),
  ente('Ente', 5),
  schaf('Schaf', 4),
  sternKumpel('Stern-Kumpel', 5),
  hase('Hase', 5);

  const SternbildBild(this.label, this.faktor);

  /// Name des Bildes („Ein Schaf!“ nach dem Lösen, TalkBack).
  final String label;

  /// Standard-Vergrößerung (4 oder 5), wenn die Vorlage keinen eigenen
  /// [SternbildVorlage.bildFaktor] setzt.
  final int faktor;

  /// Das Sprite in 1-facher Größe.
  PixelSprite get sprite => switch (this) {
    kreisel => topA,
    drachen => itemSprites('drachen')!.gross,
    fisch => fischSprite,
    haus => houseSprites[0],
    partyhut => itemSprites('partyhut')!.gross,
    mond => symbolSprites[0],
    pilz => mushSprite,
    ente => duckSprite,
    schaf => sheepSprite,
    sternKumpel => starBuddyA,
    hase => bunnySprite,
  };

  /// Größe bei der Standard-Vergrößerung [faktor] (nicht unbedingt die in der
  /// Vorlage; die steht in `SternbildAufgabe.bildBreite`).
  int get breiteBeiFaktor => sprite.width * faktor;
  int get hoeheBeiFaktor => sprite.height * faktor;
}

/// Eine der 12 Vorlagen (10.3 „Bilder“): Punkte in Bühnen-Pixeln relativ zur
/// Himmelsmitte (64, 135), in Zeichenreihenfolge. Die Mitte der
/// Punkt-Umrandung liegt auf der Himmelsmitte, damit von dort aus die
/// Verschiebung um ±6 px gilt. [geschlossen]: nach dem letzten Stern läuft
/// die Linie zum ersten zurück (offene Bilder wie der Mond nicht).
enum SternbildVorlage {
  // Raute wie im freigegebenen Mockup: die breiteste Stelle des Kreisels
  // liegt auf der breitesten Stelle des Umrisses (S1).
  kreisel(SternbildBild.kreisel, true, [(0, -44), (32, 0), (0, 44), (-32, 0)]),
  drachen(
    SternbildBild.drachen,
    true,
    [(6, -50), (32, -10), (-6, 30), (-28, -14)],
    bildFaktor: 3,
    bildVersatz: (-2, 0),
  ),
  fisch(SternbildBild.fisch, true, [
    (-36, -20),
    (4, -26),
    (36, 2),
    (-6, 26),
  ], bildFaktor: 4),
  haus(SternbildBild.haus, true, [
    (0, -40),
    (32, -8),
    (32, 32),
    (-32, 32),
    (-32, -8),
  ], bildFaktor: 4),
  partyhut(
    SternbildBild.partyhut,
    true,
    [(0, -52), (14, -14), (30, 26), (-30, 26), (-14, -14)],
    bildFaktor: 2,
    bildVersatz: (0, 12),
  ),
  mond(
    SternbildBild.mond,
    false,
    [(14, -54), (-10, -34), (-24, -8), (-24, 22), (-10, 46), (14, 50)],
    bildVersatz: (9, 0),
  ),
  pilz(SternbildBild.pilz, true, [
    (-34, -6),
    (-16, -34),
    (16, -34),
    (34, -6),
    (12, 38),
    (-12, 38),
  ], bildFaktor: 3),
  ente(
    SternbildBild.ente,
    true,
    [
      (16, -48),
      (36, -26),
      (28, 2),
      (14, 34),
      (-18, 38),
      (-36, 10),
      (-14, -8),
      (10, -22),
    ],
    bildFaktor: 3,
    bildVersatz: (3, 9),
  ),
  schaf(SternbildBild.schaf, true, [
    (-20, -38),
    (10, -40),
    (36, -18),
    (36, 10),
    (14, 34),
    (-14, 38),
    (-36, 16),
    (-36, -14),
  ]),
  schafGross(SternbildBild.schaf, true, [
    (-20, -52),
    (6, -52),
    (34, -34),
    (36, -4),
    (30, 26),
    (10, 50),
    (-18, 50),
    (-36, 26),
    (-36, -4),
    (-34, -32),
  ]),
  sternKumpel(SternbildBild.sternKumpel, true, [
    (0, -59),
    (12, -25),
    (36, -18),
    (19, 10),
    (22, 48),
    (0, 35),
    (-22, 48),
    (-19, 10),
    (-36, -18),
    (-12, -25),
  ], bildFaktor: 2),
  hase(
    SternbildBild.hase,
    true,
    [
      (-16, -58),
      (0, -34),
      (16, -58),
      (28, -26),
      (34, 10),
      (26, 44),
      (0, 52),
      (-26, 44),
      (-34, 10),
      (-28, -26),
    ],
    bildVersatz: (0, 2),
  );

  const SternbildVorlage(
    this.bild,
    this.geschlossen,
    this.punkte, {
    this.bildFaktor,
    this.bildVersatz = (0, 0),
  });

  final SternbildBild bild;
  final bool geschlossen;
  final List<(int, int)> punkte;

  /// Vergrößerung des Lösungsbildes in dieser Vorlage, wenn sie von der des
  /// Bildes abweicht (null: wie [SternbildBild.faktor]). Wo das Bild bei
  /// seinem Faktor eine Linie berührt hätte, zeigt die Vorlage es kleiner
  /// (Fisch und Haus 4-fach, Drachen, Ente und Pilz 3-fach, Partyhut und
  /// Stern-Kumpel 2-fach), damit es frei im Umriss steht
  /// ([sternbildBildMindestabstand], [sternbildBildSternAbstand]).
  final int? bildFaktor;

  /// Verschiebung des Bildes gegen die Mitte der Punkt-Umrandung (Pixel,
  /// ungespiegelte Lage; bei Spiegelung dreht sich das Vorzeichen von x).
  final (int, int) bildVersatz;

  int get sterne => punkte.length;
}

// ===========================================================================
// 3. Beschriftung und Rang-Tabelle
// ===========================================================================

/// Wie die Schilder beschriftet sind (10.3, 10.5).
enum SternbildRegel {
  /// Würfelpunkte 1 bis n (n ≤ 5), aufsteigend.
  wuerfel,

  /// Zahlen 1 bis n, aufsteigend.
  aufsteigend,

  /// 2, 4, 6, … (Zweierschritte), aufsteigend.
  zweierschritte,

  /// n … 1, rückwärts.
  rueckwaerts,

  /// Aufsteigend mit Lücken, Zahlen bis 20.
  luecken,
}

/// Eine Zeile der Rang-Tabelle 10.5.
class SternbildRang {
  const SternbildRang({
    required this.sterne,
    required this.regeln,
    required this.startRing,
    required this.vorlagen,
  });

  final int sterne;

  /// Eine dieser Beschriftungen kommt dran (R6: rückwärts oder mit Lücken).
  final List<SternbildRegel> regeln;

  /// R0–R4: der erste Stern trägt einen goldenen Ring, ab R5 nicht.
  final bool startRing;

  /// Vorlagen, aus denen der Generator wählt.
  final List<SternbildVorlage> vorlagen;
}

/// Höchste Zahl auf einem Schild bei „mit Lücken“ (10.5: Zahlen bis 20).
const sternbildLueckenMax = 20;

/// Tabelle 10.5, Index = Rang (R0 bis R6). Startwerte, am Kind nicht
/// gemessen (10.12). Zweierschritte: R5 hat 8 Sterne = 2, 4, …, 16
/// (Abweichung von „bis 12“, 10.10 Punkt 7).
const sternbildRaenge = <SternbildRang>[
  SternbildRang(
    sterne: 4,
    regeln: [SternbildRegel.wuerfel],
    startRing: true,
    vorlagen: [
      SternbildVorlage.kreisel,
      SternbildVorlage.drachen,
      SternbildVorlage.fisch,
    ],
  ), // R0
  SternbildRang(
    sterne: 5,
    regeln: [SternbildRegel.wuerfel],
    startRing: true,
    vorlagen: [SternbildVorlage.haus, SternbildVorlage.partyhut],
  ), // R1
  SternbildRang(
    sterne: 6,
    regeln: [SternbildRegel.aufsteigend],
    startRing: true,
    vorlagen: [SternbildVorlage.mond, SternbildVorlage.pilz],
  ), // R2
  SternbildRang(
    sterne: 8,
    regeln: [SternbildRegel.aufsteigend],
    startRing: true,
    vorlagen: [SternbildVorlage.ente, SternbildVorlage.schaf],
  ), // R3
  SternbildRang(
    sterne: 10,
    regeln: [SternbildRegel.aufsteigend],
    startRing: true,
    vorlagen: [
      SternbildVorlage.schafGross,
      SternbildVorlage.sternKumpel,
      SternbildVorlage.hase,
    ],
  ), // R4
  SternbildRang(
    sterne: 8,
    regeln: [SternbildRegel.zweierschritte],
    startRing: false,
    vorlagen: [SternbildVorlage.ente, SternbildVorlage.schaf],
  ), // R5
  SternbildRang(
    sterne: 10,
    regeln: [SternbildRegel.rueckwaerts, SternbildRegel.luecken],
    startRing: false,
    vorlagen: [
      SternbildVorlage.schafGross,
      SternbildVorlage.sternKumpel,
      SternbildVorlage.hase,
    ],
  ), // R6
];

/// Wie oft der Generator es höchstens versucht, bevor er aufgibt.
const sternbildMaxVersuche = 200;

/// Die Zahlen auf den Schildern für [n] Sterne nach [regel]. Bei
/// [SternbildRegel.luecken] ziehen die Zahlen aus 1 bis
/// [sternbildLueckenMax]: [n] verschiedene, aufsteigend, mit mindestens
/// einer Lücke.
List<int> sternbildBeschriftung(SternbildRegel regel, int n, Random rng) {
  switch (regel) {
    case SternbildRegel.wuerfel:
    case SternbildRegel.aufsteigend:
      return [for (var i = 1; i <= n; i++) i];
    case SternbildRegel.zweierschritte:
      return [for (var i = 1; i <= n; i++) 2 * i];
    case SternbildRegel.rueckwaerts:
      return [for (var i = n; i >= 1; i--) i];
    case SternbildRegel.luecken:
      for (;;) {
        final alle = List<int>.generate(sternbildLueckenMax, (i) => i + 1)
          ..shuffle(rng);
        final z = alle.take(n).toList()..sort();
        // Mindestens eine Lücke: nicht lauter aufeinanderfolgende Zahlen.
        if (z.last - z.first > n - 1) return z;
      }
  }
}

// ===========================================================================
// 4. Aufgabe
// ===========================================================================

/// Ein Stern auf der Bühne.
class SternPunkt {
  const SternPunkt(this.x, this.y);

  /// Mittelpunkt in Bühnen-Pixeln.
  final int x;
  final int y;

  @override
  bool operator ==(Object other) =>
      other is SternPunkt && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x,$y)';
}

/// Schild unter dem Stern: Würfelpunkte (R0–R1) oder Zahl.
enum SchildArt { wuerfel, zahl }

/// Eine Aufgabe: Vorlage, Lage im Himmel und Beschriftung. Die Lösung ist
/// die Reihenfolge der Sterne (Index 0, 1, 2, …); [beschriftungen] folgt
/// ihr nach der Zahlenregel.
class SternbildAufgabe {
  SternbildAufgabe({
    required this.vorlage,
    required this.gespiegelt,
    required this.dx,
    required this.dy,
    required this.regel,
    required List<int> beschriftungen,
    required this.startRing,
  }) : beschriftungen = List.unmodifiable(beschriftungen),
       sterne = List.unmodifiable([
         for (final (px, py) in vorlage.punkte)
           SternPunkt(
             sternbildMitteX + (gespiegelt ? -px : px) + dx,
             sternbildMitteY + py + dy,
           ),
       ]);

  final SternbildVorlage vorlage;

  /// Waagerecht gespiegelt (links ↔ rechts)?
  final bool gespiegelt;

  /// Verschiebung der Vorlage, −6 bis +6 je Achse.
  final int dx;
  final int dy;

  final SternbildRegel regel;

  /// Zahl auf dem Schild je Stern (Reihenfolge wie [sterne]).
  final List<int> beschriftungen;

  /// Trägt der erste Stern den goldenen Ring (R0–R4)?
  final bool startRing;

  /// Die Sterne in Zeichenreihenfolge (Mittelpunkte, Bühnen-Pixel).
  final List<SternPunkt> sterne;

  int get anzahl => sterne.length;
  SternbildBild get bild => vorlage.bild;

  /// Vergrößerung, Breite und Höhe des Lösungsbildes in dieser Vorlage.
  int get bildFaktor => vorlage.bildFaktor ?? bild.faktor;
  int get bildBreite => bild.sprite.width * bildFaktor;
  int get bildHoehe => bild.sprite.height * bildFaktor;
  bool get geschlossen => vorlage.geschlossen;

  SchildArt get schildArt =>
      regel == SternbildRegel.wuerfel ? SchildArt.wuerfel : SchildArt.zahl;

  /// Die Trefferfläche von Stern [i] (Stern plus Schild, 22 × 26).
  SternRechteck trefferFlaeche(int i) {
    final s = sterne[i];
    return SternRechteck(
      s.x - sternbildTrefferBreite / 2,
      (s.y - _trefferOben).toDouble(),
      s.x + sternbildTrefferBreite / 2,
      (s.y + _trefferUnten).toDouble(),
    );
  }

  /// Die Fläche des Sterns selbst (12 × 12).
  SternRechteck sternFlaeche(int i) {
    final s = sterne[i];
    const h = sternbildSternGroesse / 2;
    return SternRechteck(s.x - h, s.y - h, s.x + h, s.y + h);
  }

  /// Das Schild unter Stern [i]: Würfel 12 × 12, Zahl 9 × 9 (einstellig) oder
  /// 13 × 9 (zweistellig); 2 px unter dem Stern, mittig.
  SternRechteck schildFlaeche(int i) {
    final s = sterne[i];
    final oben = (s.y + sternbildSternGroesse ~/ 2 + sternbildSchildAbstand)
        .toDouble();
    if (schildArt == SchildArt.wuerfel) {
      return SternRechteck(s.x - 6.0, oben, s.x + 6.0, oben + 12);
    }
    final b = beschriftungen[i] >= 10 ? 13.0 : 9.0;
    return SternRechteck(s.x - b / 2, oben, s.x + b / 2, oben + 9);
  }

  /// Die Verbindungslinien in Zeichenreihenfolge als Paare von Sternen
  /// (bei geschlossenem Bild auch zurück zum ersten).
  List<(int, int)> get linien => [
    for (var i = 0; i + 1 < anzahl; i++) (i, i + 1),
    if (geschlossen && anzahl > 2) (anzahl - 1, 0),
  ];

  /// Welcher Stern liegt an Bühnenpunkt (x, y)? Der, dessen Trefferfläche
  /// den Punkt enthält (bei mehreren der nächste Mittelpunkt), sonst null.
  int? sternAn(double x, double y) {
    int? best;
    var bestD = double.infinity;
    for (var i = 0; i < anzahl; i++) {
      if (!trefferFlaeche(i).enthaelt(x, y)) continue;
      final dxx = x - sterne[i].x;
      final dyy = y - sterne[i].y;
      final d = dxx * dxx + dyy * dyy;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  @override
  String toString() =>
      '${vorlage.name}${gespiegelt ? ' gespiegelt' : ''} $dx,$dy '
      '${regel.name} $beschriftungen';
}

// ===========================================================================
// 5. Regeln (10.3 „Lösbarkeit und Eindeutigkeit“)
// ===========================================================================

/// Schalter für die Regeln aus 10.3 (für die Gegenversuche: Regel aus →
/// Test rot).
class SternbildRegeln {
  const SternbildRegeln({
    this.verschiedeneBeschriftungen = true,
    this.reihenfolgeEindeutig = true,
    this.keineLinieDurchTreffer = true,
    this.schilderFrei = true,
    this.sterneAbstandUndRand = true,
  });

  /// (1) Alle Beschriftungen sind verschieden.
  final bool verschiedeneBeschriftungen;

  /// (2) Die Reihenfolge ist durch die Zahlenregel eindeutig.
  final bool reihenfolgeEindeutig;

  /// (3) Keine Verbindungslinie läuft durch die Trefferfläche eines anderen
  /// Sterns.
  final bool keineLinieDurchTreffer;

  /// (4) Schilder überlappen weder Sterne noch andere Schilder und liegen
  /// ganz im Himmel.
  final bool schilderFrei;

  /// Sternmitten ≥ 24 px auseinander, ≥ 10 px vom Rand (10.3 „Sterne“).
  final bool sterneAbstandUndRand;

  static const alle = SternbildRegeln();
}

/// Stimmen die Zahlen auf den Schildern mit der Zahlenregel überein?
/// (Regel 2: „immer die nächstgrößere bzw. nächstkleinere Zahl“.)
bool sternbildReihenfolgeStimmt(SternbildRegel regel, List<int> z) {
  final n = z.length;
  switch (regel) {
    case SternbildRegel.wuerfel:
      return n <= 5 && [for (var i = 1; i <= n; i++) i].toString() == '$z';
    case SternbildRegel.aufsteigend:
      return [for (var i = 1; i <= n; i++) i].toString() == '$z';
    case SternbildRegel.zweierschritte:
      return [for (var i = 1; i <= n; i++) 2 * i].toString() == '$z';
    case SternbildRegel.rueckwaerts:
      return [for (var i = n; i >= 1; i--) i].toString() == '$z';
    case SternbildRegel.luecken:
      for (var i = 0; i < n; i++) {
        if (z[i] < 1 || z[i] > sternbildLueckenMax) return false;
        if (i > 0 && z[i] <= z[i - 1]) return false;
      }
      return n > 0 && z.last - z.first > n - 1;
  }
}

/// Was an [a] gegen die Rang-Tabelle oder gegen eine Regel verstößt. Leere
/// Liste = Aufgabe in Ordnung.
List<String> sternbildAufgabeProbleme(
  SternbildAufgabe a,
  int rang, {
  SternbildRegeln regeln = SternbildRegeln.alle,
}) {
  final cfg = sternbildRaenge[rang.clamp(0, sternbildRaenge.length - 1)];
  final p = <String>[];
  final n = a.anzahl;
  if (n != cfg.sterne) p.add('Sterne $n, erwartet ${cfg.sterne}');
  if (!cfg.vorlagen.contains(a.vorlage)) {
    p.add('Vorlage ${a.vorlage.name} gehört nicht zu R$rang');
  }
  if (!cfg.regeln.contains(a.regel)) {
    p.add('Beschriftung ${a.regel.name} gehört nicht zu R$rang');
  }
  if (a.startRing != cfg.startRing) {
    p.add('Start-Ring ${a.startRing}, erwartet ${cfg.startRing}');
  }
  if (a.beschriftungen.length != n) {
    p.add('${a.beschriftungen.length} Beschriftungen für $n Sterne');
    return p;
  }
  if (regeln.verschiedeneBeschriftungen &&
      a.beschriftungen.toSet().length != n) {
    p.add('Regel 1: Beschriftungen nicht alle verschieden');
  }
  if (regeln.reihenfolgeEindeutig &&
      !sternbildReihenfolgeStimmt(a.regel, a.beschriftungen)) {
    p.add('Regel 2: Reihenfolge folgt nicht der Regel ${a.regel.name}');
  }
  if (regeln.sterneAbstandUndRand) {
    for (var i = 0; i < n; i++) {
      final s = a.sterne[i];
      if (s.x - sternbildHimmelLinks < sternbildMindestRand ||
          sternbildHimmelRechts - s.x < sternbildMindestRand ||
          s.y - sternbildHimmelOben < sternbildMindestRand ||
          sternbildHimmelUnten - s.y < sternbildMindestRand) {
        p.add('Stern $i liegt zu nah am Rand');
      }
      for (var j = i + 1; j < n; j++) {
        final t = a.sterne[j];
        final d = sqrt(pow(s.x - t.x, 2) + pow(s.y - t.y, 2));
        if (d < sternbildMindestAbstand) {
          p.add('Sterne $i und $j nur ${d.toStringAsFixed(1)} px auseinander');
        }
      }
    }
  }
  if (regeln.keineLinieDurchTreffer) {
    for (final (i, j) in a.linien) {
      for (var m = 0; m < n; m++) {
        if (m == i || m == j) continue;
        if (a
            .trefferFlaeche(m)
            .schneidetStrecke(
              a.sterne[i].x.toDouble(),
              a.sterne[i].y.toDouble(),
              a.sterne[j].x.toDouble(),
              a.sterne[j].y.toDouble(),
            )) {
          p.add('Regel 3: Linie $i–$j läuft durch die Trefferfläche von $m');
        }
      }
    }
  }
  if (regeln.schilderFrei) {
    for (var i = 0; i < n; i++) {
      final si = a.schildFlaeche(i);
      if (!si.liegtIn(_himmelFlaeche)) {
        p.add('Regel 4: Schild $i liegt nicht ganz im Himmel');
      }
      for (var m = 0; m < n; m++) {
        if (si.ueberlappt(a.sternFlaeche(m))) {
          p.add('Regel 4: Schild $i überlappt Stern $m');
        }
        if (m > i && si.ueberlappt(a.schildFlaeche(m))) {
          p.add('Regel 4: Schild $i überlappt Schild $m');
        }
      }
    }
  }
  return p;
}

/// Zähler für Berichte und Tests.
class SternbildStatistik {
  int aufgaben = 0;
  int versuche = 0;
  int verworfen = 0;
  int meisteVersuche = 0;
}

/// Der Generator hat nach [sternbildMaxVersuche] Versuchen nichts
/// Regelgerechtes gefunden.
class SternbildGeneratorFehler implements Exception {
  SternbildGeneratorFehler(this.text);
  final String text;
  @override
  String toString() => 'SternbildGeneratorFehler: $text';
}

/// Erzeugt eine Aufgabe für [rang] (0 bis 6; außerhalb wird begrenzt): wählt
/// eine Vorlage des Rangs, spiegelt sie waagerecht (Münzwurf), verschiebt sie
/// um bis zu ±6 px und vergibt die Beschriftung nach Rang. Passt sie nicht
/// (Regel verletzt), wird eine andere gezogen. Gleicher Zufallsstart →
/// gleiche Aufgabe.
SternbildAufgabe sternbildAufgabe(
  int rang,
  Random rng, {
  SternbildRegeln regeln = SternbildRegeln.alle,
  SternbildStatistik? statistik,
}) {
  final r = rang.clamp(0, sternbildRaenge.length - 1);
  final cfg = sternbildRaenge[r];
  statistik?.aufgaben++;
  for (var v = 0; v < sternbildMaxVersuche; v++) {
    statistik?.versuche++;
    if (statistik != null && v + 1 > statistik.meisteVersuche) {
      statistik.meisteVersuche = v + 1;
    }
    final vorlage = cfg.vorlagen[rng.nextInt(cfg.vorlagen.length)];
    final regel = cfg.regeln[rng.nextInt(cfg.regeln.length)];
    final gespiegelt = rng.nextBool();
    final m = sternbildMaxVerschiebung;
    final dx = rng.nextInt(2 * m + 1) - m;
    final dy = rng.nextInt(2 * m + 1) - m;
    final a = SternbildAufgabe(
      vorlage: vorlage,
      gespiegelt: gespiegelt,
      dx: dx,
      dy: dy,
      regel: regel,
      beschriftungen: sternbildBeschriftung(regel, vorlage.sterne, rng),
      startRing: cfg.startRing,
    );
    if (sternbildAufgabeProbleme(a, r, regeln: regeln).isNotEmpty) {
      statistik?.verworfen++;
      continue;
    }
    return a;
  }
  throw SternbildGeneratorFehler(
    'Sternbild R$r: nach $sternbildMaxVersuche Versuchen keine '
    'regelgerechte Aufgabe',
  );
}

// ===========================================================================
// 6. Spielzustand (ux-spec 10.3, Regel 6 im Nachtrag 4)
// ===========================================================================

/// Ergebnis eines Tipps.
enum SternTipp {
  /// Der nächste Stern wacht auf, die Linie läuft zu ihm (Ton aufsteigend).
  richtig,

  /// Der letzte Stern ist verbunden: Linie schließt sich (falls geschlossen),
  /// Bild erscheint, Schilder blenden aus, `solved`, „Geschafft!“.
  geloest,

  /// Ein Stern außer der Reihe: wackelt, leises `wrong`, keine Linie. Er
  /// bleibt antippbar, derselbe Stern bleibt dran.
  falsch,

  /// Schon verbundener Stern, Tipp ins Leere oder Rätsel schon gelöst:
  /// nichts passiert.
  nichts,
}

/// Sternbild: 1 Aufgabe je Rätsel, kein Scheitern, keine eigene Uhr, kein
/// Prüfen-Knopf. Gelöst ist es, sobald der letzte Stern verbunden ist.
///
/// Ablauf für die Oberfläche: [tippe] (Index) oder [tippeAn] (Bühnenpunkt)
/// → [SternTipp]. „Fehler“ für den Rang (10.5): falsche Tipps, also Tipps auf
/// einen Stern außer der Reihe.
class SternbildPuzzle extends Puzzle {
  SternbildPuzzle._(this.rang, this.aufgabe);

  /// Aufgabe für [rang] (0 bis 6). Gleicher Zufallsstart → gleiches Rätsel.
  /// Wirft [SternbildGeneratorFehler], wenn keine regelgerechte Aufgabe zu
  /// finden ist.
  factory SternbildPuzzle.generate(
    int rang,
    Random rng, {
    SternbildRegeln regeln = SternbildRegeln.alle,
    SternbildStatistik? statistik,
  }) {
    final r = rang.clamp(0, sternbildRaenge.length - 1);
    return SternbildPuzzle._(
      r,
      sternbildAufgabe(r, rng, regeln: regeln, statistik: statistik),
    );
  }

  /// Rätsel aus einer fertigen Aufgabe (für Tests und Bilder).
  factory SternbildPuzzle.ausAufgabe(int rang, SternbildAufgabe aufgabe) =>
      SternbildPuzzle._(rang.clamp(0, sternbildRaenge.length - 1), aufgabe);

  @override
  MinigameType get type => MinigameType.sternbild;
  @override
  final int rang;

  final SternbildAufgabe aufgabe;

  int _naechster = 0;
  int _falsch = 0;
  bool _geloest = false;

  /// Der Stern, der jetzt dran ist (Index). Nach dem Lösen = Sternzahl.
  int get naechster => _naechster;

  /// Wie viele Sterne verbunden sind.
  int get verbundene => _naechster;

  bool istVerbunden(int i) => i >= 0 && i < _naechster;

  /// Falsche Tipps (Sterne außer der Reihe) bis jetzt.
  int get falscheTipps => _falsch;

  /// „Fehler“ für den Rang (10.5): falsche Tipps. Die Hilfe zählt über
  /// `fehlerFuerRang` dazu.
  @override
  int get mistakes => _falsch;

  @override
  bool get solved => _geloest;

  /// Die Sterne, die die Hilfe noch verbinden muss, der Reihe nach (je
  /// 150 ms, mit Ton). Vor [stelleLoesungHer] lesen.
  List<int> get hilfeSterne => [
    for (var i = _naechster; i < aufgabe.anzahl; i++) i,
  ];

  /// Tipp auf Stern [i] (Index in Zeichenreihenfolge).
  SternTipp tippe(int i) {
    if (_geloest || i < 0 || i >= aufgabe.anzahl) return SternTipp.nichts;
    if (i < _naechster) return SternTipp.nichts;
    if (i > _naechster) {
      _falsch++;
      return SternTipp.falsch;
    }
    _naechster++;
    if (_naechster == aufgabe.anzahl) {
      _geloest = true;
      return SternTipp.geloest;
    }
    return SternTipp.richtig;
  }

  /// Tipp auf den Bühnenpunkt (x, y): trifft er keinen Stern, passiert nichts
  /// (MG2-3-04).
  SternTipp tippeAn(double x, double y) {
    final i = aufgabe.sternAn(x, y);
    return i == null ? SternTipp.nichts : tippe(i);
  }

  /// Hilfe (D15): alle Sterne sind verbunden, das Bild steht da, das Rätsel
  /// ist gelöst. Die falschen Tipps bleiben, wie sie sind (den „1 Fehler“ der
  /// Hilfe zählt `fehlerFuerRang`).
  @override
  bool stelleLoesungHer() {
    if (_geloest) return false;
    _naechster = aufgabe.anzahl;
    _geloest = true;
    return true;
  }
}
