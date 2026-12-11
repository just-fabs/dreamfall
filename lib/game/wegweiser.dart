// Wegweiser (UX-Spec 9.4): zeigt die Luftlinie zum nächsten Ziel, wenn es
// nicht im Bild ist.
//
// Aufteilung:
// - Raster und Zeichnung: Schild 15 × 15, Symbol, Pfeil in 8 Richtungen.
// - [WegweiserAnsicht]: Zustand ohne Flame (Sichtbarkeit, Ort, Animation),
//   darum einzeln testbar.
// - [WegweiserComponent]: zeichnet den Zustand auf der Viewport-Ebene (über
//   dem Nebel, unter dem HUD, das ein Flutter-Overlay ist).
//
// Alle Maße sind Pixel der Bildschirmfläche (Logisch-Pixel geteilt durch den
// Maßstab), nicht Welt-Pixel: Der Wegweiser klebt am Rand des Bildes.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/tor_ansicht.dart' show TorZeiten;
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart' show doorOpen, crystalOpen;
import 'package:flame/components.dart';

// --------------------------------------------------------------- Raster

/// Schild: 15 × 15, die vier Ecken-Pixel sind frei (abgerundet).
const schildGroesse = 15;

/// Kristall 7 × 9 (Spec 9.4, Farben von `crystalOpen`).
const wegweiserKristall = [
  '...o...',
  '..owo..',
  '.owcCo.',
  '.ocCdo.',
  '..oCo..',
  '...o...',
  '.oyyyo.',
  'oyyyyYo',
  'ooooooo',
];

/// Tür 7 × 9 (Spec 9.4, Farben von `doorOpen`).
const wegweiserTuer = [
  '.ooooo.',
  'oaAAAqo',
  'oAnnnqo',
  'oAnynqo',
  'oAAAAqo',
  'oAAAyqo',
  'oAAAAqo',
  'oqqqqqo',
  'ooooooo',
];

/// Tor 7 × 7 (Spec 9.5, Symbol des Wegweisers). `o` Tinte, `y` Gold.
const wegweiserTor = [
  'ooooooo',
  'oyoyoyo',
  'oyoyoyo',
  'ooooooo',
  'oyoyoyo',
  'oyoyoyo',
  'ooooooo',
];

/// „Tor offen“: nur der Rahmen, `o.....o` in den Zeilen 2–6 (Spec 9.5).
const wegweiserTorOffen = [
  'ooooooo',
  'o.....o',
  'o.....o',
  'o.....o',
  'o.....o',
  'o.....o',
  'ooooooo',
];

/// Pfeil nach Norden 7 × 5 (Spec 9.4). o Tinte, y Gold.
const pfeilNord = ['...o...', '..oyo..', '.oyyyo.', 'oyyoyyo', 'oo...oo'];

/// Pfeil nach Nordosten 6 × 6, vom Frontend festgelegt (Spec 9.4: „eigener
/// 6 × 6-Pfeil in derselben Machart“). Die Spitze ist die obere rechte Ecke
/// (rechter Winkel wie die 90°-Spitze des geraden Pfeils); die Kante gegenüber
/// läuft auf der Diagonale und ist wie beim geraden Pfeil mit Tinte
/// umrandet. Die Kerbe (`..ooyo`) trennt Spitze und Schaft. Die drei anderen
/// schrägen Pfeile entstehen durch Drehen um 90°.
const pfeilNordost = [
  'oooooo',
  '.oyyyo',
  '..ooyo',
  '...oyo',
  '....oo',
  '.....o',
];

/// Dreht ein Raster um 90° im Uhrzeigersinn.
List<String> dreheRaster(List<String> r) {
  final h = r.length;
  final w = r.first.length;
  return [
    for (var y = 0; y < w; y++)
      [for (var x = 0; x < h; x++) r[h - 1 - x][y]].join(),
  ];
}

List<String> _dreh(List<String> r, int n) {
  var e = r;
  for (var i = 0; i < n; i++) {
    e = dreheRaster(e);
  }
  return e;
}

/// Raster des Pfeils je Richtung (Norden = 0, im Uhrzeigersinn).
final Map<Himmelsrichtung, List<String>> pfeilRaster = {
  for (final r in Himmelsrichtung.values)
    r: r.index.isEven
        ? _dreh(pfeilNord, r.index ~/ 2)
        : _dreh(pfeilNordost, r.index ~/ 2),
};

