// Zeichnen für Spiegelbild (ux-spec 10.2, Mockup `spiegel-r0`, `spiegel-r5`):
// Vorlage oben, Ufer, Teich unten. Reines Zeichnen auf der Px-Ebene (ganze
// Bühnen-Pixel, `Px.rect` rundet ab), ohne Zustand. Die Maße kommen aus dem
// freigegebenen Mockup (`spiegel()` im Mockup-Skript), nicht aus eigener
// Lesart.

import 'dart:math' show max;

import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:flutter/painting.dart' show Rect;

/// Fuge zwischen zwei Feldern (Bühnen-px).
const spiegelFuge = 2.0;

/// Spielfeld-Fenster im Pergament (ux-spec 10.0): x 12–116, y 56–214.
const spiegelFeldX = 12.0;
const spiegelFeldY = 56.0;
const spiegelFeldBreite = 104.0;
const spiegelFeldHoehe = 158.0;

/// Ufer: 4 px Gras, 2 px Wasserkante, zwischen den zwei Rahmen.
const spiegelUfer = 6.0;

/// Eine Welle läuft in 500 ms von oben nach unten (ux-spec 10.2).
const spiegelWelleDauer = 0.5;

/// Ein Feld, das die Hilfe setzt (ux-spec 10.2: je 120 ms).
const spiegelHilfeSchritt = 0.12;

final _holzRand = hex('#74492a');
final _holz = hex('#8d6136');
final _leerVorlage = hex('#efdcb1');
final _leerVorlageRand = hex('#c9a873');
final _gras = hex('#5fa872');
final _grasHell = hex('#89cb91');
final _grasDunkel = hex('#3f8a55');
final _wasserRand = hex('#3f7fa8');
final _wasser = hex('#7fc8f0');
final _wasserHell = hex('#b7e3fa');
final _kringel = hex('#b7e3fa');
final _goldHell = hex('#fff6c2');
final _orange = hex('#ff9a5c');
final _orangeHell = hex('#ffc49a');

/// Lage von Vorlage, Ufer und Teich für ein Raster. Alle Maße in Bühnen-px.
///
/// Gezeichnet wird wie im Mockup (Felder 22 bzw. 17, Fuge 2). Reicht der
/// Bühnen-Maßstab nicht für 48 dp je Teich-Feld (Mockup und Spec rechnen mit
/// 2,67; auf einem Handy mit 412 dp Breite ist er 2,29), wachsen die Felder
/// auf [mindestSchritt] − Fuge, und das Pergament wächst mit
/// ([breiteExtra], [hoeheExtra]), wie bei den anderen Spielen (R4a-02).
class SpiegelLayout {
  SpiegelLayout(this.spalten, this.reihen, {double mindestSchritt = 0}) {
    final nenn = (reihen <= 3 ? 22.0 : 17.0) + spiegelFuge;
    schritt = max(nenn, mindestSchritt);
    feld = schritt - spiegelFuge;
    breite = spalten * schritt - spiegelFuge;
    hoehe = reihen * schritt - spiegelFuge;
    breiteExtra = max(0, ((breite + 6 - 102) / 2).ceil());
    final block = 2 * (hoehe + 2) + spiegelUfer;
    hoeheExtra = max(0, (block - spiegelFeldHoehe).ceil());
    // Raster mittig, unabhängig von der Zusatzbreite (sie wächst je Seite).
    x0 = spiegelFeldX + ((spiegelFeldBreite - breite) / 2).floorToDouble();
    // Block: Rahmen + Raster, Ufer, Rahmen + Raster; mittig im Spielfeld.
    oben =
        spiegelFeldY +
        ((spiegelFeldHoehe + hoeheExtra - block) / 2).floorToDouble();
  }

  /// [mindestSchritt]: kleinste Kante einer Trefferfläche in Bühnen-px
  /// (`mindestTreffer(s)`); 0 = nur die Maße des Mockups.
  factory SpiegelLayout.fuer(SpiegelRang r, {double mindestSchritt = 0}) =>
      SpiegelLayout(r.spalten, r.reihen, mindestSchritt: mindestSchritt);

  final int spalten;
  final int reihen;

  /// Kante eines Feldes: im Mockup 22 bei höchstens 3 Reihen, sonst 17.
  late final double feld;

  /// Abstand von Feld zu Feld (Feld + Fuge) = Kante der Trefferfläche.
  late final double schritt;
  late final double breite;
  late final double hoehe;

  /// Das Pergament muss je Seite so viele Bühnen-px breiter sein.
  late final int breiteExtra;

  /// Das Pergament muss so viele Bühnen-px höher sein.
  late final int hoeheExtra;

