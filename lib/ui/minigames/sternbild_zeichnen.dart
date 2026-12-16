// Zeichnen für Sternbild (ux-spec 10.3, Mockup `sternbild-r0`, `-r5`,
// `-geloest`): Himmel, Linien, Sterne, Schilder, Startring, Lösungsbild und
// Funkeln, alles auf der Px-Ebene (ganze Bühnen-Pixel), ohne Zustand.
// Die Zahlen der Schilder ab R2 setzt die Ansicht als Text darüber
// (`views_g.dart`); hier steht nur der Schildkasten.
//
// Zeichenreihenfolge (10.3 „Schild über Linie“): Himmel, Linien, Lösungsbild,
// Funkeln, Sterne, Schilder. Ein Schild liegt also immer über jeder Linie.

import 'dart:math';

import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:flutter/painting.dart';

/// Eine Linie wächst in 150 ms von einem Stern zum nächsten (10.3).
const sternbildLinienDauer = 0.15;

/// Das Lösungsbild erscheint in 600 ms; so lange blenden die Schilder aus.
const sternbildBildDauer = 0.6;

/// Der Startring pulsiert ruhig, eine Runde dauert 1 s.
const sternbildRingDauer = 1.0;

final _holzRand = hex('#74492a');
final _himmel = hex('#1a2d45');
final _himmelPunkt = hex('#3d5a80');
final _gold = hex('#ffd25e');
final _goldHell = hex('#fff6c2');
final _weiss = hex('#ffffff');
final _schildRand = inkC;
final _schildFlaeche = hex('#f7e9c6');

/// Die 30 festen Hintergrund-Pünktchen (1 × 1, nicht tippbar), im Himmel
/// ohne Rahmen: x 16–111, y 60–209. Feste Formel statt Zufall, damit der
/// Himmel in jedem Bild gleich aussieht.
final List<(int, int)> sternbildHintergrund = [
  for (var i = 0; i < 30; i++)
    (16 + (i * 37 + 11) % 96, 60 + (i * 53 + i * i * 7 + 5) % 150),
];

/// Was die Ansicht dem Zeichner gibt.
class SternbildAnsicht {
  const SternbildAnsicht({
    required this.aufgabe,
    required this.erreicht,
    required this.jetzt,
    this.wackelStern,
    this.wackelDx = 0,
    this.ring = true,
    this.ringPuls = 1,
    this.funkeln = true,
  });

  final SternbildAufgabe aufgabe;

  /// Zeitpunkt, zu dem Stern [i] aufwacht (`null` = noch nicht verbunden).
  /// Die Zeit kann in der Zukunft liegen (Hilfe: Stern für Stern).
  final List<double?> erreicht;

  /// „Jetzt“ auf derselben Uhr. `double.infinity` bei „Animationen
  /// entfernen“: alles steht sofort fertig da.
  final double jetzt;

  /// Stern, der gerade wackelt, und sein waagerechter Versatz.
  final int? wackelStern;
  final double wackelDx;

  /// Trägt der erste Stern den Startring (R0–R4, solange nicht alle Sterne
  /// verbunden sind)?
  final bool ring;

  /// Helligkeit des Rings 0–1 (pulsiert; 1 bei „Animationen entfernen“).
  final double ringPuls;

  /// Funkel-Kreuze „an“ (Takt der Ansicht).
  final bool funkeln;

  bool wach(int i) {
    final e = erreicht[i];
    return e != null && jetzt >= e;
  }

  /// Zeitpunkt, ab dem das Lösungsbild erscheint; `null`, solange nicht alle
  /// Sterne verbunden sind. Erst läuft die Linie zum letzten Stern, bei
  /// geschlossenen Bildern dann die Schlusslinie zum ersten.
  double? get bildAb {
    final letzter = erreicht.isEmpty ? null : erreicht.last;
    if (letzter == null) return null;
    return letzter + sternbildLinienDauer * (aufgabe.geschlossen ? 2 : 1);
  }

  /// Sichtbarkeit des Lösungsbildes 0–1.
  double get bildAlpha {
    final ab = bildAb;
    if (ab == null || jetzt < ab) return 0;
    return ((jetzt - ab) / sternbildBildDauer).clamp(0.0, 1.0);
  }

  /// Sichtbarkeit der Schilder: sie blenden in denselben 600 ms aus.
  double get schildAlpha => 1 - bildAlpha;

  /// Länge 0–1 der Linie von Stern [i − 1] zu Stern [i] (i ≥ 1).
  double linienAnteil(int i) {
    final e = erreicht[i];
    if (e == null) return 0;
    return ((jetzt - e) / sternbildLinienDauer).clamp(0.0, 1.0);
  }

