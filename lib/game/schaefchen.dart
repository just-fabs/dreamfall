// Schäfchen und Begleiter hinter der Figur, dazu das Bett am Tor (UX-Spec
// 11.2, Design-Spec 1.4, 1.5 und 1.9).
//
// Wecken, Kette und alle Uhren stecken in `Schafherde`. Hier steht nur,
// welches Bild dazu gehört und wo es liegt.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/abgabe.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/spur_verlauf.dart';
import 'package:dreamfall/game/components.dart' show PlayerComponent;
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/pixel/bett_sprite.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:flame/components.dart';

/// Ein Z: sein linkes oberes weißes Pixel ab der Zellmitte (am Bett ab dessen
/// Ecke) und ob es groß ist.
typedef SchafZ = ({int x, int y, bool gross});

/// Was von einem Schäfchen gerade zu sehen ist.
class SchafAnsicht {
  const SchafAnsicht(this.bild, {this.hub = 0, this.links = false, this.zzz});

  final SchafBild bild;

  /// So viele px liegt das Bild höher.
  final int hub;

  /// Nach links gespiegelt.
  final bool links;

  /// Die Z über dem schlafenden Schäfchen im Seitengang, sonst `null`.
  final List<SchafZ>? zzz;

  /// [schlafMs]: Uhr für Atmen und Zzz. [ruhig]: „Animationen entfernen“,
  /// ohne Zwischenbilder und Schleifen.
  factory SchafAnsicht.von(
    SchafStand s,
    double schlafMs, {
    required bool ruhig,
  }) {
    if (s.zustand == SchafZustand.schlaeft) {
      if (ruhig) {
        return SchafAnsicht(SchafBild.schlaeft1, zzz: _zweiZ.first);
      }
      return SchafAnsicht(
        _atmet(schlafMs),
        zzz: _zweiZ[schlafMs ~/ 400 % _zweiZ.length],
      );
    }
    if (s.zustand == SchafZustand.imBett) {
      // Das Z gehört zum Bett, siehe [bettZzz].
      return SchafAnsicht(ruhig ? SchafBild.schlaeft1 : _atmet(schlafMs));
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

  static SchafBild _atmet(double schlafMs) =>
      (schlafMs ~/ 800).isEven ? SchafBild.schlaeft1 : SchafBild.schlaeft2;
}

/// Die sechs Stufen des kleinen und des großen Z zu je 400 ms (Design-Spec
/// 1.4). Sie berühren weder einander noch das Schäfchen.
const List<List<SchafZ>> _zweiZ = [
  [(x: 5, y: -11, gross: false), (x: 9, y: -19, gross: true)],
  [(x: 5, y: -11, gross: false), (x: 9, y: -20, gross: true)],
  [(x: 5, y: -12, gross: false), (x: 10, y: -21, gross: true)],
  [(x: 6, y: -13, gross: false), (x: 10, y: -22, gross: true)],
  [(x: 5, y: -12, gross: false), (x: 10, y: -21, gross: true)],
  [(x: 5, y: -11, gross: false), (x: 9, y: -20, gross: true)],
];

/// Ein Z, das in 2 s ab ([x], [y]) 9 px steigt und zur Hälfte groß wird.
SchafZ _zzz(int x, int y, double ms) {
  final z = ms % 2000 / 2000;
  return (x: x + (z * 3).round(), y: y - (z * 9).round(), gross: z >= 0.5);
}

/// Das Z über dem Bett, gemessen ab dessen Ecke. Es beginnt 700 ms nach der
/// ersten Abgabe.
SchafZ? bettZzz(LevelSession session, {required bool ruhig}) {
  final abgaben = session.herde.abgaben;
  if (abgaben.isEmpty) return null;
  if (ruhig) return (x: 21, y: -11, gross: false);
  final ms = abgaben.first.ms - Abgabe.zzzMs;
  return ms < 0 ? null : _zzz(21, -11, ms);
}

/// Obere linke Ecke eines liegenden Schäfchens ab der Ecke des Betts. Hat das
/// Level zwei, liegt das zweite hinter dem ersten.
Offset bettVersatz(LevelSession session, SchafStand s) =>
    session.herde.staende.length < 2
    ? const Offset(1, -5)
    : s.bettPlatz == 0
    ? const Offset(-3, -5)
    : const Offset(5, -7);

/// Obere linke Ecke des Sterns, der über einem Schäfchen im Bett hochspringt,
/// vor dem Sprung.
Offset schafSternOrt(WorldLayout layout, LevelSession session, SchafStand s) {
  final x = session.herde.staende.length < 2 ? 4.0 : 3.0 + 3 * s.bettPlatz!;
  return layout.bettOrt! + bettVersatz(session, s) + Offset(x, -8);
}

/// Ansage eines Schäfchens, `null`, wenn es unter dem Nebel schläft.
String? schafAnsage(LevelSession session, SchafStand s) =>
    s.zustand == SchafZustand.imBett
    ? 'Schäfchen im Bett'
    : s.zustand != SchafZustand.schlaeft
    ? 'Schäfchen folgt dir'
    : session.unterNebel(s.platz)
    ? null
    : 'Schäfchen, schläft';

/// Mitte des Schäfchens in Welt-Pixeln.
Offset schafOrt(WorldLayout layout, SchafStand s) =>
    s.zustand == SchafZustand.imBett
    ? layout.bettOrt! + const Offset(bettBreite / 2, 0)
    : layout.cellCenter(s.ort.x, s.ort.y);

/// Das leere Bett (Ebene: über den Wänden, unter dem Tor). Es steht ab
/// Levelbeginn da, wenn das Level ein Schäfchen hat.
class BettComponent extends Component {
  BettComponent(this.session, this.layout, this.welt) : super(priority: 0);

  final LevelSession session;
  final WorldLayout layout;
  final DreamWorld welt;

  @override
  void render(Canvas canvas) {
    final ort = layout.bettOrt;
    if (ort == null || session.herde.staende.isEmpty) return;
    drawPixelImage(canvas, bettSprite(welt).image, ort.dx, ort.dy);
  }
}

final _gold = hex('#ffd25e');
final _licht = hex('#fff6c2');

/// Der kleine Lichtstoß als Ring um das Bett (Ebene: über dem Nebel). Die
/// Tor-Laterne und das Z bleiben frei, bis zu den Schäfchen reicht er nicht.
class BettLichtComponent extends Component {
  BettLichtComponent(this.session, this.layout) : super(priority: 20);

  final LevelSession session;
  final WorldLayout layout;

  /// Dichte des Lichts: 0 keines, 1 halb, 2 voll.
  int get stufe {
    if (session.animationenAus) return 0;
    var stufe = 0;
    for (final a in session.herde.abgaben) {
      if (a.ms < Abgabe.lichtMs || a.ms >= Abgabe.endeMs) continue;
      stufe = max(stufe, a.ms < Abgabe.lichtHalbMs ? 2 : 1);
    }
    return stufe;
  }

  @override
  void render(Canvas canvas) {
    final ort = layout.bettOrt, stufe = this.stufe;
    if (ort == null || stufe == 0) return;
    final z = bettZzz(session, ruhig: false);
    final zzz = z == null
        ? Rect.zero
        : Rect.fromLTWH(ort.dx + z.x - 1, ort.dy + z.y - 1, 5, z.gross ? 7 : 6);
    final (r, c) = layout.pfosten[layout.bettRechts ? 1 : 0];
    final laterne = Rect.fromLTWH(layout.tileX(c) + 4, layout.tileY(r), 8, 7);
    double q(int x, int y, int a, int b) => x * x / (a * a) + y * y / (b * b);
    final g = Px(canvas);
    for (var dy = -16; dy <= 16; dy++) {
      for (var dx = -20; dx <= 20; dx++) {
        if (q(dx, dy, 13, 9) < 1 || q(dx, dy, 20, 16) >= 1) continue;
        final x = ort.dx.toInt() + 9 + dx, y = ort.dy.toInt() + 1 + dy;
        final mitte = Offset(x + 0.5, y + 0.5);
        if (laterne.contains(mitte) || zzz.contains(mitte)) continue;
        final innen = q(dx, dy, 17, 13) < 1;
        if (2 * bayer[y & 3][x & 3] < (innen ? 9 : 5) * stufe) {
          g.px(x, y, innen ? _gold : _licht);
        }
      }
    }
    g.flush();
  }
}

/// Obere linke Ecke eines Schäfchens im Sprung zum Bett und ob es nach links
/// springt.
(Offset, bool) sprungOrt(
  WorldLayout layout,
  LevelSession session,
  SchafStand s,
) {
  final m = layout.cellCenter(s.ort.x, s.ort.y);
  final von = Offset(m.dx.roundToDouble() - 8, m.dy.roundToDouble() - 5);
  final nach = layout.bettOrt! + bettVersatz(session, s);
  final t = s.sprung;
  final o = Offset.lerp(von, nach, t)!;
  return (
    Offset(o.dx.roundToDouble(), (o.dy - 6 * 4 * t * (1 - t)).roundToDouble()),
    nach.dx < von.dx,
  );
}

/// Zeichnet die Schäfchen und den Begleiter, alle hinter der Figur: schlafende
/// Schäfchen, die im Bett, dann die Kette von hinten nach vorn, die gerade
/// zum Bett hüpfen und der Begleiter. Am Nebel aufgerückte Schäfchen liegen
/// vor ihm (LA-78).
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
    if (session.herde.geweckt) {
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
    _zeichneBett(g);
    final laufende = herde.laufende.reversed;
    for (final s in laufende) {
      if (!s.aufgerueckt) _zeichneSchaf(g, s);
    }
    for (final s in herde.staende) {
      if (s.abgesprungen && s.zustand == SchafZustand.wirdAbgegeben) {
        _zeichneSprung(g, s);
      }
    }
    _zeichneBegleiter(g);
    for (final s in laufende) {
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
    for (final z in a.zzz ?? const <SchafZ>[]) {
      zeichneSchafZ(g, x + z.x, y + z.y, gross: z.gross);
    }
  }

  /// Die Schäfchen im Bett, das hintere zuerst, und der Bettrand davor.
  void _zeichneBett(Px g) {
    final ort = layout.bettOrt;
    final drin = [
      for (final s in session.herde.staende)
        if (s.zustand == SchafZustand.imBett) s,
    ]..sort((a, b) => b.bettPlatz! - a.bettPlatz!);
    if (ort == null || drin.isEmpty) return;
    final ruhig = session.animationenAus;
    for (final s in drin) {
      final a = SchafAnsicht.von(s, session.herde.schlafMs, ruhig: ruhig);
      final sprite = schafSprite(a.bild);
      final o = ort + bettVersatz(session, s);
      g.image(sprite.image, o.dx, o.dy + 10 - sprite.height);
    }
    g.image(
      bettSprite(world, nurRand: true).image,
      ort.dx,
      ort.dy + bettRandAb,
    );
    final z = bettZzz(session, ruhig: ruhig);
    if (z != null) zeichneSchafZ(g, ort.dx + z.x, ort.dy + z.y, gross: z.gross);
  }

  /// Der Bogen vom Platz in der Kette zum Bett, 6 px hoch.
  void _zeichneSprung(Px g, SchafStand s) {
    final (o, links) = sprungOrt(layout, session, s);
    g.image(schafSprite(SchafBild.steht).image, o.dx, o.dy, flip: links);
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
