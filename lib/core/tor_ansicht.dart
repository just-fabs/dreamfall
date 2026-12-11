// Ansicht des Tors (UX-Spec 9.5, Stufe 3c): reine Rechnung ohne Flutter.
// Aus der Zeit seit t = 0 (Zustand der Session, Teil b) und der Zeit seit dem
// Stupser wird abgeleitet, was gezeichnet wird. Die Zeichnung selbst steht in
// `game/components.dart`.

import 'package:dreamfall/audio/sfx.dart' show Sound;
import 'package:dreamfall/core/level_session.dart' show LevelSession;

/// Die vier Bilder des Tor-Sprites.
enum TorBild { zu, bild1, bild2, offen }

/// Farbe des Kristall-Schlosses.
enum SchlossFarbe { grau, weiss, gruen }

/// Zeitplan „Öffnen nach Rätsel 1“ (ms ab t = 0), Tabelle in 9.5.
class TorZeiten {
  const TorZeiten._();

  static const fadenStart = 150.0;
  static const fadenEnde = 750.0;

  /// Abstand der fünf Funkel-Kreuze im Lichtfaden: Kreuz k startet bei
  /// 150 + 40·k ms.
  static const fadenAbstand = 40.0;
  static const fadenAnzahl = 5;

  /// Flugzeit eines Funkel-Kreuzes: Die Kreuze kommen bei 590, 630, 670, 710
  /// und 750 ms an; jedes verschwindet erst beim Ankommen (UX-Korrektur
  /// Stufe 3).
  static const fadenFlug = 440.0;

  static const blitz = fadenEnde;
  static const blitzDauer = 100.0;
  static const gruen = 850.0;
  static const bild1 = 1000.0;
  static const bild2 = 1200.0;

  /// Eine Quelle für die Öffnungszeit: [LevelSession] (RG-08).
  static const offen = LevelSession.torOffenNormalMs;

  /// Bei „Animationen entfernen“ geschieht alles in einem Schritt.
  static const offenRuhig = LevelSession.torOffenKurzMs;

  static const funkelEnde = 1900.0;
  static const funkelAnzahl = 3;
  static const funkelStaffel = 100.0;
  static const funkelDauer = 300.0;
  static const funkelHub = 8;

  /// Ein Ton je Zeitpunkt: `pling` bei 750, `door` bei 1000.
  static const plingMs = blitz;
  static const doorMs = bild1;
}

/// Stupser (Spec „Vor dem geschlossenen Tor“).
class StupserZeiten {
  const StupserZeiten._();

  static const wackelBilder = [-1, 1, -1, 1];
  static const wackelBildMs = 60.0;
  static const leuchtMs = 200.0;
  static const leuchtPauseMs = 100.0;
  static const leuchtRuhigMs = 400.0;

  /// Ende der längeren der beiden Bewegungen.
  static double dauer({required bool ruhig}) =>
      ruhig ? leuchtRuhigMs : 2 * leuchtMs + leuchtPauseMs;
}

/// Was beim Öffnen und Stupsen zu sehen ist.
class TorAnsicht {
  const TorAnsicht({
    required this.bild,
    required this.schlossSichtbar,
    required this.schlossFarbe,
    required this.laternenAn,
    required this.faden,
    required this.funkeln,
    required this.wackelDx,
    required this.schlossUmriss,
  });

  final TorBild bild;
  final bool schlossSichtbar;
  final SchlossFarbe schlossFarbe;
  final bool laternenAn;

  /// Fortschritt (0…1) jedes Funkel-Kreuzes im Lichtfaden, das gerade fliegt.
  final List<double> faden;

  /// Fortschritt (0…1) jedes aufsteigenden Funkel-Kreuzes (Index = Nummer).
  final Map<int, double> funkeln;

  /// Versatz des Tors in Pixeln (Wackeln).
  final int wackelDx;

  /// Der Umriss des Schlosses leuchtet gold.
  final bool schlossUmriss;

