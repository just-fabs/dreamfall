// Glitzerspur (UX-Spec 9.2): Perlenschnur aus 2 × 2-Körnern auf der Gangmitte.
//
// Die Logik (welche Strecken besucht sind, was der Nebel löscht) steckt in
// `LevelSession.spur`. Hier steht nur die Zeichnung: wo die Körner liegen,
// wann ein Korn hinter der Figur erscheint und welches gerade funkelt.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart' show animationenAus;
import 'package:flame/components.dart';

/// Farben je Welt (Tabelle in 9.2). Boden A/B stehen hier nur, damit der
/// Kontrast-Test (L2-08) sie neben dem Kern hat; gezeichnet wird der Boden
/// in `world.dart` und `world_tiles.dart`.
class SpurFarben {
  const SpurFarben(this.kern, this.glanz, this.bodenA, this.bodenB);

  final String kern;
  final String glanz;
  final String bodenA;
  final String bodenB;

  static const _alle = {
    DreamWorld.wolkenwiese: SpurFarben(
      '#fff6c2',
      '#ffffff',
      '#82c68b',
      '#89cb91',
    ),
    DreamWorld.spielzimmer: SpurFarben(
      '#b8772a',
      '#fff6c2',
      '#e9c08a',
      '#e3b882',
    ),
    DreamWorld.unterwasser: SpurFarben(
      '#c98a1e',
      '#fff6c2',
      '#efdcae',
      '#e8d3a0',
    ),
    DreamWorld.suesswald: SpurFarben(
      '#c98a1e',
      '#ffffff',
      '#f6e7c9',
      '#f2dfbc',
    ),
  };

  static SpurFarben von(DreamWorld w) => _alle[w]!;
}

/// WCAG-Kontrast zweier Farben (relative Leuchtdichte, 1 … 21).
double wcagKontrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) =>
        v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

/// Ein Korn: obere linke Ecke in Welt-Pixeln.
typedef Korn = (int, int);

/// Zeichenzustand eines Korns.
class SpurKorn {
  const SpurKorn(this.x, this.y, {this.nurGlanz = false, this.funkelt = false});

  final int x;
  final int y;

  /// Frisch, erste 80 ms: nur der Glanz-Pixel.
  final bool nurGlanz;

  /// Funkelt gerade: ganz in der Glanzfarbe.
  final bool funkelt;
}

class GlitzerSpur {
  GlitzerSpur(this.session, this.layout, {int? seed})
    : _zufall = Random(seed ?? session.plan.seed ^ 0x6c17);

  static const abstand = 4;
  static const hinterFigur = 6.0;
  static const frischGlanz = 0.08;
  static const takt = 1.5;
  static const funkelDauer = 0.15;

  final LevelSession session;
  final WorldLayout layout;
  final Random _zufall;

  /// Eigene Uhr der Spur. Steht still bei Pause, Karte und Minigame.
  double zeit = 0;

  final Map<Korn, double> _seit = {};
  Korn? _funkel;
  double _funkelStart = 0;
  int _takt = 0;

  Offset? _vorher;
  Object? _laufKey;

  /// Höchste Nebelkante, die je erreicht wurde, als Pixel-Höhe der Oberkante
  /// des Nebels (Welt-y). Ein Korn, das darunter lag, bleibt weg, auch wenn
  /// ein Lichtstoß den Nebel zurückschiebt (L2-06, LS-02).
  double _nebelOben = double.infinity;

  /// Die Spur ruht, solange Figur und Nebel stehen (Pause, Atemkarte,
  /// Minigame) oder das Level zu Ende ist.
  bool get ruht =>
      session.paused ||
      session.activePuzzle != null ||
      session.status != LevelStatus.playing;

  /// Körner einer Strecke von Zellmitte zu Zellmitte, neun Stück. Körner, die
  /// eine Start-, Kristall- oder Tür-Kachel berühren, fehlen. (Das Korn an
  /// Kachel-Offset 15 ragt 1 px in die nächste Kachel; läge dort ein Objekt,
  /// entfiele das Korn, damit unter dem Objekt nie ein Pixel Spur liegt.)
  List<Korn> koerner(Strecke s, {(double, double)? bereich}) {
    final (ra, ca) = layout.cellTile(s.a);
    final (rb, cb) = layout.cellTile(s.b);
    final ax = layout.tileX(ca).round() + 7, ay = layout.tileY(ra).round() + 7;
    final dx = (layout.tileX(cb) - layout.tileX(ca)).sign.toInt();
    final dy = (layout.tileY(rb) - layout.tileY(ra)).sign.toInt();
    final out = <Korn>[];
    for (var k = 0; k <= 8; k++) {
      // Nur der Bereich, den die Figur gelaufen ist (Anteil der Strecke).
      if (bereich != null &&
          (k / 8 < bereich.$1 - 1e-9 || k / 8 > bereich.$2 + 1e-9)) {
        continue;
      }
      final x = ax + k * abstand * dx, y = ay + k * abstand * dy;
      if (_belegt(x, y) || _belegt(x + 1, y + 1)) continue;
      out.add((x, y));
    }
    return out;
  }

  late final Set<(int, int)> _ohne = {
    for (final c in session.ohneKoerner) layout.cellTile(c),
  };

  bool _belegt(int px, int py) {
    final c = ((px - layout.side) / layout.tile).floor();
    final r = ((py - layout.sky) / layout.tile).floor();
    return _ohne.contains((r, c));
  }

  Offset _mitte(Korn k) => Offset(k.$1 + 1, k.$2 + 1);

