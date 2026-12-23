// Wege-Laternen im Labyrinth (UX-Spec 11.3, Design-Spec 1.6 und 1.9).
//
// Anzünden, Halt und alle Uhren stecken in `LaternenStand`. Hier steht nur,
// welches Bild dazu gehört und wo es liegt.

import 'dart:math';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:dreamfall/core/aufgaben_plaetze.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/glitzerspur.dart' show SpurFarben;
import 'package:dreamfall/game/nebel_form.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/pixel/laterne_sprite.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart' show funkelKreuz;
import 'package:flame/components.dart';

/// Was von einer Laterne gerade zu sehen ist.
class LaternenAnsicht {
  const LaternenAnsicht(
    this.bild, {
    this.licht = 0,
    this.funkeDocht = false,
    this.funkeHub,
    this.glocke = 0,
    this.kante = 0,
  });

  final LaternenBild bild;

  /// Lichtkreis: 0 keiner, 1 halb, 2 ganz.
  final int licht;

  /// Funkel-Kreuz am Docht (die ersten 100 ms).
  final bool funkeDocht;

  /// So viele px ist das Funkel-Kreuz über dem Knauf gestiegen (0 bis 6).
  final int? funkeHub;

  /// Lichtglocke: 0 keine, 1 nur Rand und Fuß, 2 mit Fläche.
  final int glocke;

  /// So weit ist die Nebelkante in ihrer Form am Licht: 0 Welle, 1 ganz.
  final double kante;

  /// [ruhig]: „Animationen entfernen“, ohne Zwischenbilder und Schleifen.
  factory LaternenAnsicht.von(LaternenStand s, {required bool ruhig}) {
    const an = LaternenAnsicht(LaternenBild.an1, licht: 2);
    final zustand = s.zustand;
    if (zustand == LaternenZustand.aus) {
      return const LaternenAnsicht(LaternenBild.aus);
    }
    if (zustand == LaternenZustand.glimmt) {
      return const LaternenAnsicht(LaternenBild.glut);
    }
    if (ruhig) {
      return s.haeltNebel
          ? const LaternenAnsicht(
              LaternenBild.an1,
              licht: 2,
              glocke: 2,
              kante: 1,
            )
          : an;
    }
    // Die Kante geht in 200 ms in ihre Form.
    final kante = s.haeltNebel ? min(1.0, s.haltMs / 200) : 0.0;
    if (zustand == LaternenZustand.gluehtAus) {
      // In der zweiten Hälfte ist das Licht weg. Der Nebel steht noch, seine
      // Kante geht in 200 ms in die Welle zurück.
      const halb = LaternenStand.gluehenSekunden / 2;
      return s.haltRest > halb
          ? LaternenAnsicht(
              LaternenBild.klein,
              licht: 1,
              glocke: 1,
              kante: kante,
            )
          : LaternenAnsicht(
              LaternenBild.glut,
              kante: min(kante, max(0, 1 - (halb - s.haltRest) / 0.2)),
            );
    }
    final ms = s.anMs!;
    if (ms < 100) {
      return LaternenAnsicht(LaternenBild.aus, funkeDocht: true, kante: kante);
    }
    if (ms < 200) {
      return LaternenAnsicht(
        LaternenBild.klein,
        licht: 1,
        glocke: s.haeltNebel ? 1 : 0,
        kante: kante,
      );
    }
    LaternenBild flamme(double t, int takt) =>
        (t ~/ takt).isEven ? LaternenBild.an1 : LaternenBild.an2;
    if (zustand == LaternenZustand.brennt) {
      return LaternenAnsicht(flamme(ms - 200, 400), licht: 2);
    }
    final steigt = s.haltMs % 800;
    return LaternenAnsicht(
      flamme(s.haltMs, 300),
      licht: 2,
      funkeHub: steigt < 600 ? (steigt / 100).round() : null,
      glocke: s.haltMs < 100 ? 1 : 2,
      kante: kante,
    );
  }
}

/// Obere linke Ecke der Laterne in Welt-Pixeln. Hat die Wandkachel eine
/// Vorderkante (Boden darunter), steht die Laterne 3 px höher.
Offset laternenOrt(WorldLayout l, Laterne laterne) {
  final (r, c) = laterne.wandkachel;
  return Offset(l.tileX(c) + 4, l.tileY(r) - (l.isFloor(r + 1, c) ? 6 : 3));
}

/// Ansage einer Laterne, `null` unter dem Nebel. „Glimmt“ heißt „aus“: Sie
/// leuchtet und wirkt nicht mehr.
String? laternenAnsage(LevelSession session, LaternenStand s) =>
    switch (s.zustand) {
      LaternenZustand.brennt => 'Laterne, an',
      LaternenZustand.haelt ||
      LaternenZustand.gluehtAus => 'Laterne hält den Nebel',
      LaternenZustand.aus || LaternenZustand.glimmt =>
        session.unterNebel(s.laterne.kreuzung) ? null : 'Laterne, aus',
    };

/// Lichtkreise auf den Kreuzungen (Ebene: über der Glitzerspur, unter Deko
/// und Wänden).
class LichtkreisComponent extends Component {
  LichtkreisComponent(this.session, this.layout, DreamWorld welt)
    : _rand = hex(SpurFarben.von(welt).kern),
      super(priority: -1);

  final LevelSession session;
  final WorldLayout layout;
  final Color _rand;

