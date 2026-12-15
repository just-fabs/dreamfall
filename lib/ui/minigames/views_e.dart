// Was passt nicht? (ux-spec 10.4): 4 bis 6 Bildkarten, Fortschritt, Tippen auf
// das eine Bild, das anders ist. Baut auf den gemeinsamen Bausteinen aus
// `bildkarten.dart` auf.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/minigames/bildkarten.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/passt_nicht_zeichnen.dart';
import 'package:flutter/widgets.dart';

/// Nach der richtigen Karte bis zur nächsten Aufgabe (ux-spec 10.4).
const wpnWeiterNach = 0.8;

/// Wie lange die Lösung nach der Hilfe steht (ux-spec 10.0, MG2-0-05).
const wpnHilfeStehen = 1.0;

class WasPasstNichtView extends MinigameView {
  const WasPasstNichtView({
    super.key,
    required super.puzzle,
    required super.scale,
    required super.onSolved,
    required super.onFailed,
    super.topInset,
    super.bottomInset,
    super.buddy,
    super.onPause,
    super.hilfen,
    super.hilfenMax,
    super.onHilfeGenutzt,
  });

  @override
  State<WasPasstNichtView> createState() => WasPasstNichtViewState();
}

class WasPasstNichtViewState
    extends MinigameViewState<WasPasstNichtPuzzle, WasPasstNichtView> {
  /// Zeit des falschen Tipps je Karte (Wackeln).
  final Map<int, double> _wackelAb = {};
  int? _gedrueckt;
  double? _weiterAm;
  double? _nickAb;
  double? _hilfeAb;

  @override
  bool get helpBlocked => _weiterAm != null;

  /// Nach der letzten Aufgabe zeigt die Lösung 0,8 s (wie bei Schattenbilder),
  /// nach der Hilfe 1 s; dann „Geschafft!“.
  @override
  double get loesungsPause => p.mitHilfe ? wpnHilfeStehen : wpnWeiterNach;

  @override
  void onHintApplied() {
    _weiterAm = null;
    _hilfeAb = t;
  }

  @override
  void onTick(double t) {
    final w = _weiterAm;
    if (w != null && t >= w) {
      _weiterAm = null;
      if (p.weiter()) {
        setState(() {
          _wackelAb.clear();
          _gedrueckt = null;
          _nickAb = null;
        });
      }
    }
  }

  void _tippe(int i) {
    if (intro || finished || breathing || helperStart != null) return;
    switch (p.tippe(i)) {
      case WpnTipp.nichts:
        return;
      case WpnTipp.falsch:
        _wackelAb[i] = t;
        Sfx.play(Sound.tap);
        changed(wrongKey: i);
      case WpnTipp.richtig:
        _nickAb = t;
        Sfx.play(Sound.tap);
        if (p.solved) {
          Sfx.play(Sound.pling);
          changed();
        } else {
          _weiterAm = t + wpnWeiterNach;
          changed(sound: Sound.pling);
        }
    }
  }

  /// Waagerechte Verschiebung der Karte [i] (Wackeln nach falschem Tipp).
  double wackelDx(int i) {
    final w = _wackelAb[i];
    return w == null ? 0 : wackelVersatz(t - w);
  }

  /// Senkrechte Verschiebung der Karte [i]: die anderen nicken nach „richtig“,
  /// die richtige hüpft bei der Hilfe zweimal 2 px.
  double dyVon(int i) {
    final h = _hilfeAb;
    if (p.karte(i) == WpnKartenZustand.richtig) {
      return h == null ? 0 : wpnHupfVersatz(t - h);
    }
    final n = _nickAb;
    if (n == null || !p.aufgabeGeloest) return 0;
    return nickVersatz(t - n);
  }

  BildKartenZustand _zustand(int i) => switch (p.karte(i)) {
    WpnKartenZustand.weggelegt => BildKartenZustand.weggelegt,
    WpnKartenZustand.richtig => BildKartenZustand.richtig,
    WpnKartenZustand.offen =>
      _gedrueckt == i ? BildKartenZustand.gedrueckt : BildKartenZustand.normal,
  };

  /// Fertige Quadrate: die gerade gelöste Aufgabe zählt erst nach dem Wechsel
  /// zur nächsten (nach 800 ms), nach der letzten und nach der Hilfe sofort.
  int get fertig =>
      p.aufgabeGeloest && !p.solved ? p.fortschritt - 1 : p.fortschritt;

  /// Name der Karte für TalkBack (ux-spec 10.4: „Karte: zwei Enten, schauen
  /// nach rechts“) mit Zustand (MG2-0-14).
  String kartenName(int i) {
    final b = wpnKartenBeschreibung(p.aufgabe.karten[i]);
    return switch (_zustand(i)) {
      BildKartenZustand.weggelegt => 'Karte: $b, weggelegt',
      BildKartenZustand.richtig => 'Karte: $b, richtig',
      _ => 'Karte: $b',
    };
  }

  @override
  void paintGame(Px g, double zeit) {
    final a = p.aufgabe;
    final n = a.karten.length;
    final plaetze = wpnKartenPlaetze(n);
    final h = wpnKartenHoehe(n);
    for (var i = 0; i < n; i++) {
      zeichneWpnKarte(
        g,
        a.karten[i],
        plaetze[i].$1,
        plaetze[i].$2,
        h,
        _zustand(i),
        dx: wackelDx(i),
        dy: dyVon(i),
      );
    }
    zeichneFortschritt(g, fertig: fertig, laufend: !p.solved);
  }

  @override
  List<Widget> controls(Stage st) {
    final a = p.aufgabe;
    final n = a.karten.length;
    final plaetze = wpnKartenPlaetze(n);
    final h = wpnKartenHoehe(n);
    return [
      st.at(
        54,
        57,
        19,
        5,
        IgnorePointer(
          child: Semantics(
            label: fortschrittName(min(p.aufgabeNr + 1, 3)),
            child: const SizedBox.expand(key: ValueKey('passt-fortschritt')),
          ),
        ),
      ),
      for (var i = 0; i < n; i++)
        bildKarteFlaeche(
          st,
          key: ValueKey('passt-karte-$i'),
          x: plaetze[i].$1,
          y: plaetze[i].$2,
          breite: wpnKarteBreite,
          hoehe: h,
          name: kartenName(i),
          tippbar: p.kannTippen(i) && !finished,
          beimTippen: () => _tippe(i),
          beimDruecken: (d) {
            if (!p.kannTippen(i)) return;
            setState(
              () => _gedrueckt = d ? i : (_gedrueckt == i ? null : _gedrueckt),
            );
          },
        ),
      // Messpunkte: das Rechteck jedes Bildes auf jeder Karte (für Tests).
      for (var i = 0; i < n; i++)
        for (final (j, r) in wpnBildRechtecke(
          a.karten[i],
          plaetze[i].$1,
          plaetze[i].$2,
          h,
        ).indexed)
          st.at(
            r.left,
            r.top,
            r.width,
            r.height,
            IgnorePointer(
              child: SizedBox.expand(key: ValueKey('passt-bild-$i-$j')),
            ),
          ),
    ];
  }
}