  /// [ms]: Zeit seit t = 0, `null` solange das Tor zu ist. [offenMs]: Zeit
  /// seit dem Moment „offen“ (für das Funkeln bis 1900), sonst `null`.
  /// [stupserMs]: Zeit seit dem Stupser, `null` ohne Stupser.
  factory TorAnsicht.von({
    required double? ms,
    double? offenMs,
    double? stupserMs,
    required bool ruhig,
  }) {
    final t = ms;
    final offenAb = ruhig ? TorZeiten.offenRuhig : TorZeiten.offen;
    final offen = t != null && t >= offenAb;

    TorBild bild;
    SchlossFarbe farbe;
    bool schloss;
    if (ruhig) {
      bild = offen ? TorBild.offen : TorBild.zu;
      farbe = offen ? SchlossFarbe.gruen : SchlossFarbe.grau;
      schloss = !offen;
    } else if (t == null || t < TorZeiten.blitz) {
      bild = TorBild.zu;
      farbe = SchlossFarbe.grau;
      schloss = true;
    } else {
      farbe = t < TorZeiten.blitz + TorZeiten.blitzDauer
          ? SchlossFarbe.weiss
          : SchlossFarbe.gruen;
      if (t < TorZeiten.bild1) {
        bild = TorBild.zu;
        schloss = true;
      } else if (t < TorZeiten.bild2) {
        bild = TorBild.bild1;
        schloss = true; // Bild 1: das Schloss ist noch zu sehen
      } else if (t < TorZeiten.offen) {
        bild = TorBild.bild2;
        schloss = false; // ab Bild 2 nicht mehr
      } else {
        bild = TorBild.offen;
        schloss = false;
      }
    }

    final faden = <double>[];
    if (!ruhig &&
        t != null &&
        t >= TorZeiten.fadenStart &&
        t < TorZeiten.fadenEnde) {
      for (var k = 0; k < TorZeiten.fadenAnzahl; k++) {
        final p =
            (t - TorZeiten.fadenStart - k * TorZeiten.fadenAbstand) /
            TorZeiten.fadenFlug;
        if (p >= 0 && p < 1) faden.add(p);
      }
    }

    final funkeln = <int, double>{};
    if (!ruhig && offenMs != null) {
      for (var k = 0; k < TorZeiten.funkelAnzahl; k++) {
        final q =
            (offenMs - k * TorZeiten.funkelStaffel) / TorZeiten.funkelDauer;
        if (q >= 0 && q < 1) funkeln[k] = q;
      }
    }

    var dx = 0;
    var umriss = false;
    final s = stupserMs;
    if (s != null && bild == TorBild.zu && s >= 0) {
      if (ruhig) {
        umriss = s < StupserZeiten.leuchtRuhigMs;
      } else {
        final i = s ~/ StupserZeiten.wackelBildMs;
        if (i < StupserZeiten.wackelBilder.length) {
          dx = StupserZeiten.wackelBilder[i];
        }
        umriss =
            s < StupserZeiten.leuchtMs ||
            (s >= StupserZeiten.leuchtMs + StupserZeiten.leuchtPauseMs &&
                s < 2 * StupserZeiten.leuchtMs + StupserZeiten.leuchtPauseMs);
      }
    }

    return TorAnsicht(
      bild: bild,
      schlossSichtbar: schloss,
      schlossFarbe: farbe,
      laternenAn: offen,
      faden: faden,
      funkeln: funkeln,
      wackelDx: dx,
      schlossUmriss: umriss,
    );
  }
}

/// Töne beim Öffnen: `pling` einmal beim Überschreiten von 750 ms, `door`
/// einmal bei 1000 ms. Nie `wrong`. [vorher] und [jetzt] sind die Zeiten
/// zweier Bilder in ms ab t = 0 (`null` = Tor noch zu).
List<Sound> torToene(double? vorher, double? jetzt) {
  if (jetzt == null) return const [];
  final von = vorher ?? -1;
  return [
    if (von < TorZeiten.plingMs && jetzt >= TorZeiten.plingMs) Sound.pling,
    if (von < TorZeiten.doorMs && jetzt >= TorZeiten.doorMs) Sound.door,
  ];
}