/// Richtungsvektor (x nach rechts, y nach unten) je Richtung.
Offset richtungsVektor(Himmelsrichtung r) => switch (r) {
  Himmelsrichtung.nord => const Offset(0, -1),
  Himmelsrichtung.nordost => const Offset(1, -1),
  Himmelsrichtung.ost => const Offset(1, 0),
  Himmelsrichtung.suedost => const Offset(1, 1),
  Himmelsrichtung.sued => const Offset(0, 1),
  Himmelsrichtung.suedwest => const Offset(-1, 1),
  Himmelsrichtung.west => const Offset(-1, 0),
  Himmelsrichtung.nordwest => const Offset(-1, -1),
};

/// Ort des Pfeils relativ zur oberen linken Ecke des Schilds: 1 px Abstand
/// zum Schild, auf der Seite des Ziels.
Rect pfeilRechteck(Himmelsrichtung r) {
  final raster = pfeilRaster[r]!;
  final w = raster.first.length.toDouble();
  final h = raster.length.toDouble();
  const s = schildGroesse;
  final v = richtungsVektor(r);
  final x = switch (v.dx) {
    < 0 => -1 - w,
    > 0 => s + 1.0,
    _ => (s - w) / 2,
  };
  final y = switch (v.dy) {
    < 0 => -1 - h,
    > 0 => s + 1.0,
    _ => (s - h) / 2,
  };
  return Rect.fromLTWH(x, y, w, h);
}

/// Alles, was zum Wegweiser gehört, relativ zur Schild-Ecke: Schild mit
/// Funkel-Kreuzen (1 px über den Rand), Pfeil und sein Stupser.
Rect wegweiserGruppe(Himmelsrichtung r) {
  final v = richtungsVektor(r);
  final pfeil = pfeilRechteck(r);
  return const Rect.fromLTWH(
    -1,
    -1,
    17,
    17,
  ).expandToInclude(pfeil).expandToInclude(pfeil.shift(v));
}

final _tinte = hex('#2b1c12');
final _pergament = hex('#f7e9c6');
final _gold = hex('#ffd25e');
final _weiss = hex('#ffffff');
final _kreuzArm = hex('#fff6c2');

Map<String, Color> _palette(PixelSprite s) => s.pal;

/// Bunte Pixel eines Rasters: Zeichen → Farbe.
Iterable<(int, int, Color)> _pixel(
  List<String> raster,
  Map<String, Color> pal,
) sync* {
  for (var y = 0; y < raster.length; y++) {
    for (var x = 0; x < raster[y].length; x++) {
      final c = pal[raster[y][x]];
      if (c != null) yield (x, y, c);
    }
  }
}

Map<String, Color> get _kristallFarben => _palette(crystalOpen);
Map<String, Color> get _tuerFarben => _palette(doorOpen);
Map<String, Color> get _pfeilFarben => {'o': _tinte, 'y': _gold};

/// Alle Pixel des Wegweisers an Schild-Ecke (0, 0), von unten nach oben
/// geschichtet; ein späteres Pixel ersetzt ein früheres. Schlüssel ist (x, y),
/// die Koordinaten dürfen negativ sein (Pfeil links und oberhalb des Schilds).
Map<(int, int), Color> wegweiserPixel({
  required WegweiserArt art,
  required Himmelsrichtung richtung,
  bool blitz = false,
  bool torOffen = false,
  int pfeilVersatz = 0,
  int kreuzPaar = 0,
}) {
  final p = <(int, int), Color>{};
  const s = schildGroesse;
  // Schild: Pergament, Umriss Tinte, Ecken frei.
  for (var y = 0; y < s; y++) {
    for (var x = 0; x < s; x++) {
      final ecke = (x == 0 || x == s - 1) && (y == 0 || y == s - 1);
      if (ecke) continue;
      final rand = x == 0 || y == 0 || x == s - 1 || y == s - 1;
      p[(x, y)] = rand ? _tinte : (blitz ? _weiss : _pergament);
    }
  }
  // Symbol, mittig.
  final symbol = switch (art) {
    WegweiserArt.kristall => wegweiserKristall,
    WegweiserArt.tuer => wegweiserTuer,
    WegweiserArt.tor => torOffen ? wegweiserTorOffen : wegweiserTor,
  };
  final pal = switch (art) {
    WegweiserArt.kristall => _kristallFarben,
    WegweiserArt.tuer => _tuerFarben,
    WegweiserArt.tor => _pfeilFarben,
  };
  final sx = (s - symbol.first.length) ~/ 2;
  final sy = (s - symbol.length) ~/ 2;
  for (final (x, y, c) in _pixel(symbol, pal)) {
    p[(sx + x, sy + y)] = c;
  }
  // Pfeil, ggf. 1 px auf das Ziel zu gestupst.
  final r = pfeilRechteck(richtung);
  final v = richtungsVektor(richtung);
  final ox = r.left.round() + v.dx.round() * pfeilVersatz;
  final oy = r.top.round() + v.dy.round() * pfeilVersatz;
  for (final (x, y, c) in _pixel(pfeilRaster[richtung]!, _pfeilFarben)) {
    p[(ox + x, oy + y)] = c;
  }
  // Funkel-Kreuze an gegenüberliegenden Ecken (Mitte auf dem Eck-Pixel).
  final ecken = kreuzPaar == 0
      ? const [(0, 0), (s - 1, s - 1)]
      : const [(s - 1, 0), (0, s - 1)];
  for (final (cx, cy) in ecken) {
    for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
      p[(cx + dx, cy + dy)] = _kreuzArm;
    }
    p[(cx, cy)] = _weiss;
  }
  return p;
}

