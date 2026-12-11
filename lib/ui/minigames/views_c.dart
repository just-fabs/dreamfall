// Die vier neuen Minigames: Schiebepuzzle, Rohre verbinden, Waage, Memory
// (UX-Spec (Vault) 8.1). Bühne 128 × 266, Spielfeld im Pergament y 56–214
// (Pergament innen x 11–117). Maße nach Spec, soweit das Pergament es zulässt.

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/minigames/memory.dart';
import 'package:dreamfall/minigames/rohre.dart';
import 'package:dreamfall/minigames/schiebepuzzle.dart';
import 'package:dreamfall/minigames/waage.dart';
import 'package:dreamfall/pixel/minigame_neu.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/ui_kit.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/widgets.dart';

final _holz = hex('#8d6136');
final _holzRand = hex('#74492a');
final _orange = hex('#ff9a5c');
final _orangeHell = hex('#ffd25e');

/// Rohr-Farben (B22): Strom hell-orange (Leuchtdichte 0,45), leeres Rohr
/// dunkel (0,09) → Verhältnis ≥ 3 : 1; beide heben sich vom Pergament ab.
final rohrStromFarbe = hex('#ff9a5c');
final rohrLeerFarbe = hex('#5f5249');
final rohrLaufFarbe = hex('#fff6c2');

/// Laufender Pixel einer Zelle (2 × 2, links oben): je offenem Arm ein Pixel
/// auf der Rohrmitte. Nord und West fließen zur Mitte hin, Ost und Süd davon
/// weg — der Strom läuft also von links nach rechts / oben nach unten.
/// [schritt] 0 bis `c ~/ 2 - 2`.
List<(double, double)> rohrLaufPixel(int mask, double c, int schritt) {
  final m = (c / 2).floorToDouble();
  final k = schritt.toDouble();
  return [
    if (mask & rohrN != 0) (m - 1, k),
    if (mask & rohrO != 0) (m + k, m - 1),
    if (mask & rohrS != 0) (m - 1, m + k),
    if (mask & rohrW != 0) (k, m - 1),
  ];
}
final _bildPaint = ui.Paint()..filterQuality = ui.FilterQuality.none;

/// Zeichnet einen Ausschnitt eines Bildes (Pixel, nächster Nachbar).
void _bildStueck(
  Px g,
  ui.Image bild,
  ui.Rect quelle,
  ui.Rect ziel,
) {
  g.flush();
  g.canvas.drawImageRect(bild, quelle, ziel, _bildPaint);
}

// ------------------------------------------------------------ Schiebepuzzle

