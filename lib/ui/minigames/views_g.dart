// Sternbild (ux-spec 10.3): ein Stück Nachthimmel. Der Reihe nach tippen
// wacht jeder Stern auf, eine Goldlinie läuft zu ihm, am Ende erscheint das
// Bild. Gezeichnet wird auf der Px-Ebene (`sternbild_zeichnen.dart`), getippt
// auf Flächen, die beim Aufsetzen des Fingers auslösen (`AufsetzFlaeche`).
// Kein Prüfen-Knopf, kein Scheitern, keine eigene Uhr.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/minigames/aufsetz_flaeche.dart';
import 'package:dreamfall/ui/minigames/bildkarten.dart' show wackelVersatz;
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/sternbild_zeichnen.dart';
import 'package:flutter/widgets.dart';

/// Wie lange das fertige Bild nach der Hilfe steht (ux-spec 10.0, MG2-0-05).
const sternbildHilfeStehen = 1.0;

/// Lautstärke des falschen Tipps (ux-spec 10.3: leises `wrong`, 40 %).
const sternbildWrongLaut = 0.4;

class SternbildView extends MinigameView {
  const SternbildView({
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
  State<SternbildView> createState() => SternbildViewState();
}

class SternbildViewState
    extends MinigameViewState<SternbildPuzzle, SternbildView> {
  /// Zeit, zu der Stern i aufwacht (`null` = noch nicht verbunden). Bei der
  /// Hilfe liegen die Zeiten in der Zukunft (je 150 ms ein Stern).
  late final List<double?> _erreicht = List.filled(p.aufgabe.anzahl, null);

  int? _wackelStern;
  double? _wackelAb;

  /// Hilfe: wie viele Sterne sie noch verbindet, und die Töne dazu.
  int _hilfeAnzahl = 0;
  List<int> _hilfeSterne = const [];
  final List<(double, int)> _noten = [];

  /// Zeiten, zu denen die Sterne aufwachen (für Tests).
  List<double?> get erreicht => List.unmodifiable(_erreicht);

  /// Die Zeit, auf der Linien, Bild und Schilder laufen: bei „Animationen
  /// entfernen“ unendlich (alles steht sofort fertig da).
  double get jetzt => animationenAus ? double.infinity : t;

  double get _linienZeit =>
      sternbildLinienDauer * (p.aufgabe.geschlossen ? 2 : 1);

  /// Nach dem Tippen: letzte Linie (und Schlusslinie), dann das Bild in
  /// 600 ms. Nach der Hilfe: alle fehlenden Linien, das Bild und 1 s stehen.
  /// Mit „Animationen entfernen“ erscheint alles sofort (die Hilfe zeigt es
  /// weiter 1 s).
  @override
  double get loesungsPause {
    if (p.mitHilfe) {
      if (animationenAus) return sternbildHilfeStehen;
      return _hilfeAnzahl * sternbildLinienDauer +
          (p.aufgabe.geschlossen ? sternbildLinienDauer : 0) +
          sternbildBildDauer +
          sternbildHilfeStehen;
    }
    return animationenAus ? 0 : _linienZeit + sternbildBildDauer;
  }

  @override
  void vorHilfe() {
    _hilfeSterne = p.hilfeSterne;
    _hilfeAnzahl = _hilfeSterne.length;
  }

  @override
  void onHintApplied() {
    _wackelStern = null;
    _wackelAb = null;
    for (var k = 0; k < _hilfeSterne.length; k++) {
      final i = _hilfeSterne[k];
      final zeit = t + k * sternbildLinienDauer;
      _erreicht[i] = zeit;
      if (!animationenAus) _noten.add((zeit, i));
    }
  }

  @override
  void onTick(double t) {
    while (_noten.isNotEmpty && t >= _noten.first.$1) {
      final (_, i) = _noten.removeAt(0);
      Sfx.play(Sfx.note(i % 5));
    }
  }

  void _tippe(int i) {
    if (intro || finished || breathing || helperStart != null) return;
    switch (p.tippe(i)) {
      case SternTipp.nichts:
        return;
      case SternTipp.falsch:
        // Leises `wrong`, der Stern wackelt, keine Linie (MG2-3-03).
        Sfx.play(Sound.wrong, volume: sternbildWrongLaut);
        _wackelStern = i;
        _wackelAb = t;
        changed();
      case SternTipp.richtig:
        Sfx.play(Sfx.note(i % 5));
        _erreicht[i] = t;
        changed();
      case SternTipp.geloest:
        Sfx.play(Sfx.note(i % 5));
        _erreicht[i] = t;
        _wackelStern = null;
        changed();
    }
  }

  /// Waagerechter Versatz des wackelnden Sterns [i] (200 ms, 4 Bilder).
  double wackelDx(int i) {
    final w = _wackelAb;
    if (w == null || _wackelStern != i) return 0;
    return wackelVersatz(t - w);
  }

  /// Ring auf Stern 1 pulsiert ruhig (1 s); mit „Animationen entfernen“ steht
  /// er still und voll da.
  double get ringPuls => animationenAus
      ? 1.0
      : 0.6 + 0.4 * (0.5 + 0.5 * sin(2 * pi * t / sternbildRingDauer));

  /// Funkel-Kreuze blinken alle 500 ms; ohne Animationen stehen sie.
  bool get funkeln => animationenAus || (t / 0.5).floor().isEven;

  SternbildAnsicht get ansicht {
    final w = _wackelStern;
    return SternbildAnsicht(
      aufgabe: p.aufgabe,
      erreicht: _erreicht,
      jetzt: jetzt,
      wackelStern: w,
      wackelDx: w == null ? 0 : wackelDx(w),
      ringPuls: ringPuls,
      funkeln: funkeln,
    );
  }

  @override
  void paintGame(Px g, double zeit) => zeichneSternbild(g, ansicht);

  /// TalkBack (ux-spec 10.3): „Stern mit 3 Punkten“ bzw. „Stern 12“, nach dem
  /// Antippen „…, verbunden“.
  String sternName(int i) {
    final a = p.aufgabe;
    final n = a.beschriftungen[i];
    final basis = a.schildArt == SchildArt.wuerfel
        ? 'Stern mit $n ${n == 1 ? 'Punkt' : 'Punkten'}'
        : 'Stern $n';
    return p.istVerbunden(i) ? '$basis, verbunden' : basis;
  }

  /// Nach dem Lösen: „Ein Schaf!“ (Name des Bildes).
  String get bildName {
    final b = p.aufgabe.bild;
    final artikel = b == SternbildBild.ente ? 'Eine' : 'Ein';
    return '$artikel ${b.label}!';
  }

  /// Trefferfläche von Stern [i] in Bühnen-px: Stern plus Schild (22 × 26),
  /// bei kleinem Maßstab so groß, dass sie 48 dp trifft. Zwei Sterne, die
  /// nur 24 px auseinander liegen, überlappen sich um 1–2 px; dort endet jede
  /// Fläche in der Mitte zwischen den beiden (sonst gewänne die obere
  /// Fläche, auch wenn der Finger auf dem anderen Stern liegt).
  Rect trefferRechteck(int i) {
    Rect roh(int k) {
      final r = p.aufgabe.trefferFlaeche(k);
      final mt = mindestTreffer(widget.scale);
      final w = max(r.rechts - r.links, mt);
      final h = max(r.unten - r.oben, mt);
      final mx = (r.links + r.rechts) / 2;
      final my = (r.oben + r.unten) / 2;
      return Rect.fromLTWH(mx - w / 2, my - h / 2, w, h);
    }

    final eigene = roh(i);
    var links = eigene.left, oben = eigene.top;
    var rechts = eigene.right, unten = eigene.bottom;
    for (var j = 0; j < p.aufgabe.anzahl; j++) {
      if (j == i) continue;
      final o = roh(j);
      final ueber = eigene.intersect(o);
      if (ueber.width <= 0.001 || ueber.height <= 0.001) continue;
      if (ueber.height <= ueber.width) {
        final mitte = (eigene.center.dy + o.center.dy) / 2;
        if (eigene.center.dy < o.center.dy) {
          unten = min(unten, mitte);
        } else {
          oben = max(oben, mitte);
        }
      } else {
        final mitte = (eigene.center.dx + o.center.dx) / 2;
        if (eigene.center.dx < o.center.dx) {
          rechts = min(rechts, mitte);
        } else {
          links = max(links, mitte);
        }
      }
    }
    return Rect.fromLTRB(links, oben, rechts, unten);
  }

  Widget _zahl(Stage st, int i) {
    final a = p.aufgabe;
    final r = a.schildFlaeche(i);
    final s = st.s;
    return st.at(
      r.links - 4,
      r.oben,
      r.rechts - r.links + 8,
      r.unten - r.oben,
      IgnorePointer(
        child: ExcludeSemantics(
          child: ListenableBuilder(
            listenable: time,
            builder: (context, kind) {
              final v = ansicht;
              final alpha = v.schildAlpha;
              return Opacity(
                opacity: alpha,
                child: Transform.translate(
                  offset: Offset((_wackelStern == i ? wackelDx(i) : 0) * s, 0),
                  child: kind,
                ),
              );
            },
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${a.beschriftungen[i]}',
                  key: ValueKey('stern-zahl-$i'),
                  maxLines: 1,
                  style: pixelText(s * 0.8, color: darkText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  List<Widget> controls(Stage st) {
    final a = p.aufgabe;
    return [
      for (var i = 0; i < a.anzahl; i++)
        () {
          final r = trefferRechteck(i);
          return st.at(
            r.left,
            r.top,
            r.width,
            r.height,
            KeyedSubtree(
              key: ValueKey('stern-$i'),
              child: AufsetzFlaeche(
                name: 'stern=$i',
                semantikLabel: sternName(i),
                beimAufsetzen: () => _tippe(i),
              ),
            ),
          );
        }(),
      if (a.schildArt == SchildArt.zahl)
        for (var i = 0; i < a.anzahl; i++) _zahl(st, i),
      // Nach dem Lösen sagt TalkBack, was am Himmel steht.
      if (p.solved)
        st.at(
          sternbildHimmelLinks.toDouble(),
          sternbildHimmelOben.toDouble(),
          (sternbildHimmelRechts - sternbildHimmelLinks).toDouble(),
          (sternbildHimmelUnten - sternbildHimmelOben).toDouble(),
          IgnorePointer(
            child: Semantics(
              liveRegion: true,
              label: bildName,
              child: const SizedBox.expand(key: ValueKey('sternbild-bild')),
            ),
          ),
        ),
    ];
  }
}
