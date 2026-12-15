// Gemeinsame Bausteine der Bildkarten-Spiele (ux-spec 10.0 „Gemeinsame
// Bausteine“): Schattenbilder und Was passt nicht? teilen sich Bildkarte,
// Fortschritt und Wackeln.

import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:flutter/widgets.dart';

/// Kante einer Bildkarte in Bühnen-Pixeln.
const bildKarteGroesse = 30.0;

/// Zustände einer Bildkarte (ux-spec 10.0).
enum BildKartenZustand {
  /// Antippbar.
  normal,

  /// Der Finger liegt drauf: 1 px tiefer, Kante weg.
  gedrueckt,

  /// Richtig: Goldrahmen 2 px außen, Häkchen-Ecke oben rechts.
  richtig,

  /// Weggelegt: graue Fläche, blasses Bild, gedrückt, nicht mehr tippbar.
  weggelegt,
}

final _kartenRand = hex('#5b3b20');
final _weggelegtFlaeche = hex('#d8cfc4');

/// Fläche einer weggelegten Karte `#d8cfc4`.
Color get weggelegtFlaecheC => _weggelegtFlaeche;
final _weggelegtKante = hex('#bdb3a7');
final _weissC = hex('#ffffff');

/// Deckkraft des Bildes auf einer weggelegten Karte.
const weggelegtDeckkraft = 0.35;

/// Zeichnet den Inhalt einer Bildkarte (Bilder) auf eine Karte mit der linken
/// oberen Ecke ([x], [y]). [gedrueckt]: 1 px tiefer; [weggelegt]: blasses Bild.
typedef KartenInhalt =
    void Function(Px g, double x, double y, BildKartenZustand zustand);

/// Zeichnet eine Bildkarte mit der linken oberen Ecke bei ([x], [y]).
/// [dx]/[dy]: Verschiebung (Wackeln, Hüpfen); der Goldrahmen wandert mit.
/// Ohne [inhalt] sitzt [bild] mittig in der oberen Hälfte einer Karte von
/// [breite] × [hoehe] (Standard 30 × 30); mit [inhalt] zeichnet der Aufrufer
/// die Bilder selbst (Was passt nicht?: mehrere Bilder, gespiegelt).
void zeichneBildKarte(
  Px g,
  double x,
  double y,
  PixelSprite? bild,
  BildKartenZustand zustand, {
  double dx = 0,
  double dy = 0,
  double breite = bildKarteGroesse,
  double hoehe = bildKarteGroesse,
  KartenInhalt? inhalt,
}) {
  x += dx;
  y += dy;
  final w = breite, h = hoehe;
  void bildZeichnen(double yy, {bool blass = false}) {
    if (inhalt != null) {
      inhalt(g, x, yy, zustand);
      return;
    }
    final b = bild!;
    final bx = x + ((w - b.width) / 2).floor();
    // Das Bild sitzt in der oberen Hälfte (unten liegt die Kante).
    final by = yy + ((h - 2 - b.height) / 2).floor();
    if (blass) {
      bildBlass(g, b, bx, by, weggelegtFlaecheC);
    } else {
      g.image(b.image, bx, by);
    }
  }

  switch (zustand) {
    case BildKartenZustand.weggelegt:
      g.rect(x, y, w, h, _kartenRand);
      g.rect(x + 1, y + 1, w - 2, h - 2, _weggelegtFlaeche);
      g.rect(x + 1, y + 1, w - 2, 2, _weggelegtKante);
      bildZeichnen(y, blass: true);
    case BildKartenZustand.gedrueckt:
      g.rect(x, y + 1, w, h - 1, _kartenRand);
      g.rect(x + 1, y + 2, w - 2, h - 3, beigeC);
      g.rect(x + 1, y + 2, w - 2, 2, bevelC);
      bildZeichnen(y + 1);
    case BildKartenZustand.normal:
    case BildKartenZustand.richtig:
      g.rect(x, y, w, h, _kartenRand);
      g.rect(x + 1, y + 1, w - 2, h - 2, beigeC);
      g.rect(x + 1, y + 1, w - 2, 1, _weissC);
      g.rect(x + 1, y + h - 3, w - 2, 2, bevelC);
      bildZeichnen(y);
      if (zustand == BildKartenZustand.richtig) {
        g.rect(x - 2, y - 2, w + 4, 2, goldC);
        g.rect(x - 2, y + h, w + 4, 2, goldC);
        g.rect(x - 2, y, 2, h, goldC);
        g.rect(x + w, y, 2, h, goldC);
        g.rect(x + w - 9, y, 9, 8, inkC);
        glyph(g, checkGlyph, x + w - 8, y + 1, '#ffd25e');
      }
  }
}