class SchiebeView extends MinigameView {
  const SchiebeView({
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
  State<SchiebeView> createState() => _SchiebeState();
}

class _SchiebeState extends MinigameViewState<SchiebePuzzle, SchiebeView> {
  // Spec 8.1.1: Holzrahmen 116 × 116 (4 px), darin das Bild 108 × 108.
  static const _x0 = 10.0;
  static const _y0 = 59.0;
  static const _flaeche = 108.0;

  /// Kantenlänge eines Teils auf der Bühne (3×3: 36, 4×4: 27).
  double get _k => _flaeche / p.n;

  /// Lücke vor dem letzten Hilfe-Zug (das bewegte Teil leuchtet dort).

  /// Rutschen (Spec 8.1.1: 120 ms) und Wackeln (1×, 200 ms). Nur die
  /// Darstellung: das Brett in [p] steht schon im neuen Zustand.
  static const _rutschS = 0.12;
  static const _wackelS = 0.2;

  /// Brett, wie es zuletzt dargestellt wurde (zum Erkennen bewegter Teile).
  List<int> _brett = [];

  @override
  void initState() {
    super.initState();
    _brett = [...p.board];
  }

  /// Je Teil: Startversatz in Teilgrößen (dx, dy) und Startzeit.
  final Map<int, (double, double, double)> _rutsch = {};

  /// Wackelndes Teil und Startzeit.
  (int, double)? _wackel;

  /// Rutsch-Versatz eines Teils in Teilgrößen (bei jedem Tick neu).
  (double, double) _rutschRest(int teil) {
    final r = _rutsch[teil];
    if (r == null) return (0, 0);
    final f = ((t - r.$3) / _rutschS).clamp(0.0, 1.0);
    if (f >= 1) return (0, 0);
    final rest = (1 - f) * (1 - f); // bremst am Ende ab
    return (r.$1 * rest, r.$2 * rest);
  }

  /// Gesamtversatz des Teils auf Platz [pos] in Bühnen-Pixeln (Rutschen und
  /// Wackeln, ganze Pixel). Auch für Tests.
  Offset versatz(int pos) {
    final teil = p.board[pos];
    final (dx, dy) = _rutschRest(teil);
    var wx = 0.0;
    final w = _wackel;
    if (w != null && w.$1 == teil) {
      final f = ((t - w.$2) / _wackelS).clamp(0.0, 1.0);
      if (f < 1) wx = sin(f * 2 * pi) * 2;
    }
    return Offset((dx * _k + wx).roundToDouble(), (dy * _k).roundToDouble());
  }

  /// Läuft gerade eine Rutsch- oder Wackel-Bewegung? Für Tests.
  bool get bewegtSich =>
      [for (var i = 0; i < p.size; i++) versatz(i)].any((o) => o != Offset.zero) ||
      (_wackel != null && t - _wackel!.$2 < _wackelS);

  /// Vergleicht das Brett mit dem zuletzt dargestellten und startet für
  /// jedes bewegte Teil ein Rutschen von seinem aktuell sichtbaren Ort aus
  /// (so springt ein Teil, das mitten im Rutschen weiterschiebt, nicht).
  void _brettSync() {
    final n = p.n;
    if (animationenAus) {
      _rutsch.clear();
      _wackel = null;
    } else {
      for (var pos = 0; pos < p.size; pos++) {
        final teil = p.board[pos];
        if (teil == p.size - 1) continue;
        final alt = _brett.indexOf(teil);
        if (alt == pos) continue;
        final (rx, ry) = _rutschRest(teil);
        _rutsch[teil] = (
          rx + (alt % n - pos % n),
          ry + (alt ~/ n - pos ~/ n),
          t,
        );
      }
    }
    _brett = [...p.board];
  }

  void _wackeln(int pos) {
    if (animationenAus || pos == p.blank) return;
    _wackel = (p.board[pos], t);
  }

  /// Antippen: verschiebt oder wackelt (Spec 8.1.1: kein Ton).
  void _tippen(int pos) {
    if (p.solved || pos == p.blank) return;
    if (!p.tap(pos)) {
      _wackeln(pos);
      return;
    }
    _brettSync();
    changed(sound: Sound.tap);
  }

  /// Wischen auf Teil [pos] um [d]: wirkt wie ein Tipp, wenn die Lücke in
  /// Wischrichtung in derselben Reihe/Spalte liegt, sonst wie ein ungültiger
  /// Tipp (Wackeln).
  void _wischen(int pos, Offset d) {
    if (p.solved || pos == p.blank || d == Offset.zero) return;
    final n = p.n, b = p.blank;
    final waagrecht = d.dx.abs() >= d.dy.abs();
    final passt = waagrecht
        ? (b ~/ n == pos ~/ n && (d.dx > 0 ? b % n > pos % n : b % n < pos % n))
        : (b % n == pos % n && (d.dy > 0 ? b ~/ n > pos ~/ n : b ~/ n < pos ~/ n));
    if (passt) {
      _tippen(pos);
    } else {
      _wackeln(pos);
    }
  }

  @override
  void onHintApplied() {
    // Die Hilfe hat alle Teile an ihren Platz geschoben.
    _brettSync();
  }

  @override
  void paintGame(Px g, double t) {
    final n = p.n, k = _k;
    final bild = schiebeBild(p.bild);
    g.rect(_x0 - 4, _y0 - 4, _flaeche + 8, _flaeche + 8, _holzRand);
    g.rect(_x0 - 3, _y0 - 3, _flaeche + 6, _flaeche + 6, _holz);
    g.rect(_x0 - 3, _y0 - 3, _flaeche + 6, 1, hex('#b07a48'));
    g.rect(_x0, _y0, _flaeche, _flaeche, hex('#3a2412'));
    final quell = schiebeBildGroesse / n;
    for (var pos = 0; pos < p.size; pos++) {
      final teil = p.board[pos];
      if (teil == p.size - 1 && !p.solved) continue;
      final v = versatz(pos);
      final x = _x0 + (pos % n) * k + v.dx, y = _y0 + (pos ~/ n) * k + v.dy;
      _bildStueck(
        g,
        bild,
        ui.Rect.fromLTWH((teil % n) * quell, (teil ~/ n) * quell, quell, quell),
        ui.Rect.fromLTWH(x, y, k, k),
      );
      if (!p.solved) {
        final fuge = hex('#4f3119');
        g.rect(x, y, k, 1, fuge);
        g.rect(x, y, 1, k, fuge);
        g.rect(x + k - 1, y, 1, k, fuge);
        g.rect(x, y + k - 1, k, 1, fuge);
        g.px(x + 1, y + 1, hex('#ffffff'));
        if (p.zahlen) g.rect(x + 2, y + 2, 11, 11, parchC);
      }
    }
    // Vorlage: das ganze Bild klein, unten rechts.
    g.rect(83, 174, 38, 38, inkC);
    _bildStueck(
      g,
      bild,
      const ui.Rect.fromLTWH(0, 0, 108, 108),
      const ui.Rect.fromLTWH(84, 175, 36, 36),
    );
  }

  @override
  List<Widget> controls(Stage st) {
    final n = p.n, k = _k;
    return [
      for (var pos = 0; pos < p.size; pos++)
        st.at(
          _x0 + (pos % n) * k,
          _y0 + (pos ~/ n) * k,
          k,
          k,
          _SchiebeFlaeche(
            key: ValueKey('schiebe-$pos'),
            onTipp: () => _tippen(pos),
            onWisch: (d) => _wischen(pos, d),
          ),
        ),
      if (p.zahlen && !p.solved)
        for (var pos = 0; pos < p.size; pos++)
          if (p.board[pos] != p.size - 1)
            st.textBewegt(
              _x0 + (pos % n) * k + 2,
              _y0 + (pos ~/ n) * k + 3,
              11,
              9,
              '${p.board[pos] + 1}',
              size: 0.8,
              zeit: time,
              versatz: () => versatz(pos),
            ),
      st.text(12, 180, 66, 10, 'Vorlage', size: 0.8, align: Alignment.centerLeft),
      st.text(12, 194, 66, 10, 'Züge: ${p.moves}', size: 0.8, align: Alignment.centerLeft),
    ];
  }
}

/// Tipp- und Wischfläche eines Schiebeteils. Der Wisch zählt ab dem Loslassen
/// (Richtung = größere Achse); ein kurzes Antippen bleibt ein Tipp.
class _SchiebeFlaeche extends StatefulWidget {
  const _SchiebeFlaeche({super.key, required this.onTipp, required this.onWisch});

  final VoidCallback onTipp;
  final ValueChanged<Offset> onWisch;

  @override
  State<_SchiebeFlaeche> createState() => _SchiebeFlaecheState();
}

class _SchiebeFlaecheState extends State<_SchiebeFlaeche> {
  Offset _weg = Offset.zero;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    dragStartBehavior: DragStartBehavior.down,
    onTap: widget.onTipp,
    onPanStart: (_) => _weg = Offset.zero,
    onPanUpdate: (d) => _weg += d.delta,
    onPanEnd: (_) => widget.onWisch(_weg),
    onPanCancel: () => _weg = Offset.zero,
  );
}

// ----------------------------------------------------------------- Rohre

class RohreView extends MinigameView {
  const RohreView({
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
  State<RohreView> createState() => _RohreState();
}

class _RohreState extends MinigameViewState<RohrePuzzle, RohreView> {
  /// Breite, die das Pergament je Seite für Zellgröße [c] braucht (Mond links
  /// und Glas rechts ragen je 11 px über das Brett).
  int _extraFuer(double c) =>
      max(0, (p.breite * c / 2 + 11 - 57).ceil());

  /// Zellgröße: 18 (Spec 8.1.2), mindestens 48 dp (B20). Passt das Brett
  /// nicht in die Breite, schrumpft die Zelle bis auf die 48-dp-Grenze.
  double get _c {
    final mind = mindestTreffer(widget.scale);
    final voll = max(18.0, mind);
    for (var c = voll; c > mind; c--) {
      if (_extraFuer(c) <= maxBreiteExtra) return c;
    }
    return mind;
  }

  double get _gx => (64 - p.breite * _c / 2).floorToDouble();

  @override
  int get breiteExtra => _extraFuer(_c);

  /// Brett höher als das freie Feld (y 58–186)? Dann wächst das Pergament.
  @override
  int get hoeheExtra => max(0, (p.hoehe * _c - 126).ceil());

  /// Drehen eines Teils (Spec 8.1.2: 90° im Uhrzeigersinn, 120 ms). Je
  /// Zelle: Startwinkel (Bogenmaß, negativ = noch zurückgedreht) und
  /// Startzeit. Nur die Darstellung: [p.mask] ist schon gedreht.
  static const _drehS = 0.12;
  final Map<int, (double, double)> _dreh = {};

  /// Restwinkel der Zelle [i] (0 = ruhig). Auch für Tests.
  double drehRest(int i) {
    final d = _dreh[i];
    if (d == null) return 0;
    final f = ((t - d.$2) / _drehS).clamp(0.0, 1.0);
    return f >= 1 ? 0 : d.$1 * (1 - f) * (1 - f);
  }

  /// Dreht gerade ein Teil? Für Tests.
  bool get bewegtSich =>
      [for (var i = 0; i < p.breite * p.hoehe; i++) drehRest(i)].any((w) => w != 0);

  /// Ein Tipp = eine Drehung. Ein zweiter Tipp mitten im Drehen setzt auf dem
  /// sichtbaren Winkel auf, es geht keine Drehung verloren.
  void _drehen(int i) {
    final rest = drehRest(i);
    final vorher = p.taps;
    p.tap(i);
    if (p.taps != vorher && !animationenAus) _dreh[i] = (rest - pi / 2, t);
    changed(sound: Sound.tap);
  }

  @override
  void onHintApplied() => _dreh.clear();

  /// Das Brett steht mittig im freien Feld y 58–186.
  double get _gy =>
      (58 + (128 + hoeheExtra - p.hoehe * _c) / 2).floorToDouble();

  /// Schritte des laufenden Pixels je Zelle (halbe Zellkante, das 2-px-Pixel
  /// bleibt in der Zelle).
  int get _laufN => max(1, (_c / 2).floor() - 1);

  /// Schritt des laufenden Pixels zur Zeit [zeit] (0 bei „Animationen
  /// entfernen“: dann steht er ruhig im Rohr). Auch für Tests.
  int laufSchritt(double zeit) =>
      animationenAus ? 0 : (zeit * 10).floor() % _laufN;

  @override
  void paintGame(Px g, double t) {
    final c = _c, gx = _gx, gy = _gy, w = p.breite, h = p.hoehe;
    final strom = p.strom;
    final m = (c / 2).floorToDouble();
    final wand = hex('#4a2f1b');
    g.rect(gx - 3, gy - 3, w * c + 6, h * c + 6, _holzRand);
    for (var i = 0; i < w * h; i++) {
      final x = gx + (i % w) * c, y = gy + (i ~/ w) * c;
      g.rect(x, y, c, c, ((i % w) + (i ~/ w)).isEven ? hex('#efdcb1') : hex('#e6d3a3'));
      final mask = p.mask[i];
      final rest = drehRest(i);
      if (rest != 0) {
        // Rohr dreht noch: um die Zellmitte, nicht über die Zelle hinaus.
        g.flush();
        g.canvas
          ..save()
          ..clipRect(Rect.fromLTWH(x, y, c, c))
          ..translate(x + m, y + m)
          ..rotate(rest)
          ..translate(-(x + m), -(y + m));
      }
      for (final pass in [0, 1]) {
        final b = pass == 0 ? 1.0 : 0.0;
        final farbe = pass == 0
            ? wand
            : (strom.contains(i) ? rohrStromFarbe : rohrLeerFarbe);
        final d = max(2, (c / 9).round()) + b;
        if (mask & rohrN != 0) g.rect(x + m - d, y, 2 * d, m + d, farbe);
        if (mask & rohrS != 0) g.rect(x + m - d, y + m - d, 2 * d, c - m + d, farbe);
        if (mask & rohrW != 0) g.rect(x, y + m - d, m + d, 2 * d, farbe);
        if (mask & rohrO != 0) g.rect(x + m - d, y + m - d, c - m + d, 2 * d, farbe);
      }
      if (rest != 0) {
        g.flush();
        g.canvas.restore();
      }
      if (strom.contains(i) && rest == 0) {
        // Laufender Pixel (B22, Spec 8.1.2): wandert durch die Rohre.
        for (final (dx, dy) in rohrLaufPixel(mask, c, laufSchritt(t))) {
          g.rect(x + dx, y + dy, 2, 2, rohrLaufFarbe);
        }
      }
    }
    // Mond links neben der Start-Reihe, Glas rechts neben der Ziel-Reihe.
    final my = gy + p.startReihe * c + m;
    g.image(symbolSprites[0].image, gx - 11, my - 5);
    g.rect(gx - 2, my - 2, 2, 4, strom.contains(p.startReihe * w) ? rohrStromFarbe : rohrLeerFarbe);
    final zy = gy + p.zielReihe * c + m;
    final stromAmZiel = strom.contains(p.zielReihe * w + w - 1);
    // Anschluss-Stück vom letzten Rohr zum Glas, dann das Glas über dem Rahmen.
    g.rect(gx + w * c, zy - 2, 2, 4, stromAmZiel ? rohrStromFarbe : rohrLeerFarbe);
    _glas(g, gx + w * c + 1, zy - 8, gefuellt: p.solved, strom: stromAmZiel);
  }

  /// Einmachglas, 10 × 16 px, links oben bei ([x], [y]): Deckel, Glaskörper
  /// mit Glanzstreifen. Warm-orange gefüllt, wenn gelöst (halb, wenn der Strom
  /// schon bis zum Glas kommt). Wird zuletzt gezeichnet, also über dem Rahmen.
  void _glas(Px g, double x, double y, {required bool gefuellt, required bool strom}) {
    g.rect(x + 1, y, 8, 3, inkC); // Deckel
    g.rect(x + 2, y + 1, 6, 1, goldC);
    g.rect(x, y + 3, 10, 13, inkC); // Glaskörper, Rand
    g.rect(x + 1, y + 4, 8, 11, hex('#d4efe6'));
    if (gefuellt) {
      g.rect(x + 1, y + 4, 8, 11, _orange);
      g.rect(x + 1, y + 4, 8, 1, _orangeHell);
    } else if (strom) {
      g.rect(x + 1, y + 10, 8, 5, _orange);
    }
    g.rect(x + 2, y + 5, 1, 5, hex('#ffffff')); // Glanz
    g.px(x + 2, y + 11, hex('#ffffff'));
  }

  @override
  List<Widget> controls(Stage st) {
    final c = _c, gx = _gx, gy = _gy, w = p.breite;
    return [
      for (var i = 0; i < w * p.hoehe; i++)
        st.tap(
          ValueKey('rohr-$i'),
          gx + (i % w) * c,
          gy + (i ~/ w) * c,
          c,
          c,
          () => _drehen(i),
        ),
      st.line(190.0 + hoeheExtra, 'Mond zum Glas!', size: 0.8),
    ];
  }

}

// ----------------------------------------------------------------- Waage

/// Punkte im Säckchen (B21): bis 9 im 3 × 3-Raster, 2 × 2 groß, 1 px Lücke,
/// 2 px Abstand zum Umriss; links oben relativ zum Säckchen (14 × 14).
List<(double, double)> waagePunkte(int n) => [
  for (var k = 0; k < min(n, 9); k++) (3.0 + (k % 3) * 3, 3.0 + (k ~/ 3) * 3),
];

class WaageView extends MinigameView {
  const WaageView({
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
  State<WaageView> createState() => _WaageState();
}

class _WaageState extends MinigameViewState<WaagePuzzle, WaageView> {
  static const _drehY = 74.0;
  static const _linksX = 30.0;
  static const _rechtsX = 98.0;

  @override
  String fehlerSatz(String id) => VoiceLine.fehlerWaage;

  /// Neigung des Balkens in px (positiv: links tiefer). Gerade, wenn gelöst.
  double get _neigung {
    if (p.solved) return 0;
    final a = p.current;
    final diff = a.summeLinks - a.summeRechts;
    final basis = (9 * diff / max(1, a.summeLinks)).clamp(2.0, 9.0);
    return min(9.0, basis + p.wrong.length);
  }

  /// Pendeln und Neigen (Spec 8.1.3): neue Neigung sanft in 200 ms; nach
  /// einer richtigen Antwort pendelt der Balken 2× gedämpft aus (Dauer
  /// 700 ms, Annahme: die Spec nennt nur „wippt 2×“). Nur die Darstellung:
  /// [_neigung] ist die logische Neigung und gilt sofort.
  static const _neigeS = 0.2;
  static const _pendelS = 0.7;
  double _von = 0;
  double _ziel = 0;
  double _start = -10;
  bool _pendeln = false;

  @override
  void initState() {
    super.initState();
    _von = _ziel = _neigung;
  }

  /// Logische Neigung (Ziel der Darstellung). Auch für Tests.
  double get neigungZiel => _neigung;

  bool get bewegtSich => t - _start < (_pendeln ? _pendelS : _neigeS);

  /// Neigung, wie sie gerade gezeichnet wird. Auch für Tests.
  double get anzeigeNeigung {
    final f = ((t - _start) / (_pendeln ? _pendelS : _neigeS)).clamp(0.0, 1.0);
    if (f >= 1) return _ziel;
    if (_pendeln) {
      // Gedämpft um den Zielwert, 2 volle Schwingungen. Mindestens 2 px
      // Ausschlag, damit auch bei gleicher Neigung sichtbar pendelt.
      var amp = _von - _ziel;
      if (amp.abs() < 2) amp = amp < 0 ? -2 : 2;
      return _ziel + amp * (1 - f) * cos(4 * pi * f);
    }
    return _von + (_ziel - _von) * (1 - (1 - f) * (1 - f));
  }

  /// Startet die Darstellung zur neuen logischen Neigung, von der gerade
  /// sichtbaren aus.
  void _neigungSync({required bool pendeln}) {
    final jetzt = anzeigeNeigung;
    _ziel = _neigung;
    if (animationenAus) {
      _von = _ziel;
      _start = -10;
      _pendeln = false;
      return;
    }
    _von = jetzt;
    _start = t;
    _pendeln = pendeln;
  }

  /// Balkenhöhe bei [x]; [ziel] = an der logischen statt der gezeichneten
  /// Neigung (Grundposition der Beschriftungen).
  double _balkenY(double x, {bool ziel = false}) =>
      _drehY + (ziel ? _neigung : anzeigeNeigung) * (64 - x) / 40;

  /// Kantenlänge eines Säckchens: mit Punkten 14 (3 × 3 Punkte, je 2 px
  /// Abstand zum Umriss, B21), mit Ziffern 12.
  double get _sack => p.punkte ? 14 : 12;

  /// Linke Spitze der Gewichte-Reihe k einer Schale.
  (double, double) _platz(double mitte, int k, {bool ziel = false}) {
    final panY = _balkenY(mitte, ziel: ziel) + 34;
    final k2 = _sack == 14 ? 14.0 : 13.0;
    final links = _sack == 14 ? mitte - 14 : mitte - 13;
    return (links + (k % 2) * k2, panY - k2 * (k ~/ 2 + 1));
  }

  List<int?> get _rechts => [
    ...p.current.rechts,
    p.solved ? p.current.fehlt : null,
  ];

  /// Knopf i von n: (x, y, Breite).
  (double, double, double) _knopf(int i, int n) {
    if (n <= 3) return (15.0 + i * 34, 142.0, 30.0);
    return (17.0 + (i % 2) * 50, 138.0 + (i ~/ 2) * 28, 44.0);
  }

  void _punkte(Px g, int n, double x, double y, int spalten) {
    for (var k = 0; k < n; k++) {
      g.rect(x + (k % spalten) * 3, y + (k ~/ spalten) * 3, 2, 2, inkC);
    }
  }

  /// Was zuletzt als Säckchen mit Punkten gemalt wurde: (Wert, Punkte).
  /// Für Tests (B21): Punktzahl = Gewicht.
  final List<(int, int)> gemalt = [];

  void _saeckchen(Px g, double x, double y, int? wert, bool fehlt) {
    final k = _sack;
    if (fehlt) {
      for (var d = 0.0; d < k; d += 3) {
        g.rect(x + d, y, 2, 1, goldC);
        g.rect(x + d, y + k - 1, 2, 1, goldC);
        g.rect(x, y + d, 1, 2, goldC);
        g.rect(x + k - 1, y + d, 1, 2, goldC);
      }
      return;
    }
    g.rect(x, y, k, k, inkC);
    g.rect(x + 1, y + 1, k - 2, k - 2, _orange);
    g.rect(x + 1, y + 1, k - 2, 1, _orangeHell);
    if (p.punkte && wert != null) {
      final punkte = waagePunkte(wert);
      gemalt.add((wert, punkte.length));
      for (final (dx, dy) in punkte) {
        g.rect(x + dx, y + dy, 2, 2, inkC);
      }
    }
  }

  @override
  void paintGame(Px g, double t) {
    gemalt.clear();
    // Ständer und Fuß
    g.rect(62, _drehY, 4, 40, _holzRand);
    g.rect(50, 112, 28, 4, _holzRand);
    // Balken
    for (var x = 24.0; x <= 104; x++) {
      g.rect(x, _balkenY(x).roundToDouble() - 1, 1, 3, _holz);
    }
    g.rect(62, _drehY - 2, 4, 4, goldC);
    for (final mitte in [_linksX, _rechtsX]) {
      final by = _balkenY(mitte);
      g.rect(mitte - 15, by + 1, 1, 34, _holzRand);
      g.rect(mitte + 14, by + 1, 1, 34, _holzRand);
      g.rect(mitte - 15, by + 34, 30, 3, _holz);
      g.rect(mitte - 15, by + 34, 30, 1, parchC);
    }
    final links = p.current.links;
    for (var k = 0; k < links.length; k++) {
      final (x, y) = _platz(_linksX, k);
      _saeckchen(g, x, y, links[k], false);
    }
    final rechts = _rechts;
    for (var k = 0; k < rechts.length; k++) {
      final (x, y) = _platz(_rechtsX, k);
      _saeckchen(g, x, y, rechts[k], rechts[k] == null);
    }
    // Antwort-Knöpfe
    final opt = p.current.options;
    if (p.solved) return;
    for (var i = 0; i < opt.length; i++) {
      if (p.hidden.contains(opt[i])) continue;
      final (x, y, w) = _knopf(i, opt.length);
      stateButton(g, x, y, w, 26, bad: p.wrong.contains(opt[i]), flash: isFlashing(opt[i]));
      if (p.punkte) {
        _punkte(g, opt[i], x + 4, y + 4, 4);
      } else {
        _saeckchen(g, x + 3, y + 7, null, false);
      }
    }
  }

  /// Ziffer über dem Säckchen [k] der Schale bei [mitte], rutscht mit.
  Widget _ziffer(double mitte, int k, int wert) {
    final (x, y) = _platz(mitte, k, ziel: true);
    return _stage.textBewegt(
      x,
      y - 9,
      14,
      8,
      '$wert',
      size: 0.8,
      zeit: time,
      versatz: () => Offset(0, _platz(mitte, k).$2 - y),
    );
  }

  late Stage _stage;

  @override
  List<Widget> controls(Stage st) {
    _stage = st;
    final opt = p.current.options;
    return [
      st.line(58, 'Aufgabe ${min(p.index + 1, WaagePuzzle.aufgaben)}/${WaagePuzzle.aufgaben}', size: 0.8),
      if (!p.punkte)
        for (var k = 0; k < p.current.links.length; k++)
          () {
            final (x, y) = _platz(_linksX, k, ziel: true);
            return st.textBewegt(
              x,
              y + 2,
              12,
              8,
              '${p.current.links[k]}',
              size: 0.8,
              zeit: time,
              versatz: () => Offset(0, _platz(_linksX, k).$2 - y),
            );
          }(),
      if (!p.punkte)
        for (var k = 0; k < _rechts.length; k++)
          () {
            final (x, y) = _platz(_rechtsX, k, ziel: true);
            final v = _rechts[k];
            return st.textBewegt(
              x,
              y + 2,
              12,
              8,
              v == null ? '?' : '$v',
              size: 0.8,
              zeit: time,
              versatz: () => Offset(0, _platz(_rechtsX, k).$2 - y),
            );
          }(),
      // Punkte-Ränge: ab 6 zusätzlich die Ziffer über dem Säckchen (B21).
      if (p.punkte) ...[
        for (var k = 0; k < p.current.links.length; k++)
          if (p.current.links[k] >= 6) _ziffer(_linksX, k, p.current.links[k]),
        for (var k = 0; k < p.current.rechts.length; k++)
          if (p.current.rechts[k] >= 6) _ziffer(_rechtsX, k, p.current.rechts[k]),
      ],
      if (p.gleichungZeigen && !p.solved) st.line(122, p.current.gleichung),
      if (!p.solved)
        for (var i = 0; i < opt.length; i++)
          if (!p.hidden.contains(opt[i])) ...[
            () {
              final (x, y, w) = _knopf(i, opt.length);
              return st.tap(ValueKey('waage-$i'), x, y, w, 26, () {
                final v = opt[i];
                final ok = p.answer(v);
                _neigungSync(pendeln: ok);
                changed(wrongKey: ok ? null : v, sound: Sound.correct);
              });
            }(),
            if (!p.punkte)
              () {
                final (x, y, w) = _knopf(i, opt.length);
                return st.text(
                  x + 17,
                  y + 5,
                  w - 19,
                  16,
                  '${opt[i]}',
                  size: 1.4,
                  color: p.wrong.contains(opt[i]) ? dimText : null,
                );
              }(),
          ],
      if (!p.solved) st.line(196, 'Welches fehlt?', size: 0.8),
    ];
  }
}

// ----------------------------------------------------------------- Memory

class MemoryView extends MinigameView {
  const MemoryView({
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
  State<MemoryView> createState() => _MemoryState();
}

class _MemoryState extends MinigameViewState<MemoryPuzzle, MemoryView> {
  // Spec 8.1.4: Karten 26 (bis R4), 24 (R5), 20 (R6). Hier: so groß wie das
  // Pergament (Breite x 8–120, Höhe y 68–210) es zulässt, R5 nur 22.
  static const _gy = 68.0;
  Timer? _verdeckTimer;

  /// Drehen einer Karte (Spec 8.1.4: 150 ms, erst schmal, dann wieder
  /// breit). Nur die Darstellung: [p] zeigt den neuen Zustand schon.
  static const _drehS = 0.15;

  bool _offen(int i) => p.faceUp[i] || p.matched[i];

  /// Offen/zu, wie zuletzt dargestellt (zum Erkennen gedrehter Karten).
  final List<bool> _gezeigt = [];

  @override
  void initState() {
    super.initState();
    _gezeigt.addAll([for (var i = 0; i < p.cards.length; i++) _offen(i)]);
  }

  /// Startzeit der Drehung je Karte.
  final Map<int, double> _dreh = {};

  /// Startet die Drehung jeder Karte, deren Zustand sich geändert hat.
  void _drehSync() {
    for (var i = 0; i < p.cards.length; i++) {
      final offen = _offen(i);
      if (offen == _gezeigt[i]) continue;
      _gezeigt[i] = offen;
      if (!animationenAus) _dreh[i] = t;
    }
    if (animationenAus) _dreh.clear();
  }

  /// Fortschritt der Drehung (1 = fertig).
  double _drehFortschritt(int i) {
    final start = _dreh[i];
    if (start == null) return 1;
    return ((t - start) / _drehS).clamp(0.0, 1.0);
  }

  /// Relative Breite der Karte [i]: 1 = ganz, kleiner mitten im Drehen.
  /// Auch für Tests.
  double kartenBreite(int i) {
    final f = _drehFortschritt(i);
    return f >= 1 ? 1 : (1 - 2 * f).abs();
  }

  /// Dreht gerade irgendeine Karte? Für Tests.
  bool get bewegtSich =>
      [for (var i = 0; i < p.cards.length; i++) _drehFortschritt(i)].any((f) => f < 1);

  @override
  bool get helpBlocked => p.gesperrt;

  int _kante(int abstand) {
    final c = p.cfg;
    final breit = (112 - (c.spalten - 1) * abstand) ~/ c.spalten;
    final hoch = (142 - (c.reihen - 1) * abstand) ~/ c.reihen;
    return min(26, min(breit, hoch));
  }

  /// Kartenkante in Bühnen-px: wie im Pergament (Spec 26 / 24 / 20), aber
  /// nie unter 48 dp (B20) — dann wächst das Pergament mit.
  double get _cs =>
      max(mindestTreffer(widget.scale), _kante(2).toDouble());

  /// Abstand 3 px, wenn er die Karten nicht verkleinert, sonst 2 px; bei
  /// 48-dp-Karten nur 1 px (spart Höhe auf kurzen Handys).
  double get _abstand =>
      _cs > _kante(2) ? 1 : (_kante(3) == _kante(2) ? 3 : 2);

  double get _breite =>
      p.cfg.spalten * _cs + (p.cfg.spalten - 1) * _abstand;

  @override
  int get breiteExtra => max(0, ((_breite - 112) / 2).ceil());

  /// Unterkante der Karten über y 214 → Pergament höher.
  @override
  int get hoeheExtra =>
      max(0, (_gy + p.cfg.reihen * _cs + (p.cfg.reihen - 1) * _abstand - 214).ceil());

  double get _gx =>
      (64 - (p.cfg.spalten * _cs + (p.cfg.spalten - 1) * _abstand) / 2)
          .floorToDouble();

  (double, double) _pos(int i) => (
    _gx + (i % p.cfg.spalten) * (_cs + _abstand),
    _gy + (i ~/ p.cfg.spalten) * (_cs + _abstand),
  );

  @override
  void onHintApplied() {
    // Die Hilfe hat alle Paare aufgedeckt: ein laufendes Verdecken stoppt.
    _verdeckTimer?.cancel();
    _drehSync();
  }

  @override
  void dispose() {
    _verdeckTimer?.cancel();
    super.dispose();
  }

  void _tipp(int i) {
    final aus = p.flip(i);
    switch (aus) {
      case MemoryAusgang.ignoriert:
        return;
      case MemoryAusgang.aufgedeckt:
        _drehSync();
        changed(sound: Sound.tap);
      case MemoryAusgang.paar:
        _drehSync();
        changed(sound: Sound.pling);
      case MemoryAusgang.fehlpaar:
        _drehSync();
        changed(wrongKey: i);
        _verdeckTimer?.cancel();
        _verdeckTimer = Timer(Duration(milliseconds: p.cfg.fehlpaarMs), () {
          if (!mounted) return;
          setState(() {
            p.verdecken();
            _drehSync();
          });
        });
    }
  }

  @override
  void paintGame(Px g, double t) {
    final cs = _cs;
    for (var i = 0; i < p.cards.length; i++) {
      final (x0, y) = _pos(i);
      // Mitten im Drehen: bis zur halben Zeit noch die alte Seite, schmal.
      final f = _drehFortschritt(i);
      final offen = f < 0.5 ? !_offen(i) : _offen(i);
      final w = f >= 1 ? cs : max(2.0, (cs * kartenBreite(i)).roundToDouble());
      final x = x0 + ((cs - w) / 2).floorToDouble();
      final voll = w >= 16;
      g.rect(x, y, w, cs, inkC);
      if (offen) {
        g.rect(x + 1, y + 1, w - 2, cs - 2, parchC);
        if (voll) zeichneMemoryMotiv(g, p.cards[i], x + w / 2, y + cs / 2);
      } else {
        g.rect(x + 1, y + 1, w - 2, cs - 2, _holz);
        g.rect(x + 1, y + 1, w - 2, 1, hex('#b07a48'));
        if (voll) {
          g.image(
            starSprite.image,
            x + (w - starSprite.width) / 2,
            y + (cs - starSprite.height) / 2,
          );
        }
      }
      if (p.matched[i]) {
        g.rect(x + 1, y + 1, w - 2, 2, goldC);
        g.rect(x + 1, y + cs - 3, w - 2, 2, goldC);
        g.rect(x + 1, y + 1, 2, cs - 2, goldC);
        g.rect(x + w - 3, y + 1, 2, cs - 2, goldC);
        if (p.matched[i] && voll) glyph(g, checkGlyph, x + w - 8, y + 3, '#3c9f5a');
      } else if (p.pending.contains(i)) {
        g.rect(x + 1, y + 1, w - 2, 2, _orange);
        g.rect(x + 1, y + cs - 3, w - 2, 2, _orange);
        g.rect(x + 1, y + 1, 2, cs - 2, _orange);
        g.rect(x + w - 3, y + 1, 2, cs - 2, _orange);
      }
    }
  }

  @override
  List<Widget> controls(Stage st) {
    final cs = _cs;
    return [
      st.line(58, 'Paare: ${p.gefunden} von ${p.paare}', size: 0.8),
      for (var i = 0; i < p.cards.length; i++)
        () {
          final (x, y) = _pos(i);
          return st.tap(ValueKey('memory-$i'), x, y, cs, cs, () => _tipp(i));
        }(),
    ];
  }
}