  /// Länge 0–1 der Schlusslinie vom letzten zum ersten Stern.
  double get schlussAnteil {
    final letzter = erreicht.isEmpty ? null : erreicht.last;
    if (letzter == null || !aufgabe.geschlossen) return 0;
    return ((jetzt - letzter - sternbildLinienDauer) / sternbildLinienDauer)
        .clamp(0.0, 1.0);
  }
}

/// Alle Pixel einer Linie von [a] nach [b] bis zum Anteil [f] (0–1): 2 px
/// Gold, die Mitte 1 px Hellgold (Mockup `line`).
void zeichneSternLinie(Px g, SternPunkt a, SternPunkt b, double f) {
  if (f <= 0) return;
  final n = max((b.x - a.x).abs(), (b.y - a.y).abs());
  if (n == 0) return;
  final bis = (n * f).floor();
  (int, int) at(int i) => (
    (a.x + (b.x - a.x) * i / n).round(),
    (a.y + (b.y - a.y) * i / n).round(),
  );
  for (var i = 0; i <= bis; i++) {
    final (x, y) = at(i);
    g.rect(x - 1, y - 1, 2, 2, _gold);
  }
  for (var i = 0; i <= bis; i++) {
    final (x, y) = at(i);
    g.px(x - 1, y - 1, _goldHell);
  }
}

/// Goldener Ring, 1 px, Radius [r] um (cx, cy) (Mockup `ring`).
void zeichneSternRing(Px g, num cx, num cy, double r, double alpha) {
  final c = _gold.withValues(alpha: alpha);
  for (var a = 0; a < 64; a++) {
    g.px(
      (cx - 0.5 + r * cos(a / 64 * 2 * pi)).round(),
      (cy - 0.5 + r * sin(a / 64 * 2 * pi)).round(),
      c,
    );
  }
}

/// Funkel-Kreuz (Mockup `cross`).
void zeichneFunkelKreuz(Px g, int x, int y, bool an) {
  g.px(x, y, _weiss);
  if (an) {
    g.px(x - 1, y, _goldHell);
    g.px(x + 1, y, _goldHell);
    g.px(x, y - 1, _goldHell);
    g.px(x, y + 1, _goldHell);
  }
}

/// Die sechs Funkel-Kreuze um das Bild (Abstände zur Mitte aus dem Mockup
/// `sternbild-geloest`), in den Himmel geklemmt.
List<(int, int)> sternbildFunkelOrte(SternbildAufgabe a) {
  const orte = [(-24, -41), (26, -43), (-46, 1), (46, -5), (-24, 53), (32, 51)];
  final (mx, my) = sternbildBildMitte(a);
  return [
    for (final (ox, oy) in orte)
      ((mx + ox).clamp(18, 110), (my + oy).clamp(62, 208)),
  ];
}

/// Mitte des Bildes im Himmel: Mitte des Rechtecks um alle Sterne („mittig
/// im Umriss“, 10.3), ganzzahlig, plus der Versatz der Vorlage (bei
/// Spiegelung mit umgedrehtem x), damit das Bild keine Linie berührt.
(int, int) sternbildBildMitte(SternbildAufgabe a) {
  final xs = [for (final s in a.sterne) s.x];
  final ys = [for (final s in a.sterne) s.y];
  final (vx, vy) = a.vorlage.bildVersatz;
  return (
    ((xs.reduce(min) + xs.reduce(max)) / 2).round() + (a.gespiegelt ? -vx : vx),
    ((ys.reduce(min) + ys.reduce(max)) / 2).round() + vy,
  );
}

/// Oben links des Lösungsbildes (ganzzahlig vergrößert, mittig).
(int, int) sternbildBildEcke(SternbildAufgabe a) {
  final (mx, my) = sternbildBildMitte(a);
  return (mx - a.bildBreite ~/ 2, my - a.bildHoehe ~/ 2);
}

void _bild(Px g, SternbildAufgabe a, double alpha) {
  if (alpha <= 0) return;
  g.flush();
  final (x, y) = sternbildBildEcke(a);
  final img = a.bild.sprite.image;
  final f = a.bildFaktor;
  final c = g.canvas;
  c.save();
  if (a.gespiegelt) {
    c.translate(x + img.width * f.toDouble(), y.toDouble());
    c.scale(-f.toDouble(), f.toDouble());
  } else {
    c.translate(x.toDouble(), y.toDouble());
    c.scale(f.toDouble(), f.toDouble());
  }
  c.drawImage(
    img,
    Offset.zero,
    Paint()
      ..filterQuality = FilterQuality.none
      ..color = Color.fromRGBO(0, 0, 0, alpha),
  );
  c.restore();
}

