// Schattenbilder (ux-spec 10.1): Wand mit Nachtlicht, Schatten, 3 bis 5
// Bildkarten, Fortschritt, Wölkchen `schatten_aha`.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/hud.dart' show pixelText;
import 'package:dreamfall/ui/minigames/bildkarten.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/schatten_zeichnen.dart';
import 'package:flutter/widgets.dart';

/// Dauer, in der der Schatten zum Bild wird (ux-spec 10.1).
const schattenBildDauer = 0.4;

/// Nach der richtigen Karte bis zur nächsten Aufgabe (ux-spec 10.1).
const schattenWeiterNach = 0.8;

/// Wie lange die gelöste Lage nach der Hilfe steht (ux-spec 10.0, MG2-0-05).
const schattenHilfeStehen = 1.0;

/// Wie lange das Wölkchen steht (ux-spec 10.1).
const schattenWolkeDauer = 2.0;

/// Text des Wölkchens: fest zweizeilig.
const schattenWolkenText = 'Siehst du? Es war\nnur ein Schatten!';

/// Das Wölkchen: x 10–117, y 37–61 (ux-spec 10.1 „Lage des Wölkchens“).
const schattenWolkeRect = (10.0, 37.0, 108.0, 25.0);

class SchattenView extends MinigameView {
  const SchattenView({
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
  State<SchattenView> createState() => SchattenViewState();
}

class SchattenViewState extends MinigameViewState<SchattenPuzzle, SchattenView> {
  /// `erklaerungen[schatten]` beim Öffnen. „Los!“ zählt hoch, bevor das
  /// Rätsel gelöst wird; beim Lösen gilt also Zähler + 1 (Karte 4,
  /// `schattenAhaZeigen`).
  int _zaehler = 0;

  /// Zeit, ab der Ziel j farbig wird (je Ziel; R6: erst das erste).
  final Map<int, double> _farbigAb = {};

  /// Zeit des falschen Tipps je Karte (Wackeln).
  final Map<int, double> _wackelAb = {};
  int? _gedrueckt;
  double? _weiterAm;
  double? _hilfeAb;
  double? _wolkeBis;
  bool _aha = false;

  @override
  void initState() {
    super.initState();
    _zaehler = ErklaerungKontext.lesen(context)?.zaehler ?? 0;
  }

  /// Zeigt dieses Rätsel das Wölkchen und die Stimme `schatten_aha`?
  bool get ahaGeplant => schattenAhaZeigen(_zaehler + 1);

  /// Ist das Wölkchen gerade zu sehen? Für Tests und die Zeichnung.
  bool get wolkeSichtbar {
    final bis = _wolkeBis;
    return bis != null && time.value < bis;
  }

  @override
  String get titel => wolkeSichtbar ? '' : super.titel;

  @override
  bool get helpBlocked => _weiterAm != null;

  @override
  double get loesungsPause => ahaGeplant
      ? schattenWolkeDauer
      : (p.mitHilfe ? schattenHilfeStehen : schattenWeiterNach);

  @override
  bool get lobSelbst => _aha;

  @override
  void beiGeloest() {
    if (!ahaGeplant) return;
    _aha = true;
    _wolkeBis = t + schattenWolkeDauer;
    // Stimme VOR dem Lob, in einer Kette: nichts unterbricht sie, und sie
    // wird beim Schließen des Rätsels nicht abgebrochen.
    markiereAbschlussSprache();
    final ohneHilfe = !p.mitHilfe;
    Sprache.sageKette(
      [
        VoiceLine.schattenAha,
        LobWaehler.geteilt.naechstes(),
        if (ohneHilfe) VoiceLine.lobOhneHilfe,
      ],
      pausenMs: [300, if (ohneHilfe) 300],
    );
  }

  @override
  void onHintApplied() {
    _weiterAm = null;
    final a = p.aufgabe;
    for (var j = 0; j < a.ziele.length; j++) {
      _farbigAb[j] ??= t;
    }
    _hilfeAb = t;
  }

  @override
  void onTick(double t) {
    final w = _weiterAm;
    if (w != null && t >= w) {
      _weiterAm = null;
      if (p.weiter()) {
        setState(() {
          _farbigAb.clear();
          _wackelAb.clear();
          _gedrueckt = null;
        });
      }
    }
  }

  void _tippe(int i) {
    if (intro || finished || breathing || helperStart != null) return;
    final a = p.aufgabe;
    switch (p.tippe(i)) {
      case SchattenTipp.nichts:
        return;
      case SchattenTipp.falsch:
        _wackelAb[i] = t;
        Sfx.play(Sound.tap);
        changed(wrongKey: i);
      case SchattenTipp.richtig:
        _farbigAb[a.ziele.indexOf(a.karten[i])] = t;
        Sfx.play(Sound.tap);
        if (p.solved) {
          Sfx.play(Sound.pling);
          changed();
        } else {
          if (p.aufgabeGeloest) _weiterAm = t + schattenWeiterNach;
          changed(sound: Sound.pling);
        }
    }
  }

  /// 0 = Schatten, 1 = farbiges Bild, für Ziel [j].
  double farbigK(int j) {
    final a = p.aufgabe;
    final ab = _farbigAb[j];
    if (ab == null) {
      return p.karte(a.karten.indexOf(a.ziele[j])) == SchattenKarte.richtig
          ? 1
          : 0;
    }
    if (animationenAus) return 1;
    return ((t - ab) / schattenBildDauer).clamp(0.0, 1.0);
  }

  /// Waagerechte Verschiebung der Karte [i] (Wackeln nach falschem Tipp).
  double wackelDx(int i) {
    final w = _wackelAb[i];
    return w == null ? 0 : wackelVersatz(t - w);
  }

  /// Senkrechte Verschiebung der richtigen Karten bei der Hilfe: hüpft 2 px
  /// in 300 ms.
  double hupfDy(int i) {
    final h = _hilfeAb;
    if (h == null ||
        animationenAus ||
        p.karte(i) != SchattenKarte.richtig) {
      return 0;
    }
    final s = (t - h) / 0.3;
    return s >= 0 && s < 1 ? -(2 * sin(pi * s)).round().toDouble() : 0;
  }

  /// Flammenbild des Nachtlichts zur Zierzeit [zeit]: 0 oder 1, alle 300 ms
  /// der Wechsel; bei „Animationen entfernen“ immer 0.
  int flammenBild(double zeit) =>
      !animationenAus && (zeit / 0.3).floor().isOdd ? 1 : 0;

  /// Funkeln die Kreuze? (Aufgabe gelöst, Animationen an.)
  bool get funkelt => p.aufgabeGeloest && !animationenAus;

  BildKartenZustand _zustand(int i) => switch (p.karte(i)) {
    SchattenKarte.weggelegt => BildKartenZustand.weggelegt,
    SchattenKarte.richtig => BildKartenZustand.richtig,
    SchattenKarte.offen =>
      _gedrueckt == i ? BildKartenZustand.gedrueckt : BildKartenZustand.normal,
  };

  /// Umriss der laufenden Aufgabe (einmal je Aufgabe berechnet).
  SchattenMaske get _schatten {
    if (_maskeNr != p.aufgabeNr || _maskeAufgabe != p.aufgabe) {
      _maskeNr = p.aufgabeNr;
      _maskeAufgabe = p.aufgabe;
      _maske = p.aufgabe.schatten;
    }
    return _maske!;
  }

  int _maskeNr = -1;
  SchattenAufgabe? _maskeAufgabe;
  SchattenMaske? _maske;

  /// Fertige Quadrate: die gerade gelöste Aufgabe zählt erst nach dem
  /// Wechsel zur nächsten (ux-spec 10.1: „nach 800 ms … ein Quadrat mehr“),
  /// nach dem letzten Tipp und nach der Hilfe sofort.
  int get fertig =>
      p.aufgabeGeloest && !p.solved ? p.fortschritt - 1 : p.fortschritt;

  @override
  void paintGame(Px g, double zeit) {
    final a = p.aufgabe;
    zeichneWand(g, hell: p.aufgabeGeloest);
    zeichneNachtlicht(g, flammenBild(zeit));
    zeichneSchatten(g, a, _schatten, [
      for (var j = 0; j < a.ziele.length; j++) farbigK(j),
    ]);
    if (funkelt) zeichneFunkeln(g, zeit);

    final plaetze = bildKartenPlaetze(a.karten.length);
    for (var i = 0; i < a.karten.length; i++) {
      final z = _zustand(i);
      zeichneBildKarte(
        g,
        plaetze[i].$1,
        plaetze[i].$2,
        a.karten[i].sprite,
        z,
        dx: wackelDx(i),
        dy: hupfDy(i),
      );
    }
    zeichneFortschritt(g, fertig: fertig, laufend: !p.solved);

    if (wolkeSichtbar) {
      final (x, y, w, h) = schattenWolkeRect;
      g.rect(x, y, w, h, inkC);
      g.rect(x + 1, y + 1, w - 2, h - 2, beigeC);
      g.rect(x + 1, y + 1, w - 2, 1, hex('#ffffff'));
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final a = p.aufgabe;
    final plaetze = bildKartenPlaetze(a.karten.length);
    final wolke = wolkeSichtbar;
    return [
      // Tipp auf die Wand: nichts.
      st.at(
        13,
        64,
        102,
        69,
        Semantics(
          label: 'Schatten an der Wand',
          child: GestureDetector(
            key: const ValueKey('schatten-wand'),
            behavior: HitTestBehavior.opaque,
            onTap: () {},
          ),
        ),
      ),
      // Der Schatten (nur als Messpunkt für Tests; Tippen geht an die Wand).
      st.at(
        schattenOrt(_schatten).$1,
        schattenOrt(_schatten).$2,
        _schatten.breite * 3.0,
        _schatten.hoehe * 3.0,
        const IgnorePointer(child: SizedBox.expand(key: ValueKey('schatten-bild'))),
      ),
      if (!wolke)
        st.at(
          54,
          57,
          19,
          5,
          IgnorePointer(
            child: Semantics(
              label: fortschrittName(min(p.aufgabeNr + 1, 3)),
              child: const SizedBox.expand(
                key: ValueKey('schatten-fortschritt'),
              ),
            ),
          ),
        ),
      for (var i = 0; i < a.karten.length; i++)
        bildKarteFlaeche(
          st,
          key: ValueKey('schatten-karte-$i'),
          x: plaetze[i].$1,
          y: plaetze[i].$2,
          name: bildKartenName(a.karten[i].label, _zustand(i)),
          tippbar: p.kannTippen(i) && !finished,
          beimTippen: () => _tippe(i),
          beimDruecken: (d) {
            if (!p.kannTippen(i)) return;
            setState(() => _gedrueckt = d ? i : (_gedrueckt == i ? null : _gedrueckt));
          },
        ),
      if (wolke)
        st.at(
          schattenWolkeRect.$1 + 1,
          schattenWolkeRect.$2 + 1,
          schattenWolkeRect.$3 - 2,
          schattenWolkeRect.$4 - 2,
          IgnorePointer(
            child: FittedBox(
              key: const ValueKey('schatten-wolke-text'),
              fit: BoxFit.scaleDown,
              child: Text(
                schattenWolkenText,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: pixelText(
                  widget.scale * 0.8,
                  color: darkText,
                ).copyWith(height: 1.25),
              ),
            ),
          ),
        ),
      if (wolke)
        st.at(
          schattenWolkeRect.$1,
          schattenWolkeRect.$2,
          schattenWolkeRect.$3,
          schattenWolkeRect.$4,
          const IgnorePointer(
            child: SizedBox.expand(key: ValueKey('schatten-wolke')),
          ),
        ),
    ];
  }
}