// --------------------------------------------------------------- Zustand

/// Wie lange das Ziel ganz außerhalb liegen muss, bevor der Wegweiser an
/// geht (ms).
const wegweiserAnMs = 1000;

/// Dauer einer Bayer-Stufe beim Ein- und Ausblenden (ms).
const wegweiserStufeMs = 100;

/// Abstand zum Rand des freien Bereichs (px).
const wegweiserRand = 4;

/// Wechsel von Funkel-Diagonale und Stupser (ms).
const wegweiserTaktMs = 500;

/// Wort für die Richtung (Semantik).
String richtungsWort(Himmelsrichtung r) => switch (r) {
  Himmelsrichtung.nord => 'oben',
  Himmelsrichtung.nordost => 'oben rechts',
  Himmelsrichtung.ost => 'rechts',
  Himmelsrichtung.suedost => 'unten rechts',
  Himmelsrichtung.sued => 'unten',
  Himmelsrichtung.suedwest => 'unten links',
  Himmelsrichtung.west => 'links',
  Himmelsrichtung.nordwest => 'oben links',
};

String zielWort(WegweiserArt a) => switch (a) {
  WegweiserArt.kristall => 'Kristall',
  WegweiserArt.tuer => 'Tür',
  WegweiserArt.tor => 'Tor',
};

/// Grund für das sofortige Einschalten (Spec 9.4, „Ausnahmen“).
enum WegweiserSofort {
  /// Das Tor beginnt sich zu öffnen (9.5): sofort an, wenn die Tor-Kachel
  /// ganz außerhalb des Bildes liegt.
  torOeffnet,

  /// Stupser am geschlossenen Tor (9.5): sofort an, wenn Kristall 1 ganz
  /// außerhalb liegt; der Pfeil stupst zweimal.
  stupser,
}

/// Der Pfeil stupst nach einem Stupser am Tor zweimal: vier Schritte zu je
/// [wegweiserDoppelMs] (an, aus, an, aus). Vom Frontend festgelegt, die Spec
/// nennt nur „stupst zweimal“.
const wegweiserDoppelMs = 150;
const wegweiserDoppelSchritte = 4;

/// Beim Öffnen des Tors blitzt das Schild bei dieser Zeit weiß (ms, 9.5).
const wegweiserTorBlitzMs = TorZeiten.blitz;

/// Zustand des Wegweisers. Rechnet in Pixeln der Bildschirmfläche.
class WegweiserAnsicht {
  WegweiserZiel? _ziel;
  Himmelsrichtung? _richtung;
  bool _an = false;
  double _aussenMs = 0;
  double _stufenUhr = wegweiserStufeMs.toDouble();

  /// 0 = unsichtbar, 1 = 50 % (Bayer), 2 = 100 %.
  int stufe = 0;

  /// Obere linke Ecke des Schilds, ganze Pixel.
  Offset ort = Offset.zero;
  double _x = 0;
  double _y = 0;

  /// Laufzeit der Funkel- und Stupser-Animation (ms), ruht bei Pause.
  double animMs = 0;

  /// Schild weiß: genau das Bild nach einem Zielwechsel.
  bool blitz = false;
  bool _ruhig = false;

  /// Laufzeit des Doppel-Stupsers (ms); `null`, solange keiner läuft.
  double? _doppelMs;