/// Das Schild unter Stern [i] (Kasten; Zahlen setzt die Ansicht als Text).
void zeichneSchildKasten(Px g, SternbildAufgabe a, int i, double dx) {
  final r = a.schildFlaeche(i);
  final x = r.links + dx, y = r.oben;
  if (a.schildArt == SchildArt.wuerfel) {
    g.image(wuerfelSchilder[a.beschriftungen[i] - 1].image, x, y);
  } else {
    final w = r.rechts - r.links, h = r.unten - r.oben;
    g.rect(x, y, w, h, _schildRand);
    g.rect(x + 1, y + 1, w - 2, h - 2, _schildFlaeche);
  }
}

/// Himmel mit Holzrahmen und Hintergrund-Pünktchen.
void zeichneHimmel(Px g) {
  g.rect(
    sternbildHimmelLinks,
    sternbildHimmelOben,
    sternbildHimmelRechts - sternbildHimmelLinks,
    sternbildHimmelUnten - sternbildHimmelOben,
    _holzRand,
  );
  g.rect(
    sternbildHimmelLinks + 2,
    sternbildHimmelOben + 2,
    sternbildHimmelRechts - sternbildHimmelLinks - 4,
    sternbildHimmelUnten - sternbildHimmelOben - 4,
    _himmel,
  );
  for (final (x, y) in sternbildHintergrund) {
    g.px(x, y, _himmelPunkt);
  }
}

/// Das ganze Spielfeld.
void zeichneSternbild(Px g, SternbildAnsicht v) {
  final a = v.aufgabe;
  zeichneHimmel(g);
  // Linien: je Stern die Linie vom vorigen, am Ende die Schlusslinie.
  for (var i = 1; i < a.anzahl; i++) {
    zeichneSternLinie(g, a.sterne[i - 1], a.sterne[i], v.linienAnteil(i));
  }
  if (a.geschlossen && a.anzahl > 2) {
    zeichneSternLinie(g, a.sterne[a.anzahl - 1], a.sterne[0], v.schlussAnteil);
  }
  // Lösungsbild und Funkeln.
  _bild(g, a, v.bildAlpha);
  if (v.bildAlpha > 0) {
    for (final (x, y) in sternbildFunkelOrte(a)) {
      zeichneFunkelKreuz(g, x, y, v.funkeln);
    }
  }
  // Sterne.
  for (var i = 0; i < a.anzahl; i++) {
    final s = a.sterne[i];
    final dx = v.wackelStern == i ? v.wackelDx : 0.0;
    g.image((v.wach(i) ? starAwake : starAsleep).image, s.x - 6 + dx, s.y - 6);
  }
  // Startring (R0–R4): wie im Mockup `sternbild-r0` bleibt er auf Stern 1,
  // bis der letzte Stern verbunden ist (auf dem Lösungsbild liegt er nicht).
  if (v.ring && a.startRing && v.erreicht.last == null) {
    zeichneSternRing(g, a.sterne[0].x, a.sterne[0].y, 9, v.ringPuls);
  }
  // Schilder über allem; blenden beim Lösen aus.
  final sa = v.schildAlpha;
  if (sa <= 0) return;
  g.flush();
  final faded = sa < 1;
  if (faded) {
    g.canvas.saveLayer(
      Rect.fromLTRB(
        sternbildHimmelLinks + 2.0,
        sternbildHimmelOben + 2.0,
        sternbildHimmelRechts - 2.0,
        sternbildHimmelUnten - 2.0,
      ),
      Paint()..color = Color.fromRGBO(0, 0, 0, sa),
    );
  }
  for (var i = 0; i < a.anzahl; i++) {
    zeichneSchildKasten(g, a, i, v.wackelStern == i ? v.wackelDx : 0);
  }
  g.flush();
  if (faded) g.canvas.restore();
}

/// Erklärbild (ux-spec 10.3): drei schlafende Sterne mit Würfelschild 1, 2, 3
/// bei x 34 / 58 / 82 (linke Kante), y 66; eine Goldlinie wächst von 1 zu 2
/// zu 3 und beginnt nach 1,5 s neu. Bei „Animationen entfernen“ steht
/// [zeit] auf 0: alles ist verbunden.
void zeichneSternbildErklaerung(Px g, double zeit) {
  const xs = [34, 58, 82];
  const y = 66;
  final p = zeit == 0 ? 1.5 : zeit % 1.5;
  // Stern k wacht bei 0,3 / 0,6 / 0,9 s auf, die Linie wächst in 0,3 s.
  double anteil(int k) => ((p - (0.3 * k)) / 0.3).clamp(0.0, 1.0);
  for (var k = 1; k < 3; k++) {
    zeichneSternLinie(
      g,
      SternPunkt(xs[k - 1] + 6, y + 6),
      SternPunkt(xs[k] + 6, y + 6),
      anteil(k),
    );
  }
  for (var k = 0; k < 3; k++) {
    final wach = p >= 0.3 * (k + 1);
    g.image((wach ? starAwake : starAsleep).image, xs[k], y);
    g.image(wuerfelSchilder[k].image, xs[k], y + 14);
  }
}
