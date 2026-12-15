// Was passt nicht? (ux-spec 10.4): Zeichen-Werkzeug. Karten-Plätze, Bilder
// auf der Karte (1, 2 nebeneinander, 3 als Dreieck, gespiegelt, 2-fach oder
// 1-fach), Erklärbild.

import 'dart:math';

import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/bildkarten.dart';
import 'package:flutter/painting.dart';

/// Kartenhöhe bei 4 Karten (2 × 2); bei 5 und 6 Karten [wpnKarteHoeheVoll].
const wpnKarteHoeheVier = 46.0;
const wpnKarteHoeheVoll = 44.0;
const wpnKarteBreite = 48.0;

/// Kartenhöhe für [anzahl] Karten.
double wpnKartenHoehe(int anzahl) =>
    anzahl <= 4 ? wpnKarteHoeheVier : wpnKarteHoeheVoll;

/// Linke obere Ecken der Karten für 4, 5 und 6 Karten (ux-spec 10.4):
/// Spalten x 13 / 67; 4 Karten y 84 / 136; 5 Karten 2 + 2 + 1, die einzelne
/// mittig (x 40); 5 und 6 Karten y 66 / 115 / 164. Alles andere wirft.
List<(double, double)> wpnKartenPlaetze(int anzahl) => switch (anzahl) {
  4 => const [(13.0, 84.0), (67.0, 84.0), (13.0, 136.0), (67.0, 136.0)],
  5 => const [
    (13.0, 66.0),
    (67.0, 66.0),
    (13.0, 115.0),
    (67.0, 115.0),
    (40.0, 164.0),
  ],
  6 => const [
    (13.0, 66.0),
    (67.0, 66.0),
    (13.0, 115.0),
    (67.0, 115.0),
    (13.0, 164.0),
    (67.0, 164.0),
  ],
  _ => throw ArgumentError.value(anzahl, 'anzahl', 'nur 4, 5 oder 6 Karten'),
};

/// Rechtecke (x, y, Breite, Höhe) der Bilder einer Karte in Bühnen-Pixeln,
/// für die Karte mit der linken oberen Ecke ([x], [y]) und der Höhe
/// [kartenHoehe]. Hieraus zeichnet die Ansicht UND messen die Tests.
List<Rect> wpnBildRechtecke(
  WpnKarte k,
  double x,
  double y,
  double kartenHoehe,
) {
  final f = k.groesse.faktor;
  final plaetze = wpnPlaetze(
    bildBreite: k.bild.breite,
    bildHoehe: k.bild.hoehe,
    anzahl: k.anzahl,
    faktor: f,
    kartenHoehe: kartenHoehe.round(),
  );
  return [
    for (final (ox, oy) in plaetze)
      Rect.fromLTWH(
        x + ox,
        y + oy,
        (k.bild.breite * f).toDouble(),
        (k.bild.hoehe * f).toDouble(),
      ),
  ];
}

final _blasseBilder = <WpnBild, PixelSprite>{};

/// Das Bild mit 35 % Deckkraft auf der Fläche einer weggelegten Karte
/// (Palette vorgemischt, damit es 1 : 1 skaliert und gespiegelt werden kann).
PixelSprite _blassesBild(WpnBild b) => _blasseBilder[b] ??= () {
  final s = b.sprite;
  final grund = weggelegtFlaecheC;
  return s.recolor({
    for (final e in s.pal.entries)
      e.key: _hexVon(Color.lerp(grund, e.value, weggelegtDeckkraft)!),
  });
}();

String _hexVon(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Inhalt einer Karte: die Bilder von [k] auf der Karte bei ([x], [y]) mit
/// der Höhe [kartenHoehe]. Zustand *weggelegt*: blasses Bild.
void zeichneWpnInhalt(
  Px g,
  WpnKarte k,
  double x,
  double y,
  double kartenHoehe,
  BildKartenZustand zustand,
) {
  final sprite = zustand == BildKartenZustand.weggelegt
      ? _blassesBild(k.bild)
      : k.bild.sprite;
  for (final r in wpnBildRechtecke(k, x, y, kartenHoehe)) {
    g.image(
      sprite.image,
      r.left,
      r.top,
      flip: k.richtung == WpnRichtung.gespiegelt,
      scale: k.groesse.faktor.toDouble(),
    );
  }
}

/// Karte komplett (Rahmen, Zustand, Bilder).
void zeichneWpnKarte(
  Px g,
  WpnKarte k,
  double x,
  double y,
  double kartenHoehe,
  BildKartenZustand zustand, {
  double dx = 0,
  double dy = 0,
}) {
  zeichneBildKarte(
    g,
    x,
    y,
    null,
    zustand,
    dx: dx,
    dy: dy,
    breite: wpnKarteBreite,
    hoehe: kartenHoehe,
    // x und y kommen schon mit Verschiebung (und beim Drücken 1 px tiefer).
    inhalt: (g, kx, ky, z) => zeichneWpnInhalt(g, k, kx, ky, kartenHoehe, z),
  );
}

/// Erklärbild (ux-spec 10.4): drei Schafe und ein Ball in einer Reihe bei
/// x 22 / 44 / 66 / 92, y 68; der Ball hüpft alle 600 ms 2 px. Bei
/// „Animationen entfernen“ steht [zeit] auf 0: der Ball bleibt unten.
void zeichneWpnErklaerung(Px g, double zeit) {
  final hoch = (zeit / 0.6).floor().isOdd;
  for (final x in const [22.0, 44.0, 66.0]) {
    g.image(sheepSprite.image, x, 68);
  }
  g.image(ballSprite.image, 92, hoch ? 66 : 68);
}

/// Senkrechtes Nicken der anderen Karten nach „richtig“: 1 px runter und
/// hoch in 200 ms (ux-spec 10.4). 0 bei „Animationen entfernen“.
const nickDauer = 0.2;

double nickVersatz(double seit) {
  if (animationenAus || seit < 0 || seit >= nickDauer) return 0;
  return seit < nickDauer / 2 ? 1 : 0;
}

/// Hilfe: die richtige Karte hüpft zweimal 2 px (je 250 ms).
const wpnHupfDauer = 0.25;

double wpnHupfVersatz(double seit) {
  if (animationenAus || seit < 0 || seit >= 2 * wpnHupfDauer) return 0;
  final s = (seit / wpnHupfDauer) % 1;
  return -(2 * sin(pi * s)).round().toDouble();
}