  WegweiserZiel? get ziel => _ziel;
  Himmelsrichtung? get richtung => _richtung;

  /// Soll der Wegweiser an sein (ohne Blende)?
  bool get an => _an;

  /// Ansage für Screenreader; nur solange er an ist.
  String? get ansage {
    final z = _ziel;
    final r = _richtung;
    if (!_an || z == null || r == null) return null;
    return '${zielWort(z.art)}: ${richtungsWort(r)}';
  }

  /// Läuft gerade der Doppel-Stupser nach einem Stupser am Tor?
  bool get stupstZweimal => _doppelMs != null;

  /// Welche Diagonale die Funkel-Kreuze gerade tragen (0 oder 1).
  int get kreuzPaar => _ruhig ? 0 : (animMs ~/ wegweiserTaktMs) % 2;

  /// 1 px Stupser auf das Ziel zu (0 oder 1).
  int get pfeilVersatz {
    if (_ruhig) return 0;
    final d = _doppelMs;
    if (d != null) return (d ~/ wegweiserDoppelMs).isEven ? 1 : 0;
    return (animMs ~/ wegweiserTaktMs) % 2;
  }

  /// Ein Bild weiterrechnen. Alle Ortsangaben in Bildschirm-Pixeln.
  ///
  /// [aktiv]: false vor dem ersten Wisch und bei Minigame, Erklärung,
  /// Atemkarte, Pause oder „eingeholt“. [frei] ist der freie Bereich,
  /// [zielKachel] die 16 × 16 große Kachel des Ziels, [figur] und
  /// [zielMitte] die Mittelpunkte von Figur und Ziel.
  void update(
    double dtMs, {
    required bool aktiv,
    required bool ruhig,
    required WegweiserZiel ziel,
    required Rect zielKachel,
    required Rect frei,
    required Offset figur,
    required Offset zielMitte,
    WegweiserSofort? sofort,
    bool torBlitz = false,
  }) {
    _ruhig = ruhig;
    blitz = false;
    if (_ziel != null && _ziel != ziel) blitz = true;
    // Bei 750 ms des Öffnens blitzt das Schild; „Animationen entfernen“
    // kennt keine Zwischenbilder.
    if (torBlitz && !ruhig && ziel.art == WegweiserArt.tor) blitz = true;
    _ziel = ziel;

    // Sichtbarkeit: an nach 1000 ms ganz außerhalb, aus ab 50 % darin.
    final ueber = frei.intersect(zielKachel);
    final anteil = ueber.width > 0 && ueber.height > 0
        ? ueber.width * ueber.height / (zielKachel.width * zielKachel.height)
        : 0.0;
    if (!aktiv) {
      _an = false;
      _aussenMs = 0;
    } else if (anteil >= 0.5) {
      _an = false;
      _aussenMs = 0;
    } else if (anteil == 0) {
      _aussenMs += dtMs;
      // Ausnahmen (9.4): sofort, ohne die 1000 ms.
      if (sofort != null) {
        _aussenMs = max(_aussenMs, wegweiserAnMs.toDouble());
        if (sofort == WegweiserSofort.stupser && !ruhig) _doppelMs = 0;
      }
      if (_aussenMs >= wegweiserAnMs) _an = true;
    } else {
      _aussenMs = 0;
    }

    // Blende: 2 Stufen zu je 100 ms. Der erste Schritt kommt sofort.
    final wunsch = _an ? 2 : 0;
    final warAus = stufe == 0;
    if (stufe == wunsch) {
      _stufenUhr = wegweiserStufeMs.toDouble();
    } else {
      _stufenUhr += dtMs;
      if (_stufenUhr >= wegweiserStufeMs) {
        stufe += wunsch > stufe ? 1 : -1;
        _stufenUhr = 0;
      }
    }

    // Richtung: Luftlinie von der Figur zum Ziel, auf 45° gerundet. Bildschirm
    // hat y nach unten, `wegweiserRichtung` nach oben.
    final r = wegweiserRichtung(
      figur.dx,
      -figur.dy,
      zielMitte.dx,
      -zielMitte.dy,
    );
    if (r != null) _richtung = r;
    final richtung = _richtung;
    if (richtung == null) return;

    // Ort: Schnitt der Linie Figur → Ziel mit dem Rand des freien Bereichs,
    // 4 px nach innen; Schild und Pfeil ganz darin.
    final soll = _sollOrt(frei, figur, zielMitte, richtung);
    if (warAus && stufe <= 1) {
      _x = soll.dx;
      _y = soll.dy;
    } else {
      final k = min(1.0, dtMs / 1000 * 6);
      _x += (soll.dx - _x) * k;
      _y += (soll.dy - _y) * k;
    }
    final g = _erlaubt(frei, richtung);
    ort = Offset(
      _x
          .round()
          .clamp(g.left.ceil(), max(g.left.ceil(), g.right.floor()))
          .toDouble(),
      _y
          .round()
          .clamp(g.top.ceil(), max(g.top.ceil(), g.bottom.floor()))
          .toDouble(),
    );

    if (aktiv && !ruhig && stufe > 0) {
      animMs += dtMs;
      final d = _doppelMs;
      if (d != null) {
        if (d + dtMs >= wegweiserDoppelMs * wegweiserDoppelSchritte) {
          // Danach beginnt der ruhige Takt von vorn: Pfeil aus, Kreuze 0.
          _doppelMs = null;
          animMs = 0;
        } else {
          _doppelMs = d + dtMs;
        }
      }
    }
  }

