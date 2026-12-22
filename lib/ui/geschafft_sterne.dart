// Sternzeile der Geschafft-Karte (UX-Spec 4.3, 11.6) und Sterne im Mut-Buch-
// Plättchen (3.9). Nur Zeichnung und Zeiten; die Zahlen kommen vom Spiel.

import 'dart:math';

import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/pixel/ui_kit.dart' show glyph;

/// Ein Stern der Sternzeile: linke obere Ecke in Karten-Pixeln.
class SternPlatz {
  const SternPlatz(this.x, this.y, {required this.gefunden});

  final int x;
  final int y;

  /// Gefundener Stern (mit Funkel-Kreuz). Rätsel- und Schäfchen-Sterne sind
  /// derselbe Stern ohne Zusatz.
  final bool gefunden;

  @override
  bool operator ==(Object other) =>
      other is SternPlatz &&
      other.x == x &&
      other.y == y &&
      other.gefunden == gefunden;

  @override
  int get hashCode => Object.hash(x, y, gefunden);

  @override
  String toString() =>
      'SternPlatz($x, $y, ${gefunden ? 'gefunden' : 'ohne Kreuz'})';
}

/// Maße der Sternzeile (Spec 4.3).
const sternGroesse = 9;
const sternAbstand = 2;
const sternLuecke = 6;
const sternZeileY = 84;

/// Erstes Erscheinen nach dem Öffnen der Karte und Takt (ms).
const sternStartMs = 300;
const sternTaktMs = 150;

/// Ein Hüpfer dauert zwei Bilder zu je 100 ms.
const sternHuepfBildMs = 100;

/// Gesamtdauer des Auftritts bei [anzahl] Sternen (ms).
int sternAuftrittDauerMs(int anzahl) =>
    sternStartMs +
    sternTaktMs * (anzahl > 1 ? anzahl - 1 : 0) +
    2 * sternHuepfBildMs;

/// Zeitpunkt, an dem Stern [i] (0-basiert, von links) erscheint.
int sternErscheintMs(int i) => sternStartMs + sternTaktMs * i;

/// Breite der Zeile (ohne Funkel-Kreuz), höchstens 94 px bei 4 + 2 + 2. Eine
/// leere Gruppe entfällt samt Lücke.
int sternZeileBreite(int r, int f, {int s = 0}) {
  var breite = 0;
  for (final n in [r, f, s]) {
    if (n == 0) continue;
    if (breite > 0) breite += sternLuecke;
    breite += n * sternGroesse + (n - 1) * sternAbstand;
  }
  return breite;
}

/// Plätze aller Sterne: [r] Rätsel-Sterne, [f] gefundene und [s] Schäfchen-
/// Sterne, dazwischen je 6 px Lücke; die Zeile steht mittig auf einer Karte
/// der Breite [kartenBreite].
/// Feste Reihenfolge von links nach rechts (die Plätze der Texte darunter
/// hängen nicht davon ab, ob etwas gefunden wurde).
List<SternPlatz> sternZeile(int r, int f, double kartenBreite, {int s = 0}) {
  var x = ((kartenBreite - sternZeileBreite(r, f, s: s)) / 2).floor();
  final out = <SternPlatz>[];
  for (final (n, gefunden) in [(r, false), (f, true), (s, false)]) {
    if (n == 0) continue;
    if (out.isNotEmpty) x += sternLuecke - sternAbstand;
    for (var i = 0; i < n; i++) {
      out.add(SternPlatz(x, sternZeileY, gefunden: gefunden));
      x += sternGroesse + sternAbstand;
    }
  }
  return out;
}

/// Semantik der Sternzeile: „Mut-Sterne: 8, davon 2 gefunden, 2 Schäfchen im
/// Bett“. Was es nicht gab, fehlt.
String sternSemantik(int r, int f, {int s = 0}) => [
  'Mut-Sterne: ${r + f + s}',
  if (f >= 1) 'davon $f gefunden',
  if (s >= 1) sternSchaefchenText(s),
].join(', ');

/// Texte unter der Sternzeile.
String sternSumme(int r, int f, {int s = 0}) => '+${r + f + s} Mut-Sterne';
String sternGefundenText(int f) => '$f davon gefunden';
String sternSchaefchenText(int s) => '$s Schäfchen im Bett';

/// Wie hoch Stern [i] zur Zeit [ms] über seinem Platz hüpft (0, 1 oder 2 px);
/// `null` heißt: noch nicht da.
int? sternHub(int i, int ms) {
  final t = ms - sternErscheintMs(i);
  if (t < 0) return null;
  if (t < sternHuepfBildMs) return 2;
  if (t < 2 * sternHuepfBildMs) return 1;
  return 0;
}

/// Zeichnet die Sternzeile. [ms] = Zeit seit dem Öffnen der Karte; ohne
/// Animation stehen alle Sterne sofort da ([sofort]).
void zeichneSternzeile(
  Px g,
  List<SternPlatz> sterne,
  int ms, {
  bool sofort = false,
}) {
  for (var i = 0; i < sterne.length; i++) {
    final p = sterne[i];
    final hub = sofort ? 0 : sternHub(i, ms);
    if (hub == null) continue;
    g.image(sternchenSprite.image, p.x, p.y - hub);
    if (p.gefunden) funkelKreuz(g, p.x + 8, p.y - hub);
  }
}

// ------------------------------------------------------------ Mut-Buch

const _stern4 = ['.##.', '####', '####', '.##.'];

/// Block der Mut-Buch-Sterne: 4 × 2 Sterne zu 4 × 4 px, 1 px Abstand,
/// zusammen 19 × 9.
const mutBuchBlockB = 19;
const mutBuchBlockH = 9;

/// Plätze (x, y) der Sterne 0 … 7 im Block, Reihe für Reihe.
List<(int, int)> mutBuchSternPlaetze() => [
  for (var i = 0; i < 8; i++) ((i % 4) * 5, (i ~/ 4) * 5),
];

/// Zeichnet [n] (0–8) Sterne; [x], [y] ist die linke obere Ecke des Blocks.
/// Leere Plätze bleiben leer. Alle Sterne sehen gleich aus.
void zeichneMutBuchSterne(Px g, double x, double y, int n) {
  final plaetze = mutBuchSternPlaetze();
  for (var i = 0; i < min(8, n); i++) {
    final (dx, dy) = plaetze[i];
    glyph(g, _stern4, x + dx, y + dy, '#ffd25e');
  }
}
