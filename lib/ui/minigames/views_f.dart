// Spiegelbild (ux-spec 10.2): Vorlage oben (nur ansehen), Ufer, Teich unten
// (tippen). Kein Prüfen-Knopf, kein `wrong`: Ausprobieren ist erlaubt.
// Gezeichnet wird auf der Px-Ebene (`spiegel_zeichnen.dart`), getippt wird
// auf Flächen, die beim Aufsetzen des Fingers auslösen (`AufsetzFlaeche`).

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/aufsetz_flaeche.dart';
import 'package:dreamfall/ui/minigames/bildkarten.dart' show wackelVersatz;
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/spiegel_zeichnen.dart';
import 'package:flutter/widgets.dart';

/// Wie lange das Spiegelbild nach der Hilfe steht (ux-spec 10.0, MG2-0-05).
const spiegelHilfeStehen = 1.0;

/// Lautstärke des Tipps (ux-spec 10.2: `tap` leise, 40 %).
const spiegelTippLaut = 0.4;

class SpiegelView extends MinigameView {
  const SpiegelView({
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
  State<SpiegelView> createState() => SpiegelViewState();
}

class SpiegelViewState extends MinigameViewState<SpiegelPuzzle, SpiegelView> {
  SpiegelLayout? _layout;
  double? _layoutMassstab;

  /// Die Lage der Felder: wie im Mockup, bei zu kleinem Maßstab größer, damit
  /// jedes Teich-Feld 48 dp trifft (ux-spec 2.5, `SpiegelLayout`).
  SpiegelLayout get layout {
    if (_layout == null || _layoutMassstab != widget.scale) {
      _layoutMassstab = widget.scale;
      _layout = SpiegelLayout(
        p.aufgabe.spalten,
        p.aufgabe.reihen,
        mindestSchritt: mindestTreffer(widget.scale),
      );
    }
    return _layout!;
  }

  @override
  int get breiteExtra => layout.breiteExtra;

  @override
  int get hoeheExtra => layout.hoeheExtra;

  /// Zeit des letzten „voll, aber falsch“ (Wackeln); `null` = keins.
  double? _wackelAb;

  /// Zeit des Lösens durch Tippen (Welle); `null` = nicht so gelöst.
  double? _geloestAb;

  /// Hilfe: Teich vor der Hilfe und was sie ändert (vor dem Lösen gemerkt).
  List<SpiegelFeld>? _vorTeich;
  SpiegelHilfePlan? _plan;
  double? _hilfeAb;

  /// Was die Hilfe geändert hat (`null` ohne Hilfe); für Tests.
  SpiegelHilfePlan? get hilfeAblauf => _plan;

  /// Sekunden, die die Hilfe zum Setzen der Felder braucht: Falsche gehen
  /// aus (sofort), dann je 120 ms ein fehlendes Feld. Bei „Animationen
  /// entfernen“ 0.
  double get _hilfeLaufzeit {
    final plan = _plan;
    if (plan == null || animationenAus) return 0;
    return (plan.anschalten.length + 1) * spiegelHilfeSchritt;
  }

  /// Welle 500 ms nach dem Tippen, nach der Hilfe die Felder plus 1 s; mit
  /// „Animationen entfernen“ steht das Spiegelbild sofort da (die Hilfe
  /// zeigt es weiter 1 s).
  @override
  double get loesungsPause {
    if (p.mitHilfe) return _hilfeLaufzeit + spiegelHilfeStehen;
    return animationenAus ? 0 : spiegelWelleDauer;
  }

  @override
  void vorHilfe() {
    _vorTeich = p.teich;
    _plan = p.hilfePlan();
  }

  @override
  void onHintApplied() {
    _hilfeAb = t;
    _wackelAb = null;
  }

  void _tippe(int i) {
    if (intro || finished || breathing || helperStart != null) return;
    switch (p.tippe(i)) {
      case SpiegelTipp.nichts:
        return;
      case SpiegelTipp.geaendert:
        // Nie `wrong`: im Spiegelbild gibt es nichts Falsches (MG2-2-11).
        Sfx.play(Sound.tap, volume: spiegelTippLaut);
        _wackelAb = p.wackelFelder.isEmpty ? null : t;
        changed();
      case SpiegelTipp.geloest:
        Sfx.play(Sound.tap, volume: spiegelTippLaut);
        _wackelAb = null;
        _geloestAb = t;
        changed();
    }
  }

  /// Waagerechter Versatz des Teich-Feldes [i] (Wackeln, 200 ms, ohne Ton).
  double wackelDx(int i) {
    final w = _wackelAb;
    if (w == null || !p.wackelFelder.contains(i)) return 0;
    return wackelVersatz(t - w);
  }

  /// Der Teich, wie er gezeichnet wird: bei der Hilfe der Zwischenstand
  /// (Falsche aus, dann die fehlenden der Reihe nach an), sonst der echte.
  List<SpiegelFeld> get teichAnsicht {
    final h = _hilfeAb, plan = _plan, vor = _vorTeich;
    if (h == null || plan == null || vor == null || animationenAus) {
      return p.teich;
    }
    final d = t - h;
    final l = [...vor];
    for (final i in plan.ausschalten) {
      l[i] = SpiegelFeld.leer;
    }
    for (var k = 0; k < plan.anschalten.length; k++) {
      if (d >= (k + 1) * spiegelHilfeSchritt) {
        l[plan.anschalten[k]] = p.aufgabe.loesung[plan.anschalten[k]];
      }
    }
    return l;
  }

  /// Goldrahmen um den Teich: erst wenn die Hilfe alle Felder gesetzt hat.
  bool get goldRahmen {
    final h = _hilfeAb;
    return h != null && (animationenAus || t - h >= _hilfeLaufzeit);
  }

  double? get welleSeit {
    final g = _geloestAb;
    if (g == null || animationenAus || p.mitHilfe) return null;
    final s = t - g;
    return s < spiegelWelleDauer ? s : null;
  }

  @override
  void paintGame(Px g, double zeit) {
    zeichneSpiegel(
      g,
      SpiegelAnsicht(
        layout: layout,
        vorlage: p.aufgabe.vorlage,
        teich: teichAnsicht,
        wackelDx: wackelDx,
        welleSeit: welleSeit,
        goldRahmen: goldRahmen,
      ),
    );
  }

  static String _name(SpiegelFeld f) => switch (f) {
    SpiegelFeld.leer => 'leer',
    SpiegelFeld.stern => 'Stern',
    SpiegelFeld.mond => 'Mond',
  };

  /// TalkBack (ux-spec 10.2): „Teich, Reihe 1, Feld 2, leer“ / „… Stern“ /
  /// „… Mond“. Reihe 1 liegt direkt unter dem Ufer.
  String feldName(int i) {
    final n = p.aufgabe.spalten;
    return 'Teich, Reihe ${i ~/ n + 1}, Feld ${i % n + 1}, ${_name(p.feld(i))}';
  }

  /// Die Vorlage als ein Knoten mit Aufzählung: „Vorlage: 2 Sterne: Reihe 1,
  /// Feld 2; Reihe 3, Feld 1“ (Reihe 1 ganz oben).
  String get vorlageName {
    final v = p.aufgabe.vorlage;
    final n = p.aufgabe.spalten;
    String plaetze(SpiegelFeld art) => [
      for (var i = 0; i < v.length; i++)
        if (v[i] == art) 'Reihe ${i ~/ n + 1}, Feld ${i % n + 1}',
    ].join('; ');
    final sterne = p.aufgabe.anzahl(SpiegelFeld.stern);
    final monde = p.aufgabe.anzahl(SpiegelFeld.mond);
    final teile = <String>[
      if (sterne > 0)
        '$sterne ${sterne == 1 ? 'Stern' : 'Sterne'}: '
            '${plaetze(SpiegelFeld.stern)}',
      if (monde > 0)
        '$monde ${monde == 1 ? 'Mond' : 'Monde'}: '
            '${plaetze(SpiegelFeld.mond)}',
    ];
    return 'Vorlage: ${teile.join('. ')}';
  }

  @override
  List<Widget> controls(Stage st) {
    final l = layout;
    final n = p.aufgabe.felder;
    final vor = Rect.fromLTWH(l.x0 - 1, l.oben, l.breite + 2, l.hoehe + 2);
    return [
      // Die Vorlage: nur ansehen, kein Tipp (MG2-2-06).
      st.at(
        vor.left,
        vor.top,
        vor.width,
        vor.height,
        IgnorePointer(
          child: Semantics(
            label: vorlageName,
            child: const SizedBox.expand(key: ValueKey('spiegel-vorlage')),
          ),
        ),
      ),
      for (var i = 0; i < n; i++)
        st.at(
          l.teichTreffer(i).left,
          l.teichTreffer(i).top,
          l.teichTreffer(i).width,
          l.teichTreffer(i).height,
          KeyedSubtree(
            key: ValueKey('spiegel-feld-$i'),
            child: AufsetzFlaeche(
              name: 'spiegel=$i',
              semantikLabel: feldName(i),
              beimAufsetzen: () => _tippe(i),
            ),
          ),
        ),
    ];
  }
}
