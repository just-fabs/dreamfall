// Sternzeile der Geschafft-Karte (UX-Spec 4.3) und Sterne im Mut-Buch-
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

  /// Gefundener Stern (mit Funkel-Kreuz) statt Rätsel-Stern.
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
      'SternPlatz($x, $y, ${gefunden ? 'gefunden' : 'Rätsel'})';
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

/// Breite der Zeile (ohne Funkel-Kreuz).
int sternZeileBreite(int r, int f) {
  int gruppe(int n) => n == 0 ? 0 : n * sternGroesse + (n - 1) * sternAbstand;
  return gruppe(r) + (r > 0 && f > 0 ? sternLuecke : 0) + gruppe(f);
}

/// Plätze aller Sterne: [r] Rätsel-Sterne, nach 6 px Lücke [f] gefundene;
/// die Zeile steht mittig auf einer Karte der Breite [kartenBreite].
/// Feste Reihenfolge von links nach rechts (die Plätze der Texte darunter
/// hängen nicht davon ab, ob etwas gefunden wurde).
List<SternPlatz> sternZeile(int r, int f, double kartenBreite) {
  final breite = sternZeileBreite(r, f);
  var x = ((kartenBreite - breite) / 2).floor();
  final out = <SternPlatz>[];
  for (var i = 0; i < r; i++) {
    out.add(SternPlatz(x, sternZeileY, gefunden: false));
    x += sternGroesse + sternAbstand;
  }
  if (r > 0 && f > 0) x += sternLuecke - sternAbstand;
  for (var i = 0; i < f; i++) {
    out.add(SternPlatz(x, sternZeileY, gefunden: true));
    x += sternGroesse + sternAbstand;
  }
  return out;
}

/// Semantik der Sternzeile: „Mut-Sterne: 5, davon 2 gefunden“.
String sternSemantik(int r, int f) =>
    f >= 1 ? 'Mut-Sterne: ${r + f}, davon $f gefunden' : 'Mut-Sterne: $r';

/// Text unter der Sternzeile.
String sternSumme(int r, int f) => '+${r + f} Mut-Sterne';
String sternGefundenText(int f) => '$f davon gefunden';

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

/// Block der Mut-Buch-Sterne: 3 × 2 Sterne zu 4 × 4 px, 1 px Abstand,
/// zusammen 14 × 9.
const mutBuchBlockB = 14;
const mutBuchBlockH = 9;

/// Plätze (x, y) der Sterne 0 … 5 im Block, Reihe für Reihe.
List<(int, int)> mutBuchSternPlaetze() => [
  for (var i = 0; i < 6; i++) ((i % 3) * 5, (i ~/ 3) * 5),
];

/// Zeichnet [n] (0–6) Sterne; [x], [y] ist die linke obere Ecke des Blocks.
/// Leere Plätze bleiben leer. Gefundene und Rätsel-Sterne sehen gleich aus.
void zeichneMutBuchSterne(Px g, double x, double y, int n) {
  final plaetze = mutBuchSternPlaetze();
  for (var i = 0; i < min(6, n); i++) {
    final (dx, dy) = plaetze[i];
    glyph(g, _stern4, x + dx, y + dy, '#ffd25e');
  }
}