  /// Einen Schritt weiter. [dt] in Sekunden.
  void update(double dt) {
    final m = session.mover;
    final figur = layout.cellCenter(m.x, m.y);
    if (!ruht) zeit += dt;

    // Nebelkante wie in der Nebel-Zeichnung (`fogTop`): Was ganz darunter
    // liegt, ist verdeckt gewesen und kommt nie wieder.
    final nebelOben = _nebelOben = min(
      _nebelOben,
      layout.cellCenter(0, session.fog.edge).dy + 4,
    );
    bool offen(Korn k) => k.$2 < nebelOben;

    // Die Sichten einmal holen, nicht je Strecke (RS-02).
    final reichweite = session.reichweite;
    final spurKoerner = <Korn>{
      for (final s in session.spur)
        ...koerner(s, bereich: reichweite[s]).where(offen),
    };

    // Strecke, die die Figur gerade läuft.
    final dir = m.moving;
    var laufKoerner = <Korn>[];
    if (dir != null) {
      final lauf = Strecke(m.cell, session.plan.maze.neighbor(m.cell, dir));
      laufKoerner = koerner(
        lauf,
        bereich: reichweite[lauf],
      ).where(offen).toList();
      final key = (m.cell, dir);
      if (_laufKey != key) {
        _laufKey = key;
        _vorher = figur;
      }
    } else {
      _laufKey = null;
      _vorher = null;
    }

    final ruhig = animationenAus;
    void zeige(Korn k) => _seit.putIfAbsent(k, () => ruhig ? zeit - 1 : zeit);

    // Abgeschlossene Strecken: ein Korn erscheint, sobald die Figurmitte
    // mindestens 6 px entfernt ist (L2-03).
    for (final k in spurKoerner) {
      if (_seit.containsKey(k)) continue;
      if ((_mitte(k) - figur).distance >= hinterFigur - 1e-9) zeige(k);
    }
    // Laufende Strecke: ein Korn erscheint in dem Frame, in dem die Figur es
    // um 6 px überholt. Nur Körner, die sie wirklich passiert hat.
    final vorher = _vorher;
    if (dir != null && vorher != null) {
      final d = Offset(dir.dx.toDouble(), -dir.dy.toDouble());
      double s(Offset p) => p.dx * d.dx + p.dy * d.dy;
      final s0 = s(vorher), s1 = s(figur);
      for (final k in laufKoerner) {
        final sg = s(_mitte(k)) + hinterFigur;
        if (s0 < sg - 1e-9 && sg <= s1 + 1e-9) zeige(k);
      }
      _vorher = figur;
    }

    // Was die Logik nicht mehr kennt, ist weg (Nebel, Neustart).
    final gueltig = {...spurKoerner, ...laufKoerner};
    _seit.removeWhere((k, _) => !gueltig.contains(k));

    _funkeln(ruhig);
  }

  void _funkeln(bool ruhig) {
    if (ruhig) {
      _funkel = null;
      return;
    }
    final n = (zeit / takt).floor();
    if (n > _takt) {
      _takt = n;
      _funkelStart = n * takt;
      final liste = _seit.keys.toList()
        ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      _funkel = liste.isEmpty ? null : liste[_zufall.nextInt(liste.length)];
    }
    if (_funkel != null &&
        (!_seit.containsKey(_funkel) || zeit - _funkelStart >= funkelDauer)) {
      _funkel = null;
    }
  }

  /// Das Korn, das gerade funkelt (höchstens eines), sonst `null`.
  Korn? get funkelndes => _funkel;

  /// Alle sichtbaren Körner (für die Zeichnung und die Tests).
  List<SpurKorn> get sichtbar => [
    for (final e in _seit.entries)
      SpurKorn(
        e.key.$1,
        e.key.$2,
        nurGlanz: zeit - e.value < frischGlanz,
        funkelt: e.key == _funkel,
      ),
  ];
}

/// Ebene zwischen Schlagschatten und Deko.
class GlitzerspurComponent extends Component {
  GlitzerspurComponent(this.spur, DreamWorld world)
    : kern = hex(SpurFarben.von(world).kern),
      glanz = hex(SpurFarben.von(world).glanz),
      super(priority: -1);

  final GlitzerSpur spur;
  final Color kern;
  final Color glanz;

  @override
  void update(double dt) => spur.update(dt);

  @override
  void render(Canvas canvas) {
    zeichneSpur(canvas, spur.sichtbar, kern, glanz);
  }
}

/// Zeichnet Körner: 1 px Glanz oben links, 3 px Kern, kein Umriss. Die
/// Körner liegen nie übereinander; darum sammelt [Px.px] alle Pixel je Farbe
/// und zeichnet sie in zwei Aufrufen statt zwei je Korn.
void zeichneSpur(
  Canvas canvas,
  Iterable<SpurKorn> koerner,
  Color kern,
  Color glanz,
) {
  final g = Px(canvas);
  for (final k in koerner) {
    final x = k.x, y = k.y;
    if (k.funkelt) {
      g
        ..px(x, y, glanz)
        ..px(x + 1, y, glanz)
        ..px(x, y + 1, glanz)
        ..px(x + 1, y + 1, glanz);
    } else if (k.nurGlanz) {
      g.px(x, y, glanz);
    } else {
      g
        ..px(x, y, glanz)
        ..px(x + 1, y, kern)
        ..px(x, y + 1, kern)
        ..px(x + 1, y + 1, kern);
    }
  }
  g.flush();
}