  /// Linke Kante des ersten Feldes.
  late final double x0;

  /// Obere Kante des Vorlagen-Rahmens.
  late final double oben;

  /// Obere Kante des Ufers (= unter dem Vorlagen-Rahmen).
  double get uferY => oben + hoehe + 2;

  /// Obere Kante des Teich-Rahmens.
  double get teichY => uferY + spiegelUfer;

  /// Linke Kante von Ufer und Teich (Mockup: 13, je Seite [breiteExtra] mehr).
  double get teichX => 13.0 - breiteExtra;

  /// Breite von Ufer und Teich (Mockup: 102).
  double get teichBreite => 102.0 + 2 * breiteExtra;

  /// Gezeichnetes Feld [i] der Vorlage (Index = Reihe · Spalten + Spalte).
  Rect vorlageFeld(int i) => Rect.fromLTWH(
    x0 + (i % spalten) * schritt,
    oben + 1 + (i ~/ spalten) * schritt,
    feld,
    feld,
  );

  /// Gezeichnetes Feld [i] des Teichs.
  Rect teichFeld(int i) => Rect.fromLTWH(
    x0 + (i % spalten) * schritt,
    teichY + 1 + (i ~/ spalten) * schritt,
    feld,
    feld,
  );

  /// Trefferfläche des Teich-Feldes [i]: das Feld plus die halbe Fuge
  /// ringsum (ux-spec 10.0). Nachbarn stoßen genau aneinander, keine
  /// Überlappung, kein toter Streifen dazwischen.
  Rect teichTreffer(int i) => teichFeld(i).inflate(spiegelFuge / 2);

  /// Der Teich als Ganzes (Rand und Wasser).
  Rect get teich => Rect.fromLTWH(teichX, teichY, teichBreite, hoehe + 2);
}

/// Ein Feld „an“ (Stern oder Mond), wie in der Vorlage; [wasser]: unten
/// 1 px Wellenlinie `#fff6c2` (nur im Teich).
void zeichneSpiegelFeldAn(
  Px g,
  double x,
  double y,
  double f,
  SpiegelFeld art, {
  bool wasser = false,
  bool blitz = false,
}) {
  final mond = art == SpiegelFeld.mond;
  g.rect(x, y, f, f, mond ? _orange : goldC);
  g.rect(x, y, f, 1, mond ? _orangeHell : _goldHell);
  if (blitz) g.rect(x + 1, y + 1, f - 2, f - 2, _goldHell);
  final o = ((f - 5) / 2).floorToDouble();
  glyph(
    g,
    mond ? spiegelMondGlyph : spiegelSternGlyph,
    x + o,
    y + o,
    '#2b1c12',
  );
  if (wasser) {
    for (var i = 2.0; i < f - 2; i += 2) {
      g.px(x + i, y + f - 2, _goldHell);
    }
  }
}

/// Was die Zeichnung vom Spielzustand braucht.
class SpiegelAnsicht {
  const SpiegelAnsicht({
    required this.layout,
    required this.vorlage,
    required this.teich,
    this.wackelDx,
    this.welleSeit,
    this.goldRahmen = false,
  });

  final SpiegelLayout layout;
  final List<SpiegelFeld> vorlage;

  /// So, wie der Teich jetzt aussieht (bei der Hilfe der Zwischenstand).
  final List<SpiegelFeld> teich;

  /// Waagerechter Versatz je Teich-Feld (Wackeln); `null` = keiner.
  final double Function(int i)? wackelDx;

  /// Sekunden seit dem Lösen; `null` = keine Welle.
  final double? welleSeit;

  /// Hilfe: Goldrahmen 2 px um den Teich.
  final bool goldRahmen;
}

