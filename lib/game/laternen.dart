// Wege-Laternen im Labyrinth (UX-Spec 11.3, Design-Spec 1.6 und 1.9).
//
// Anzünden, Halt und alle Uhren stecken in `LaternenStand`. Hier steht nur,
// welches Bild dazu gehört und wo es liegt.

import 'dart:ui';

import 'package:dreamfall/core/aufgaben_plaetze.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/glitzerspur.dart' show SpurFarben;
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
  });

  final LaternenBild bild;

  /// Lichtkreis: 0 keiner, 1 halb, 2 ganz.
  final int licht;

  /// Funkel-Kreuz am Docht (die ersten 100 ms).
  final bool funkeDocht;

  /// So viele px ist das Funkel-Kreuz über dem Knauf gestiegen (0 bis 6).
  final int? funkeHub;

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
    if (ruhig) return an;
    if (zustand == LaternenZustand.gluehtAus) {
      return s.haltRest > LaternenStand.gluehenSekunden / 2
          ? const LaternenAnsicht(LaternenBild.klein, licht: 1)
          : const LaternenAnsicht(LaternenBild.glut);
    }
    final ms = s.anMs!;
    if (ms < 100) {
      return const LaternenAnsicht(LaternenBild.aus, funkeDocht: true);
    }
    if (ms < 200) return const LaternenAnsicht(LaternenBild.klein, licht: 1);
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
      final ort = laternenOrt(layout, s.laterne);
      g.image(laternenSprite(welt, a.bild).image, ort.dx, ort.dy);
      if (a.funkeDocht) funkelKreuz(g, ort.dx + 3, ort.dy + 7);
      final hub = a.funkeHub;
      if (hub != null) funkelKreuz(g, ort.dx + 4, ort.dy - 2 - hub);
    }
    g.flush();
  }
}