  @override
  void render(Canvas canvas) {
    for (final s in session.laternen) {
      final licht = LaternenAnsicht.von(s, ruhig: session.animationenAus).licht;
      if (licht == 0) continue;
      final k = s.laterne.kreuzung;
      final mitte = layout.cellCenter(k.x.toDouble(), k.y.toDouble());
      drawPixelImage(
        canvas,
        lichtkreisBild(_rand, licht),
        mitte.dx - lichtkreisRadius,
        mitte.dy - lichtkreisRadius,
      );
    }
  }
}

/// Die Laternen auf ihren Wandkacheln (Ebene: über den Wänden, unter Tor und
/// Figur).
class LaternenComponent extends Component {
  LaternenComponent(this.session, this.layout, this.welt) : super(priority: 0);

  final LevelSession session;
  final WorldLayout layout;
  final DreamWorld welt;

  @override
  void render(Canvas canvas) {
    final g = Px(canvas);
    for (final s in session.laternen) {
      final a = LaternenAnsicht.von(s, ruhig: session.animationenAus);
      _zeichneLaterne(g, welt, a, laternenOrt(layout, s.laterne));
    }
    g.flush();
  }
}

void _zeichneLaterne(Px g, DreamWorld welt, LaternenAnsicht a, Offset ort) {
  g.image(laternenSprite(welt, a.bild).image, ort.dx, ort.dy);
  if (a.funkeDocht) funkelKreuz(g, ort.dx + 3, ort.dy + 7);
  final hub = a.funkeHub;
  if (hub != null) funkelKreuz(g, ort.dx + 4, ort.dy - 2 - hub);
}

final _gold = hex('#ffd25e');
final _goldRand = hex('#d99a2b');
final _licht = hex('#fff6c2');

/// Zeichnet die Lichtglocke vom Glas der Laterne an [ort] bis auf die
/// Nebelkante [form] (Design-Spec 1.6): nur ihre [flaeche] oder nur Rand und
/// Fuß.
void zeichneLichtglocke(
  Px g,
  Offset ort,
  NebelForm form, {
  required bool flaeche,
}) {
  final lx = ort.dx.round(), oben = ort.dy.round() + 6;
  final links = form.mitte - nebelDelleBreite;
  final rechts = form.mitte + nebelDelleBreite;
  final kanten = [for (var x = links; x <= rechts; x++) form.kante(x)];
  final unten = kanten.reduce(max) - 2;
  for (var y = oben; y <= unten; y++) {
    // Beide Ränder wandern vom Glas zum Fuß, oben schneller als unten.
    final k = pow(min(1, (y - oben) / (form.linie - oben)), 0.6);
    final l = (lx + (links - lx) * k).round();
    final r = (lx + 7 + (rechts - lx - 7) * k).round();
    for (var x = l; x <= r; x++) {
      // Unter dieser Zeile liegt der Umriss des Nebels.
      final fuss = kanten[x - links] - 2;
      if (y > fuss) continue;
      if (y >= fuss - 1) {
        if (!flaeche) g.px(x, y, _licht);
      } else if (x == l || x == r) {
        if (!flaeche) g.px(x, y, y.isOdd ? _goldRand : _licht);
      } else if (flaeche) {
        final b = bayer[y & 3][x & 3];
        if (b < 7) g.px(x, y, b < 3 ? _gold : _licht);
      }
    }
  }
}

/// Lichtglocke der Laterne, die gerade den Nebel hält. [form] ist die
/// Nebelkante.
///
/// Mit [flaeche] nur das Licht darin (Ebene: über dem Stau, unter Schäfchen,
/// Begleiter und Figur). Sonst Rand und Fuß und die Laterne noch einmal
/// darüber (Ebene: über dem Nebel).
class LichtglockeComponent extends Component {
  LichtglockeComponent(
    this.session,
    this.layout,
    this.welt,
    this.form, {
    this.flaeche = false,
  }) : super(priority: flaeche ? 2 : 11);

  final LevelSession session;
  final WorldLayout layout;
  final DreamWorld welt;
  final NebelForm? Function() form;
  final bool flaeche;

  // Steht die Kante, ändert sich die Glocke nicht mehr.
  ui.Image? _bild;
  Object? _bildVon;

  @override
  void onRemove() {
    _bild?.dispose();
    _bild = null;
    _bildVon = null;
    super.onRemove();
  }

  @override
  void render(Canvas canvas) {
    for (final s in session.laternen) {
      if (!s.haeltNebel) continue;
      final a = LaternenAnsicht.von(s, ruhig: session.animationenAus);
      if (a.glocke < (flaeche ? 2 : 1)) return;
      final f = form();
      if (f == null) return;
      final ort = laternenOrt(layout, s.laterne);
      final g = Px(canvas);
      if (f.steht) {
        _zeichneStehend(canvas, ort, f);
      } else {
        zeichneLichtglocke(g, ort, f, flaeche: flaeche);
      }
      g.flush();
      if (flaeche) return;
      _zeichneLaterne(g, welt, a, ort);
      g.flush();
      return;
    }
  }

  void _zeichneStehend(Canvas canvas, Offset ort, NebelForm f) {
    final x0 = f.mitte - nebelDelleBreite, y0 = ort.dy.round();
    final von = (ort, f.mitte, f.linie);
    if (_bildVon != von) {
      final rec = ui.PictureRecorder();
      final g = Px(Canvas(rec)..translate(-x0.toDouble(), -y0.toDouble()));
      zeichneLichtglocke(g, ort, f, flaeche: flaeche);
      g.flush();
      _bild?.dispose();
      _bild = rec.endRecording().toImageSync(
        2 * nebelDelleBreite + 1,
        f.linie + 3 - y0,
      );
      _bildVon = von;
    }
    drawPixelImage(canvas, _bild!, x0.toDouble(), y0.toDouble());
  }
}