/// Zeichnet Vorlage, Ufer und Teich.
void zeichneSpiegel(Px g, SpiegelAnsicht a) {
  final l = a.layout;
  final gw = l.breite, gh = l.hoehe;
  // Vorlage (Holz, Fugen zeigen das Holz).
  g.rect(l.x0 - 1, l.oben, gw + 2, gh + 2, _holzRand);
  g.rect(l.x0, l.oben + 1, gw, gh, _holz);
  for (var i = 0; i < l.spalten * l.reihen; i++) {
    final r = l.vorlageFeld(i);
    final f = a.vorlage[i];
    if (f == SpiegelFeld.leer) {
      g.rect(r.left, r.top, l.feld, l.feld, _leerVorlageRand);
      g.rect(r.left + 1, r.top + 1, l.feld - 2, l.feld - 2, _leerVorlage);
    } else {
      zeichneSpiegelFeldAn(g, r.left, r.top, l.feld, f);
    }
  }
  // Ufer: Gras und Wasserkante über die ganze Breite.
  final uy = l.uferY;
  final tx = l.teichX, tb = l.teichBreite, e = l.breiteExtra;
  g.rect(tx, uy, tb, 4, _gras);
  g.rect(tx, uy, tb, 1, _grasHell);
  for (var i = 0; i < 9; i++) {
    g.px(16 - e + i * (11 + 2 * e / 8), uy + 1 + (i & 1), _grasDunkel);
  }
  g.rect(tx, uy + 4, tb, 2, _wasserRand);
  // Teich: Rand, Wasser, Kringel.
  final py = l.teichY;
  g.rect(tx, py, tb, gh + 2, _wasserRand);
  g.rect(tx + 1, py + 1, tb - 2, gh, _wasser);
  for (final (kx, ky) in [
    (20.0 - e, py + 4),
    (104.0 + e, py + 10),
    (22.0 - e, py + gh - 6),
    (106.0 + e, py + gh - 10),
  ]) {
    g.rect(kx, ky, 3, 1, _kringel);
  }
  final w = a.welleSeit;
  for (var i = 0; i < l.spalten * l.reihen; i++) {
    final r = l.teichFeld(i);
    final dx = a.wackelDx?.call(i) ?? 0;
    final f = a.teich[i];
    // Welle: Reihe r blitzt im Fenster [r · T/R, (r + 1) · T/R).
    var blitz = false;
    if (w != null) {
      final reihe = i ~/ l.spalten;
      final slot = spiegelWelleDauer / l.reihen;
      blitz = w >= reihe * slot && w < (reihe + 1) * slot;
    }
    if (f == SpiegelFeld.leer) {
      g.rect(r.left + dx, r.top, l.feld, l.feld, _wasserRand);
      g.rect(
        r.left + dx + 1,
        r.top + 1,
        l.feld - 2,
        l.feld - 2,
        blitz ? _goldHell : _wasserHell,
      );
    } else {
      zeichneSpiegelFeldAn(
        g,
        r.left + dx,
        r.top,
        l.feld,
        f,
        wasser: true,
        blitz: blitz,
      );
    }
  }
  if (a.goldRahmen) {
    // 2 px außen um den Teich (x 11–117, endet vor der Trennlinie y 216).
    g.rect(tx - 2, py - 2, tb + 4, 2, goldC);
    g.rect(tx - 2, py + gh + 2, tb + 4, 2, goldC);
    g.rect(tx - 2, py, 2, gh + 2, goldC);
    g.rect(tx + tb, py, 2, gh + 2, goldC);
  }
}

/// Erklärbild (ux-spec 10.2): Vorlage 2 × 2 mit Feldern 10 × 10 bei (53, 60),
/// mittig im 128 px breiten Bild (K1; die Spec nannte 44), ein Stern-Feld oben links, Ufer, Teich 2 × 2 darunter; unten links geht
/// das Feld alle 600 ms an und aus. [zeit] steht bei „Animationen
/// entfernen“ still (dann ist das Feld an).
void zeichneSpiegelErklaerung(Px g, double zeit) {
  const f = 10.0, x0 = 53.0, y0 = 60.0, b = 2 * f + spiegelFuge;
  final an = zeit == 0 || (zeit / 0.6).floor().isEven;
  void raster(double y, bool wasser, List<bool> felder) {
    g.rect(x0 - 1, y, b + 2, b + 2, wasser ? _wasserRand : _holzRand);
    g.rect(x0, y + 1, b, b, wasser ? _wasser : _holz);
    for (var i = 0; i < 4; i++) {
      final x = x0 + (i % 2) * (f + spiegelFuge);
      final yy = y + 1 + (i ~/ 2) * (f + spiegelFuge);
      if (felder[i]) {
        zeichneSpiegelFeldAn(g, x, yy, f, SpiegelFeld.stern, wasser: wasser);
      } else if (wasser) {
        g.rect(x, yy, f, f, _wasserRand);
        g.rect(x + 1, yy + 1, f - 2, f - 2, _wasserHell);
      } else {
        g.rect(x, yy, f, f, _leerVorlageRand);
        g.rect(x + 1, yy + 1, f - 2, f - 2, _leerVorlage);
      }
    }
  }

  raster(y0, false, [true, false, false, false]);
  final uy = y0 + b + 2;
  g.rect(x0 - 1, uy, b + 2, 3, _gras);
  g.rect(x0 - 1, uy, b + 2, 1, _grasHell);
  g.rect(x0 - 1, uy + 3, b + 2, 1, _wasserRand);
  raster(uy + 4, true, [false, false, an, false]);
}
