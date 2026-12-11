import 'dart:math';

import 'package:dreamfall/maze/maze.dart';

/// Worauf der Wegweiser zeigt (UX-Spec (Vault) 9, Tabelle „Ziel“).
///
/// Sternchen sind nie ein Ziel. `tor` (Stufe 3) ist der Tor-Durchgang.
enum WegweiserArt { kristall, tuer, tor }

/// Ziel des Wegweisers: Art und Zelle. [kristallNr] zählt ab 1 und ist nur
/// bei [WegweiserArt.kristall] gesetzt.
class WegweiserZiel {
  const WegweiserZiel.kristall(this.zelle, int nr)
    : art = WegweiserArt.kristall,
      kristallNr = nr,
      torOffen = false;

  const WegweiserZiel.tuer(this.zelle)
    : art = WegweiserArt.tuer,
      kristallNr = null,
      torOffen = false;

  /// Tor-Durchgang: [zelle] ist die Kachel vor dem Tor (`torUnten`).
  /// [torOffen] sagt, ob das Tor schon offen ist (`false` = zu oder öffnet).
  const WegweiserZiel.tor(this.zelle, {required bool offen})
    : art = WegweiserArt.tor,
      kristallNr = null,
      torOffen = offen;

  final WegweiserArt art;
  final Cell zelle;
  final int? kristallNr;

  /// Nur bei [WegweiserArt.tor] von Bedeutung. Zählt nicht für `==`: Das Öffnen
  /// ist kein Zielwechsel (kein weißer Blitz des Schilds).
  final bool torOffen;

  @override
  bool operator ==(Object other) =>
      other is WegweiserZiel &&
      other.art == art &&
      other.zelle == zelle &&
      other.kristallNr == kristallNr;

  @override
  int get hashCode => Object.hash(art, zelle, kristallNr);

  @override
  String toString() => 'WegweiserZiel($art, $zelle, Nr $kristallNr)';
}

/// Ziel nach der Spalte „Stufe 2 (ohne Tor)“: Kein Rätsel gelöst →
/// Kristall 1, Rätsel 1 gelöst → Kristall 2, alle gelöst → Tür.
///
/// Mit [torUnten] (Stufe 3, „mit Tor“): Rätsel 1 gelöst und Figur im unteren
/// Raum ([figurImUnterenRaum]) → Tor, danach (Figur oben) Kristall 2. [torOffen]
/// ist der Zustand des Tors.
///
/// [kristalle] liegen in der Reihenfolge des Plans (`LevelPlan.crystals`),
/// [geloest] sind die gelösten Kristalle. Gemeint ist immer der erste noch
/// ungelöste Kristall; löst das Kind sie in anderer Reihenfolge, zeigt der
/// Wegweiser trotzdem auf den, der noch fehlt.
WegweiserZiel wegweiserZiel({
  required List<Cell> kristalle,
  required Set<Cell> geloest,
  required Cell tuer,
  Cell? torUnten,
  bool torOffen = false,
  bool figurImUnterenRaum = true,
}) {
  for (var i = 0; i < kristalle.length; i++) {
    if (!geloest.contains(kristalle[i])) {
      if (i > 0 && torUnten != null && figurImUnterenRaum) {
        return WegweiserZiel.tor(torUnten, offen: torOffen);
      }
      return WegweiserZiel.kristall(kristalle[i], i + 1);
    }
  }
  return WegweiserZiel.tuer(tuer);
}

/// Die 8 Himmelsrichtungen, im Uhrzeigersinn ab Norden. [winkel] ist die
/// Peilung in Grad (0 = Norden, 90 = Osten).
enum Himmelsrichtung {
  nord(0),
  nordost(45),
  ost(90),
  suedost(135),
  sued(180),
  suedwest(225),
  west(270),
  nordwest(315);

  const Himmelsrichtung(this.winkel);

  final int winkel;
}

/// Richtung von ([vonX], [vonY]) nach ([nachX], [nachY]), auf 45° gerundet.
///
/// Koordinaten wie im Labyrinth: **y wächst nach oben** (Norden). Wer
/// Bildschirm-Pixel hat (y wächst nach unten), kehrt y vorher um. Fallen die
/// Punkte zusammen, gibt es keine Richtung (`null`).
Himmelsrichtung? wegweiserRichtung(
  double vonX,
  double vonY,
  double nachX,
  double nachY,
) {
  final dx = nachX - vonX;
  final dy = nachY - vonY;
  if (dx == 0 && dy == 0) return null;
  final grad = atan2(dx, dy) * 180 / pi; // 0 = Norden, im Uhrzeigersinn
  final index = (grad / 45).round() % 8;
  return Himmelsrichtung.values[index];
}
