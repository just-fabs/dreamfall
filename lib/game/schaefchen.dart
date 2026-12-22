// Schäfchen und Begleiter hinter der Figur (UX-Spec 11.2, Design-Spec 1.4 und
// 1.9).
//
// Wecken, Kette und alle Uhren stecken in `Schafherde`. Hier steht nur,
// welches Bild dazu gehört und wo es liegt.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/spur_verlauf.dart';
import 'package:dreamfall/game/components.dart' show PlayerComponent;
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:flame/components.dart';

/// Was von einem Schäfchen gerade zu sehen ist.
class SchafAnsicht {
  const SchafAnsicht(this.bild, {this.hub = 0, this.links = false, this.zzz});

  final SchafBild bild;

  /// So viele px liegt das Bild höher.
  final int hub;

  /// Nach links gespiegelt.
  final bool links;

  /// Linkes oberes weißes Pixel des Z ab der Zellmitte und ob es groß ist.
  final ({int x, int y, bool gross})? zzz;

  /// [schlafMs]: Uhr für Atmen und Zzz. [ruhig]: „Animationen entfernen“,
  /// ohne Zwischenbilder und Schleifen.
  factory SchafAnsicht.von(
    SchafStand s,
    double schlafMs, {
    required bool ruhig,
  }) {
    if (s.zustand == SchafZustand.schlaeft) {
      if (ruhig) {
        return const SchafAnsicht(
          SchafBild.schlaeft1,
          zzz: (x: 5, y: -11, gross: false),
        );
      }
      final z = schlafMs % 2000 / 2000;
      return SchafAnsicht(
        (schlafMs ~/ 800).isEven ? SchafBild.schlaeft1 : SchafBild.schlaeft2,
        zzz: (
          x: 5 + (z * 3).round(),
          y: -11 - (z * 9).round(),
          gross: z >= 0.5,
        ),
      );
    }
    final links = s.schautLinks;
    if (ruhig) return SchafAnsicht(SchafBild.steht, links: links);
    if (s.zustand == SchafZustand.wachtAuf) {
      // Hüpfer: 100 ms hoch (sanft raus), 100 ms zurück (sanft rein).
      final t = ((s.wachMs! - 150) / 100).clamp(0.0, 2.0);
      return SchafAnsicht(
        SchafBild.steht,
        hub: (3 * (1 - (1 - t) * (1 - t))).round(),
        links: links,
      );
    }
    if (s.laeuft) {
      return (s.gangMs ~/ 150).isEven
          ? SchafAnsicht(SchafBild.steht, links: links)
          : SchafAnsicht(SchafBild.tapst, hub: 1, links: links);
    }
    return SchafAnsicht(
      s.gangMs % 2000 >= 1800 ? SchafBild.wackelt : SchafBild.steht,
      links: links,
    );
  }
}

/// Ansage eines Schäfchens, `null`, wenn es unter dem Nebel schläft.
String? schafAnsage(LevelSession session, SchafStand s) =>
    s.zustand != SchafZustand.schlaeft
    ? 'Schäfchen folgt dir'
    : session.unterNebel(s.platz)
    ? null
    : 'Schäfchen, schläft';

/// Mitte des Schäfchens in Welt-Pixeln.
Offset schafOrt(WorldLayout layout, SchafStand s) =>
    layout.cellCenter(s.ort.x, s.ort.y);

/// Zeichnet die Schäfchen und den Begleiter, alle hinter der Figur: schlafende
/// Schäfchen, dann die Kette von hinten nach vorn und der Begleiter. Am Nebel
/// aufgerückte Schäfchen liegen vor ihm (LA-78).
class KetteComponent extends Component {
  KetteComponent(
    this.session,
    this.layout,
    this.player,
    this.begleiter,
    this.world,
  ) : super(priority: 3);

  final LevelSession session;
  final WorldLayout layout;
  final PlayerComponent player;

  /// Bild des Begleiters.
  final PixelSprite begleiter;
  final DreamWorld world;
  double t = 0;

  /// Weg des Begleiters, solange noch kein Schäfchen wach ist: gemessen am
  /// vorigen Bild der Figur und ohne Zellmitten.
  final SpurVerlauf _allein = SpurVerlauf(behalten: 40, mindestSchritt: 1);
  static const _abstandAllein = 15.0;

  @override
  void update(double dt) {
    t += dt;
    _allein.weiter(Point(player.position.x, player.position.y));
  }

  /// Mitte des Begleiters in Welt-Pixeln.
  Offset get begleiterOrt {
    if (session.herde.kette.isNotEmpty) {
      final p = session.herde.begleiter;
      if (p != null) return layout.cellCenter(p.x, p.y);
    }
    final p = _allein.hinter(_abstandAllein);
    return p == null
        ? Offset(player.position.x - 11, player.position.y + 2)
        : Offset(p.x, p.y);
  }

  @override
  void render(Canvas canvas) {
    final g = Px(canvas);
    final herde = session.herde;
    for (final s in herde.staende) {
      if (s.zustand == SchafZustand.schlaeft && !session.unterNebel(s.platz)) {
        _zeichneSchaf(g, s);
      }
    }
    for (final s in herde.kette.reversed) {
      if (!s.aufgerueckt) _zeichneSchaf(g, s);
    }
    _zeichneBegleiter(g);
    for (final s in herde.kette.reversed) {
      if (s.aufgerueckt) _zeichneSchaf(g, s);
    }
    g.flush();
  }

  void _zeichneSchaf(Px g, SchafStand s) {
    final a = SchafAnsicht.von(
      s,
      session.herde.schlafMs,
      ruhig: session.animationenAus,
    );
    final ort = schafOrt(layout, s);
    final x = ort.dx.roundToDouble(), y = ort.dy.roundToDouble();
    final sprite = schafSprite(a.bild);
    // Die Unterkante liegt 4 px unter der Mitte.
    g.image(sprite.image, x - 8, y + 5 - sprite.height - a.hub, flip: a.links);
    final z = a.zzz;
    if (z != null) zeichneSchafZ(g, x + z.x, y + z.y, gross: z.gross);
  }

  void _zeichneBegleiter(Px g) {
    final pos = begleiterOrt;
    final x = pos.dx.roundToDouble(), y = pos.dy.roundToDouble();
    g.rect(x - 4, y + 6, 8, 2, world.shadow);
    final bob = ((t * 3).floor() + 1) % 2;
    final faceLeft = pos.dx > player.position.x;
    g.image(begleiter.image, x - 8, y - 9 - bob, flip: faceLeft);
  }
}