  /// Zulässige Schild-Ecken: Die ganze Gruppe liegt 4 px innerhalb des
  /// freien Bereichs.
  static Rect _erlaubt(Rect frei, Himmelsrichtung r) {
    final inner = frei.deflate(wegweiserRand.toDouble());
    final g = wegweiserGruppe(r);
    return Rect.fromLTRB(
      inner.left - g.left,
      inner.top - g.top,
      inner.right - g.right,
      inner.bottom - g.bottom,
    );
  }

  static Offset _sollOrt(
    Rect frei,
    Offset figur,
    Offset ziel,
    Himmelsrichtung r,
  ) {
    const m = schildGroesse / 2;
    final ecken = _erlaubt(frei, r);
    final mitte = ecken.shift(const Offset(m, m));
    Offset klemme(Offset p) => Offset(
      p.dx.clamp(mitte.left, max(mitte.left, mitte.right)),
      p.dy.clamp(mitte.top, max(mitte.top, mitte.bottom)),
    );
    final start = klemme(figur);
    final d = ziel - figur;
    var t = double.infinity;
    if (d.dx > 0) t = min(t, (mitte.right - start.dx) / d.dx);
    if (d.dx < 0) t = min(t, (mitte.left - start.dx) / d.dx);
    if (d.dy > 0) t = min(t, (mitte.bottom - start.dy) / d.dy);
    if (d.dy < 0) t = min(t, (mitte.top - start.dy) / d.dy);
    if (t.isInfinite || t < 0) t = 0;
    final p = klemme(start + d * t);
    return Offset(p.dx - m, p.dy - m);
  }

  /// Pixel des Wegweisers in Bildschirm-Koordinaten; `null`, solange er aus ist.
  Map<(int, int), Color>? pixel() {
    final z = _ziel;
    final r = _richtung;
    if (stufe == 0 || z == null || r == null) return null;
    final roh = wegweiserPixel(
      art: z.art,
      richtung: r,
      blitz: blitz,
      torOffen: z.torOffen,
      pfeilVersatz: pfeilVersatz,
      kreuzPaar: kreuzPaar,
    );
    final ox = ort.dx.round();
    final oy = ort.dy.round();
    final aus = <(int, int), Color>{};
    roh.forEach((k, c) {
      final x = ox + k.$1;
      final y = oy + k.$2;
      // Stufe 1: Bayer 50 %, Schachbrett auf Bildschirm-Pixeln.
      if (stufe == 1 && (x + y).isOdd) return;
      aus[(x, y)] = c;
    });
    return aus;
  }
}

/// Zeichnet den Wegweiser auf der Viewport-Ebene (über der Welt mit dem
/// Nebel). Das Zeichnen ändert nichts am Zustand und fängt keine Eingabe ab:
/// Die Komponente hat weder Tipp- noch Zieh-Behandlung.
class WegweiserComponent extends Component {
  WegweiserComponent(this._ansicht, this._zoom) : super(priority: 100);

  final WegweiserAnsicht Function() _ansicht;
  final double Function() _zoom;

  @override
  void render(Canvas canvas) {
    final pixel = _ansicht().pixel();
    if (pixel == null) return;
    canvas.save();
    final z = _zoom();
    canvas.scale(z, z);
    final g = Px(canvas);
    pixel.forEach((k, c) => g.px(k.$1, k.$2, c));
    g.flush();
    canvas.restore();
  }
}
