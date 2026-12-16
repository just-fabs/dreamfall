import 'dart:ui' show Rect;

import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/ui/minigames/passt_nicht_zeichnen.dart';
import 'package:dreamfall/ui/minigames/schatten_zeichnen.dart';

/// Rechtecke von Bildern im Spiel, in Bühnen-Pixeln, aus den öffentlichen
/// Zeichen-Funktionen des Spiels gerechnet (RN1-04). Früher legte die
/// Ansicht dafür unsichtbare Messpunkte in den Widget-Baum (`schatten-bild`,
/// `passt-bild-i-j`); die gibt es nicht mehr.

/// Der Schatten der laufenden Aufgabe (Schattenbilder).
Rect schattenBildBuehne(SchattenPuzzle p) {
  final m = p.aufgabe.schatten;
  final (x, y) = schattenOrt(m);
  return Rect.fromLTWH(x, y, m.breite * 3.0, m.hoehe * 3.0);
}

/// Bild [j] auf Karte [i] der laufenden Aufgabe (Was passt nicht?).
Rect wpnBildBuehne(WasPasstNichtPuzzle p, int i, int j) =>
    wpnBilderBuehne(p, i)[j];

/// Alle Bilder auf Karte [i].
List<Rect> wpnBilderBuehne(WasPasstNichtPuzzle p, int i) {
  final n = p.aufgabe.karten.length;
  final plaetze = wpnKartenPlaetze(n);
  return wpnBildRechtecke(
    p.aufgabe.karten[i],
    plaetze[i].$1,
    plaetze[i].$2,
    wpnKartenHoehe(n),
  );
}