/// Bild mit [weggelegtDeckkraft] auf [grund] (Pixel für Pixel gemischt, damit
/// die harten Kanten bleiben).
void bildBlass(Px g, PixelSprite bild, double x, double y, Color grund) {
  for (var r = 0; r < bild.rows.length; r++) {
    final row = bild.rows[r];
    for (var c = 0; c < row.length; c++) {
      final f = bild.pal[row[c]];
      if (f == null) continue;
      g.px(x + c, y + r, Color.lerp(grund, f, weggelegtDeckkraft)!);
    }
  }
}

/// Fortschritt (nur Spiele mit 3 Aufgaben): drei Quadrate 5 × 5 bei y 57,
/// x 54 / 61 / 68. [fertig] gefüllte, danach (falls [laufend]) das laufende.
void zeichneFortschritt(Px g, {required int fertig, bool laufend = true}) {
  for (var i = 0; i < 3; i++) {
    final x = 54.0 + i * 7;
    if (i < fertig) {
      g.rect(x, 57, 5, 5, inkC);
      g.rect(x + 1, 58, 3, 3, goldC);
    } else if (i == fertig && laufend) {
      g.rect(x, 57, 5, 5, inkC);
      g.rect(x + 2, 59, 1, 1, parchC);
    } else {
      g.rect(x, 57, 5, 5, hex('#8a5a32'));
      g.rect(x + 1, 58, 3, 3, parchC);
    }
  }
}

/// Wackeln bei einem falschen Tipp: ±1 px waagerecht, 4 Bilder à 50 ms.
const wackelBilder = [1.0, -1.0, 1.0, -1.0];
const wackelBildDauer = 0.05;
const wackelDauer = 0.2;

/// Waagerechte Verschiebung [seit] Sekunden nach dem falschen Tipp. 0 nach
/// 200 ms und bei „Animationen entfernen“ (ux-spec 2.7).
double wackelVersatz(double seit) {
  if (animationenAus || seit < 0 || seit >= wackelDauer) return 0;
  return wackelBilder[(seit / wackelBildDauer).floor()];
}

/// Name der Karte für TalkBack: „Karte Teddy“, „Karte Teddy, weggelegt“,
/// „Karte Teddy, richtig“.
String bildKartenName(String name, BildKartenZustand zustand) =>
    switch (zustand) {
      BildKartenZustand.weggelegt => 'Karte $name, weggelegt',
      BildKartenZustand.richtig => 'Karte $name, richtig',
      _ => 'Karte $name',
    };

/// Name des Fortschritts für TalkBack: „Aufgabe 2 von 3“.
String fortschrittName(int nr, [int von = 3]) => 'Aufgabe $nr von $von';

/// Linke obere Ecken der Karten für 3, 4 und 5 Karten (ux-spec 10.1). Alles
/// andere wirft.
List<(double, double)> bildKartenPlaetze(int anzahl) => switch (anzahl) {
  3 => const [(12.0, 152.0), (49.0, 152.0), (86.0, 152.0)],
  4 => const [
    (31.0, 138.0),
    (67.0, 138.0),
    (31.0, 176.0),
    (67.0, 176.0),
  ],
  5 => const [
    (12.0, 138.0),
    (49.0, 138.0),
    (86.0, 138.0),
    (31.0, 176.0),
    (67.0, 176.0),
  ],
  _ => throw ArgumentError.value(anzahl, 'anzahl', 'nur 3, 4 oder 5 Karten'),
};

/// Tippfläche einer Bildkarte mit Namen für TalkBack. [beimDruecken] und
/// [beimLoslassen] geben dem Spiel den Zustand *gedrückt*.
Widget bildKarteFlaeche(
  Stage st, {
  required Key key,
  required double x,
  required double y,
  required String name,
  required bool tippbar,
  required VoidCallback beimTippen,
  required ValueChanged<bool> beimDruecken,
  double breite = bildKarteGroesse,
  double hoehe = bildKarteGroesse,
}) => st.at(
  x,
  y,
  breite,
  hoehe,
  Semantics(
    button: true,
    enabled: tippbar,
    label: name,
    excludeSemantics: true,
    onTap: tippbar ? beimTippen : null,
    child: GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTapDown: tippbar ? (_) => beimDruecken(true) : null,
      onTapUp: (_) => beimDruecken(false),
      onTapCancel: () => beimDruecken(false),
      onTap: tippbar ? beimTippen : null,
    ),
  ),
);
