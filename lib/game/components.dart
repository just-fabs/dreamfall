import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/tor_ansicht.dart';
import 'package:dreamfall/core/versteck_stand.dart';
import 'package:dreamfall/game/laternen.dart';
import 'package:dreamfall/game/nebel_form.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/game/world_tiles.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/laterne_sprite.dart' show LaternenBild;
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/pixel/tor_sprites.dart';
import 'package:dreamfall/pixel/world_sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart' show animationenAus;
import 'package:flame/components.dart';

typedef VisibleRect = Rect Function();

final _funkelCreme = hex('#fff6d6');
final _sparkBlue = hex('#c8f6ff');
final _white = hex('#ffffff');
final _pondHi = hex('#b7e3fa');
final _fly1 = hex('#fff6c2');
final _fly2 = hex('#f2d98a');
final _sugar1 = hex('#ffe07a');
final _sugar2 = hex('#f2c14e');
final _bushOl = hex('#3d6e4a');
final _bush = hex('#4f8a5d');
final _bushHi = hex('#6fb07d');
final _track = hex('#8a5a32');
final _trackTie = hex('#5b3b20');
final _shootingStar = hex('#fff6c2');

/// Das vorgerenderte, unbewegte Level.
class StaticWorldComponent extends Component {
  StaticWorldComponent(this.image, {super.priority});

  final ui.Image image;

  @override
  void render(Canvas canvas) => drawPixelImage(canvas, image, 0, 0);
}

/// Das Tor (UX-Spec 9.5, Stufe 3c): Pfosten-Laternen, Tor-Sprite je Welt und
/// Kristall-Schloss. Ebene: über Wänden, unter Kristallen, Tür, Sternchen und
/// Figur (9.1). Der Zeitpunkt des Öffnens kommt aus der Session (Teil b);
/// eigene Uhren gibt es nur fürs Stupsen und fürs Funkeln nach „offen“, denn
/// die Uhr der Session hört bei „offen“ auf.
class TorComponent extends Component {
  TorComponent(this.session, this.layout, this.welt, this.ruht)
    : super(priority: 1);

  final LevelSession session;
  final WorldLayout layout;
  final DreamWorld welt;

  /// Pause, Karte, Minigame und Levelende: alle Animationen stehen still.
  final bool Function() ruht;

  double? _stupserMs;
  double _offenMs = 0;

  /// Stupser: das Tor wackelt, der Umriss des Schlosses leuchtet.
  void stupse() => _stupserMs = 0;

  /// Zeit seit dem Stupser in ms (`null`: kein Stupser läuft). Zum Testen.
  double? get stupserMs => _stupserMs;

  TorAnsicht get ansicht => TorAnsicht.von(
    ms: session.torOeffnenMs,
    offenMs: session.torOffen && !session.animationenAus ? _offenMs : null,
    stupserMs: _stupserMs,
    ruhig: session.animationenAus,
  );

  @override
  void update(double dt) {
    if (ruht()) return;
    final s = _stupserMs;
    if (s != null) {
      final n = s + dt * 1000;
      _stupserMs = n >= StupserZeiten.dauer(ruhig: session.animationenAus)
          ? null
          : n;
    }
    if (session.torOffen) _offenMs += dt * 1000;
  }

  @override
  void render(Canvas canvas) {
    final kachel = layout.torKachel;
    if (kachel == null) return;
    final (r, c) = kachel;
    final x = layout.tileX(c), y = layout.tileY(r);
    final a = ansicht;
    final g = Px(canvas);

    // Pfosten-Laternen: 6 × 5 bei (5,1) auf der Deckfläche.
    final lampen = laternenFarben(a.laternenAn);
    for (final (pr, pc) in layout.pfosten) {
      g.spr(laterneRaster, lampen, layout.tileX(pc) + 5, layout.tileY(pr) + 1);
    }

    final dx = a.wackelDx;
    g.image(torSprite(welt, a.bild).image, x + dx, y);
    if (a.schlossSichtbar) {
      g.spr(
        schlossRaster,
        schlossFarben(a.schlossFarbe, umriss: a.schlossUmriss),
        x + 5 + dx,
        y + 4,
      );
    }
    // Drei Funkel-Kreuze steigen aus dem Durchgang 8 px auf.
    for (final e in a.funkeln.entries) {
      final px = x + const [4, 11, 7][e.key];
      final py = y + 6 - (e.value * TorZeiten.funkelHub).round();
      sparkle(g, px, py, true);
    }
    g.flush();
  }
}

/// Lichtfaden (9.5): fünf Funkel-Kreuze fliegen vom Kristall 1 zum Schloss, in
/// gerader Linie in Bildschirm-Koordinaten. Ebene: über Nebel und Lichtstoß
/// (9.1). Liegt das Schloss außerhalb des Bildes, endet der Faden an der
/// Stelle des Wegweisers (L3-08), sonst am Bildrand in Richtung Tor.
class TorFadenComponent extends Component {
  TorFadenComponent(
    this.session,
    this.layout,
    this.sichtbar, {
    this.endeAmWegweiser,
  }) : super(priority: 21);

  /// Weltpunkt des Wegweisers, solange er auf das Tor zeigt. Liegt das Tor
  /// außerhalb des Bildes, läuft der Faden dorthin (L3-08).
  final Offset? Function()? endeAmWegweiser;

  final LevelSession session;
  final WorldLayout layout;
  final VisibleRect sichtbar;

  /// Randabstand, damit das Kreuz am Bildrand ganz zu sehen ist.
  static const rand = 4.0;

  /// Anfang und Ende der Linie in Weltkoordinaten; das Ende ist am Bildrand
  /// abgeschnitten, wenn das Schloss nicht im Bild liegt.
  (Offset, Offset)? linie() {
    final kachel = layout.torKachel;
    if (kachel == null || session.plan.crystals.isEmpty) return null;
    final k = session.plan.crystals.first;
    final m = layout.cellCenter(k.x.toDouble(), k.y.toDouble());
    final von = Offset(m.dx, m.dy - 2);
    final (r, c) = kachel;
    var nach = Offset(layout.tileX(c) + 8.0, layout.tileY(r) + 7.0);
    final fenster = sichtbar().deflate(rand);
    if (!fenster.contains(nach)) nach = endeAmWegweiser?.call() ?? nach;
    return (von, begrenze(von, nach, fenster));
  }

  /// Schneidet die Strecke [von] → [nach] am Rand von [fenster] ab.
  static Offset begrenze(Offset von, Offset nach, Rect fenster) {
    if (fenster.contains(nach) || !fenster.contains(von)) return nach;
    var t = 1.0;
    final d = nach - von;
    void achse(double a, double da, double lo, double hi) {
      if (da > 0) t = min(t, (hi - a) / da);
      if (da < 0) t = min(t, (lo - a) / da);
    }

    achse(von.dx, d.dx, fenster.left, fenster.right);
    achse(von.dy, d.dy, fenster.top, fenster.bottom);
    return von + d * t.clamp(0.0, 1.0);
  }

  @override
  void render(Canvas canvas) {
    final ans = TorAnsicht.von(
      ms: session.torOeffnenMs,
      ruhig: session.animationenAus,
    );
    if (ans.faden.isEmpty) return;
    final l = linie();
    if (l == null) return;
    final g = Px(canvas);
    for (final p in ans.faden) {
      final o = Offset.lerp(l.$1, l.$2, p)!;
      sparkle(g, o.dx.round(), o.dy.round(), true);
    }
    g.flush();
  }
}

/// Tür, Kristalle und animierte Deko im Labyrinth.
class LevelObjectsComponent extends Component {
  LevelObjectsComponent(this.session, this.layout, this.decor)
    : super(priority: 1);

  final LevelSession session;
  final WorldLayout layout;
  final List<Decor> decor;
  double t = 0;

  @override
  void update(double dt) => t += dt;

  @override
  void render(Canvas canvas) {
    final l = layout;
    final g = Px(canvas);

    final dx = l.tileX(l.doorCol), dy = l.tileY(0);
    if (session.doorOpen) {
      g.image(doorOpen.image, dx, dy);
      for (var k = 0; k < 4; k++) {
        final a = t * 2 + k * 1.57;
        sparkle(
          g,
          (dx + 8 + cos(a) * 11).round(),
          (dy + 8 + sin(a) * 9).round(),
          ((t * 4).floor() + k).isEven,
        );
      }
    } else {
      g.image(lockSprite.image, dx + 5, dy + 8);
    }

    for (final d in decor) {
      final x = l.tileX(d.c), y = l.tileY(d.r);
      if (d.type == 'sheep') {
        final ph = (t * 0.6 + d.c * 0.3) % 1;
        drawZ(
          g,
          x + 12 + (ph * 3).round(),
          y + 2 - (ph * 10).round(),
          ph > 0.5,
        );
      } else if (d.type == 'pond') {
        final k = (t * 3).floor() % 4;
        g.rect(x + 3 + k * 2, y + 11, 2, 1, _pondHi);
      } else if (d.type == 'star') {
        if (sin(t * 2 + d.r) > 0.7) sparkle(g, x + 7, y + 4, true);
      } else {
        _animatedDecor(g, d, x, y);
      }
    }

    var i = 0;
    for (final c in session.plan.crystals) {
      final (r, col) = l.cellTile(c);
      final x = l.tileX(col), y = l.tileY(r);
      final solved = session.solved.contains(c);
      final bob = (sin(t * 2.4 + i) * 1.2).round();
      g.image((solved ? crystalDone : crystalOpen).image, x, y + bob - 1);
      if (!solved) {
        for (var k = 0; k < 3; k++) {
          final a = t * 2 + k * 2.1;
          final sx = (x + 8 + cos(a) * 9).round();
          final sy = (y + 5 + sin(a) * 6).round();
          g.px(sx, sy, _white);
          if (((t * 4).floor() + k).isOdd) {
            g.px(sx - 1, sy, _sparkBlue);
            g.px(sx + 1, sy, _sparkBlue);
            g.px(sx, sy - 1, _sparkBlue);
            g.px(sx, sy + 1, _sparkBlue);
          }
        }
      }
      i++;
    }
    g.flush();
  }

  /// Bewegte Deko von Welt 3 und 4 (Spec 5.1/5.2).
  void _animatedDecor(Px g, Decor d, double x, double y) {
    switch (d.type) {
      case 'seegras':
        // 3 Halme wiegen sanft (2 Frames)
        final b = ((t * 1.4 + d.c * 0.37).floor()).isEven;
        g.image((b ? seegrasA : seegrasB).image, x + 3, y + 4);
      case 'muschel':
        if (sin(t * 2 + d.r * 1.3) > 0.85) sparkle(g, x + 7, y + 8, true);
      case 'seestern':
        final ph = (t * 0.5 + d.c * 0.2) % 1;
        drawZ(g, x + 12 + (ph * 3).round(), y + 1 - (ph * 9).round(), ph > 0.5);
      case 'blasen':
        // 3 kleine Blasen steigen vom Sandhaufen auf (Schleife)
        for (var k = 0; k < 3; k++) {
          final ph = (t * 0.45 + k / 3 + d.c * 0.13) % 1;
          _bubble(
            g,
            x + 6 + (sin(ph * 7 + k * 2) * 2).round() + k,
            y + 9 - (ph * 13).round(),
          );
        }
      case 'gummi':
        final ph = (t * 0.5 + d.c * 0.2) % 1;
        drawZ(g, x + 11 + (ph * 3).round(), y - 1 - (ph * 8).round(), ph > 0.5);
      case 'teich':
        // Mond-Spiegelung funkelt
        if ((t * 1.5 + d.r).floor() % 3 != 0) sparkle(g, x + 8, y + 6, true);
      case 'lollipop':
        // Spirale dreht sich (2 Frames)
        final b = ((t * 1.6 + d.r * 0.3).floor()).isEven;
        g.image((b ? lollipopA : lollipopB).image, x + 2, y + 1);
    }
  }
}

final _bubbleRim = hex('#8fc4c4');
final _bubbleFill = hex('#cfeeee');

/// Kleine Blase (3 × 3): heller Kern, Rand dunkel genug für hellen Sand.
void _bubble(Px g, num x, num y) {
  for (final (dx, dy) in [(1, 0), (0, 1), (2, 1), (1, 2)]) {
    g.px(x + dx, y + dy, _bubbleRim);
  }
  g.px(x + 1, y + 1, _bubbleFill);
  g.px(x, y, _white);
}

// ---------------------------------------------------------------------------
// Traumbewohner am Kartenrand, auf den Außenwänden und im Himmel.

class _Dweller {
  _Dweller(this.kind, this.x, this.y, this.phase, {this.right = false});

  final String kind;
  final double x;
  final double y;
  final double phase;
  final bool right;
}

class DwellersComponent extends Component {
  DwellersComponent(this.layout, this.world, int seed, this.visible)
    : super(priority: 2) {
    _place(Random(seed ^ 0xd3e11));
  }

  final WorldLayout layout;
  final DreamWorld world;
  final VisibleRect visible;
  final List<_Dweller> _margin = [];
  final List<_Dweller> _wallTop = [];
  double t = 0;

  void _place(Random rng) {
    final l = layout;
    final kinds = switch (world) {
      DreamWorld.wolkenwiese => [
        'snail', 'bunny', 'owl', 'hedgehog', 'butterfly', 'bunny', 'snail', //
      ],
      DreamWorld.spielzimmer => [
        'mouse', 'duck', 'top', 'starbuddy', 'mouse', 'top', 'duck', //
      ],
      DreamWorld.unterwasser => [
        'schildkroete', 'seepferdchen', 'qualle', 'krebs', 'fischschwarm',
        'oktopus', //
      ],
      DreamWorld.suesswald => [
        'gummibaer', 'lebkuchen', 'bonbonschnecke', 'zuckerschaf', 'eule',
        'kaefer', //
      ],
    };
    var k = rng.nextInt(kinds.length);
    var right = rng.nextBool();
    for (
      var y = l.mazeTop + 20;
      y < l.mazeBottom - 10;
      y += 46 + rng.nextInt(30)
    ) {
      right = rng.nextInt(3) == 0 ? right : !right;
      _margin.add(
        _Dweller(
          kinds[k % kinds.length],
          0,
          y,
          rng.nextDouble() * 10,
          right: right,
        ),
      );
      k++;
    }
    for (var r = 3; r < l.rows - 3; r += 5 + rng.nextInt(5)) {
      _wallTop.add(
        _Dweller(
          'walltop',
          0,
          r.toDouble(),
          rng.nextDouble() * 10,
          right: rng.nextBool(),
        ),
      );
    }
  }

  @override
  void update(double dt) => t += dt;

  double _marginX(_Dweller d, int w, double wiggle) {
    final l = layout;
    final room = l.side - w - 10;
    final base = d.right ? l.mazeRight + 6 : 4.0;
    return base + (room / 2) + wiggle.clamp(-room / 2, room / 2);
  }

  @override
  void render(Canvas canvas) {
    final v = visible().inflate(24);
    final g = Px(canvas);
    _sky(g, v);
    for (final d in _margin) {
      if (d.y < v.top || d.y > v.bottom) continue;
      _drawMargin(g, d);
    }
    for (final d in _wallTop) {
      final y = layout.tileY(d.y.toInt());
      if (y < v.top || y > v.bottom) continue;
      _drawWallTop(g, d, y);
    }
    g.flush();
  }

  void _drawMargin(Px g, _Dweller d) {
    final p = t + d.phase;
    switch (d.kind) {
      case 'snail':
        // kriecht langsam hin und her
        final s = sin(p * 0.25);
        final x = _marginX(d, snailSprite.width, s * 10);
        g.image(snailSprite.image, x, d.y, flip: cos(p * 0.25) < 0);
      case 'hedgehog':
        final breathe = (p * 0.8).floor() % 2;
        final x = _marginX(d, hedgehogSprite.width, 0);
        g.image(hedgehogSprite.image, x, d.y - breathe);
        final ph = (p * 0.5) % 1;
        drawZ(
          g,
          x + 12 + (ph * 3).round(),
          d.y - 4 - (ph * 10).round(),
          ph > 0.5,
        );
      case 'bunny':
        // guckt hinter einem Busch hervor
        final cyc = p % 7;
        final rise = cyc < 1
            ? cyc
            : cyc < 4
            ? 1.0
            : cyc < 5
            ? 5 - cyc
            : 0.0;
        final x = _marginX(d, 14, 0);
        g.image(
          bunnySprite.image,
          x + 2,
          d.y + 2 + (1 - rise) * 9 - (cyc > 2 && cyc < 2.3 ? 1 : 0),
        );
        _bushFront(g, x, d.y + 9);
      case 'owl':
        final x = _marginX(d, owlSprite.width, 0);
        final blink = (p % 3.4) < 0.18;
        g.image(
          (blink ? owlBlinkSprite : owlSprite).image,
          x,
          d.y,
          flip: (p / 5).floor().isOdd,
        );
        // Ast
        g.rect(x - 3, d.y + 12, owlSprite.width + 6, 2, hex('#7a4a2a'));
        g.rect(x - 3, d.y + 12, owlSprite.width + 6, 1, hex('#a0703f'));
      case 'butterfly':
        final bx = _marginX(d, 7, sin(p * 0.7) * 8);
        final by = d.y + cos(p * 1.1) * 10;
        final open = (p * 6).floor().isEven;
        g.image((open ? butterflyOpen : butterflyClosed).image, bx, by);
      case 'mouse':
        final s = sin(p * 0.6);
        final x = _marginX(d, mouseA.width, s * 9);
        final frame = (p * 8).floor().isEven ? mouseA : mouseB;
        g.image(frame.image, x, d.y, flip: cos(p * 0.6) > 0);
      case 'duck':
        final x = _marginX(d, duckSprite.width, sin(p * 0.4) * 4);
        final bob = (sin(p * 2) * 1.2).round();
        g.image(duckSprite.image, x, d.y + bob, flip: cos(p * 0.4) < 0);
      case 'top':
        final x = _marginX(d, topA.width, sin(p * 1.5) * 3);
        final frame = (p * 10).floor().isEven ? topA : topB;
        g.image(frame.image, x, d.y);
      case 'starbuddy':
        final x = _marginX(d, starBuddyA.width, 0);
        final frame = (p * 2).floor().isEven ? starBuddyA : starBuddyB;
        g.image(frame.image, x, d.y + (sin(p * 1.6) * 1.5).round());
      default:
        _drawMarginTraum(g, d, p);
    }
  }

  /// Pendelt mit [speed] px/s zwischen -[range] und +[range]. Zweiter Wert:
  /// läuft gerade nach links.
  (double, bool) _pendel(double p, double speed, double range) {
    final period = 4 * range / speed;
    final k = (p % period) / period;
    final left = k >= 0.5;
    final off = (k < 0.5 ? (k * 4 - 1) : (3 - k * 4)) * range;
    return (off, left);
  }

  /// Wie [_pendel], steht aber nach jeder Strecke still (Krebs, Käfer).
  (double, bool, bool) _pendelPause(double p, double speed, double range) {
    final walk = 2 * range / speed, rest = 3.0;
    final cycle = 2 * (walk + rest);
    final m = p % cycle;
    if (m < walk) return (-range + m * speed, false, true);
    if (m < walk + rest) return (range, false, false);
    if (m < 2 * walk + rest) {
      return (range - (m - walk - rest) * speed, true, true);
    }
    return (-range, true, false);
  }

  /// Traumbewohner von Welt 3 und 4 (Spec 5.1/5.2).
  void _drawMarginTraum(Px g, _Dweller d, double p) {
    switch (d.kind) {
      // ---------------- Unterwasser-Traum
      case 'schildkroete':
        // schwimmt sehr langsam (1 px/s), Flossen schlagen
        final (off, left) = _pendel(p, 1, 6);
        final x = _marginX(d, turtleA.width, off);
        final frame = (p * 1.6).floor().isEven ? turtleA : turtleB;
        g.image(frame.image, x, d.y + (sin(p * 0.6) * 1.5).round(), flip: left);
      case 'seepferdchen':
        // schaukelt auf der Stelle
        final x = _marginX(d, seahorseSprite.width, sin(p * 1.1) * 1.5);
        g.image(seahorseSprite.image, x, d.y + (sin(p * 1.4) * 2).round());
      case 'qualle':
        // pulsiert (Schirm 2 Frames), Fäden wehen
        final x = _marginX(d, jellyA.width, sin(p * 0.4) * 4);
        final frame = (p * 1.6).floor().isEven ? jellyA : jellyB;
        g.image(frame.image, x, d.y + (sin(p * 0.8) * 5).round());
      case 'krebs':
        // läuft seitlich, bleibt stehen, blinzelt
        final (off, left, walking) = _pendelPause(p, 4, 6);
        final x = _marginX(d, crabA.width, off);
        final blink = !walking && (p % 3.4) < 0.18;
        final frame = blink
            ? crabBlink
            : (walking && (p * 8).floor().isOdd ? crabB : crabA);
        g.image(frame.image, x, d.y + 2, flip: left);
      case 'fischschwarm':
        // 5 kleine Fische ziehen in Reihe, wechseln die Richtung
        final (off, left) = _pendel(p, 5, 5);
        final x = _marginX(d, 22, off);
        for (var i = 0; i < 5; i++) {
          final fish = i.isEven ? fischSprite : fisch2Sprite;
          final bob = (sin(p * 2 + i) * 1).round();
          g.image(
            fish.image,
            x + (left ? 14 - i * 3.5 : i * 3.5),
            d.y + i * 5 + bob,
            flip: left,
          );
        }
      case 'oktopus':
        // winkt mit einem Arm alle 4 s
        final x = _marginX(d, octopusWaveA.width, 0);
        final waving = (p % 4) < 1.2;
        final sprite = waving
            ? ((p * 6).floor().isEven ? octopusWaveA : octopusWaveB)
            : octopusA;
        final bob = (sin(p * 1.2) * 1).round();
        g.image(sprite.image, x, d.y + (12 - sprite.height) + bob);
      // ---------------- Süßigkeitenwald
      case 'gummibaer':
        // winkt mit einem Arm alle 3 s
        final x = _marginX(d, gummiWink.width, 0);
        final sprite = (p % 3) < 1 ? gummiWink : gummiA;
        g.image(sprite.image, x, d.y + 1);
      case 'lebkuchen':
        // wippt, blinzelt
        final x = _marginX(d, lebkuchenA.width, 0);
        final blink = (p % 3.2) < 0.18;
        final bob = ((p * 2).floor() % 2);
        g.image((blink ? lebkuchenBlink : lebkuchenA).image, x, d.y + 1 - bob);
      case 'bonbonschnecke':
        // kriecht 1 px pro Sekunde
        final (off, left) = _pendel(p, 1, 8);
        final x = _marginX(d, bonbonSchnecke.width, off);
        g.image(bonbonSchnecke.image, x, d.y + 3, flip: !left);
      case 'zuckerschaf':
        // schläft, Zzz (Gruß an die Wolkenwiese)
        final x = _marginX(d, zuckerwatteSchaf.width, 0);
        final breathe = ((p * 0.8).floor() % 2);
        g.image(zuckerwatteSchaf.image, x, d.y + 3 - breathe);
        final ph = (p * 0.5) % 1;
        drawZ(g, x + 12 + (ph * 3).round(), d.y - (ph * 10).round(), ph > 0.5);
      case 'eule':
        // blinzelt alle 4 s, sitzt auf einer Zuckerstange
        final x = _marginX(d, eulePralin.width, 0);
        final blink = (p % 4) < 0.18;
        g.image((blink ? eulePralinBlink : eulePralin).image, x, d.y);
        final w = eulePralin.width + 8;
        for (var i = 0; i < w; i += 2) {
          g.rect(
            x - 4 + i,
            d.y + 12,
            2,
            2,
            (i ~/ 2).isEven ? _white : hex('#e0605a'),
          );
        }
      case 'kaefer':
        // krabbelt kurz, bleibt stehen
        final (off, left, walking) = _pendelPause(p, 3, 5);
        final x = _marginX(d, kaeferA.width, off);
        final frame = walking && (p * 8).floor().isOdd ? kaeferB : kaeferA;
        g.image(frame.image, x, d.y + 3, flip: left);
    }
  }

  void _bushFront(Px g, double x, double y) {
    for (var yy = 0; yy < 8; yy++) {
      for (var xx = 0; xx < 14; xx++) {
        final d = pow((xx - 6.5) / 7, 2) + pow((yy - 4) / 4.2, 2);
        if (d > 1) continue;
        g.px(
          x + xx,
          y + yy,
          d > 0.75 ? _bushOl : (xx + yy < 7 ? _bushHi : _bush),
        );
      }
    }
  }

  void _drawWallTop(Px g, _Dweller d, double y) {
    final l = layout;
    final c = d.right ? l.cols - 1 : 0;
    final p = t + d.phase;
    if (world == DreamWorld.wolkenwiese) {
      // Vögelchen hüpft auf der Wolkenhecke
      final hop = (p % 2.6) < 0.2 ? 2 : 0;
      final x = l.tileX(c) + 4 + (sin(p * 0.3) * 2).round();
      g.image(birdSprite.image, x, y + 2 - hop, flip: (p / 4).floor().isOdd);
    } else if (world == DreamWorld.unterwasser) {
      // Krebschen trippelt auf der Korallenwand
      final frame = (p * 3).floor().isEven ? crabA : crabB;
      g.image(frame.image, l.tileX(c) + 2 + (sin(p * 0.4) * 2).round(), y - 3);
    } else if (world == DreamWorld.suesswald) {
      // Erdbeer-Käfer sitzt auf dem Lebkuchen
      final frame = (p * 2).floor().isEven ? kaeferA : kaeferB;
      g.image(frame.image, l.tileX(c) + 4, y - 1, flip: d.right);
    } else {
      final frame = (p * 2).floor().isEven ? starBuddyA : starBuddyB;
      g.image(frame.image, l.tileX(c) + 3, y + 2);
    }
  }

  // Himmel: Mond, Wolken, Funkeln, Sternschnuppe, Zug oder Schäfchen.
  void _sky(Px g, Rect v) {
    final l = layout;
    if (v.top > l.sky) return;
    final w = l.width;
    if (world == DreamWorld.unterwasser) return _skyWasser(g, w);
    if (world == DreamWorld.suesswald) return _skyKaramell(g, w);

    // Mond mit Schlafgesicht
    final mx = w - 30, my = 8.0;
    _moon(g, mx, my);
    final ph = (t * 0.5) % 1;
    drawZ(g, mx - 6 - (ph * 4).round(), my + 2 - (ph * 8).round(), ph > 0.5);

    for (var i = 0; i < 9; i++) {
      if (sin(t * 2.2 + i * 1.7) > 0.6) {
        sparkle(g, hash2(i, 15) % w.toInt(), 4 + hash2(i, 16) % 70, true);
      }
    }
    for (var i = 0; i < 3; i++) {
      final speed = 3.0 + i * 1.5;
      final x = ((hash2(i, 7) % w.toInt()) + t * speed) % (w + 30) - 20;
      g.image(cloudSprite.image, x.roundToDouble(), 14.0 + i * 18);
    }
    // Sternschnuppe alle 9 Sekunden
    final sp = t % 9;
    if (sp < 0.9) {
      final k = sp / 0.9;
      final sx = w * 0.15 + k * w * 0.5, sy = 6 + k * 30;
      for (var j = 0; j < 8; j++) {
        if (j.isEven || j < 3) g.px(sx - j * 2, sy - j, _shootingStar);
      }
      sparkle(g, sx.round(), sy.round(), true);
    }

    if (world == DreamWorld.spielzimmer) {
      // Sternenbahn über dem Labyrinth
      final ty = l.sky - 20;
      g.rect(0, ty + 10, w, 1, _track);
      for (var x = 0; x < w; x += 6) {
        g.rect(x, ty + 11, 3, 1, _trackTie);
      }
      final tx = (t * 14) % (w + 60) - 40;
      g.image(wagonSprite.image, tx - 12, ty);
      g.image(wagonSprite.image, tx - 24, ty);
      g.image(trainSprite.image, tx, ty);
      final puff = (t * 2) % 1;
      g.rect(tx + 3 - puff * 6, ty - 3 - puff * 6, 3, 2, _fly1);
      // Papierflieger
      final px = (t * 9 + 40) % (w + 30) - 15;
      g.image(planeSprite.image, px, 50 + sin(t * 0.9) * 6);
    } else {
      // Schäfchen schläft auf einer Wolke und treibt vorbei
      final sx = (t * 4 + 60) % (w + 40) - 30;
      final sy = 60 + sin(t * 0.7) * 2;
      g.image(cloudSprite.image, sx - 1, sy + 6);
      g.image(cloudSprite.image, sx + 7, sy + 6);
      g.image(sheepSprite.image, sx, sy);
      final zp = (t * 0.6) % 1;
      drawZ(g, sx + 13 + (zp * 3).round(), sy - 2 - (zp * 9).round(), zp > 0.5);
    }
  }

  static final _moonFill = hex('#ffe07a');
  static final _moonOl = hex('#b8772a');
  static final _moonCheek = hex('#ffb38a');
  static final _keksFill = hex('#e8c07a');
  static final _keksOl = hex('#a8743a');

  // Unterwasser: Wasseroberfläche mit Mond-Spiegelung, Lichtstrahlen und
  // der schlafende Wal, der in 90 s einmal quer über das obere Band zieht.
  void _skyWasser(Px g, double w) {
    final l = layout;
    // Wasseroberfläche: heller Saum, der leicht wandert
    final surf = hex('#2a8a88');
    for (var x = 0; x < w; x++) {
      if (((x + t * 3) / 5).floor() % 4 == 0) g.px(x, 2, surf);
    }
    // Mond-Spiegelung als blinkender Fleck
    final mx = w - 36, wide = ((t * 1.1).floor() % 3) != 0;
    g.rect(mx, 4, wide ? 14 : 10, 1, hex('#ffe07a'));
    g.rect(mx + (wide ? 3 : 2), 5, wide ? 8 : 6, 1, hex('#fff6c2'));
    g.rect(mx + 5, 7, 4, 1, hex('#ffe07a'));
    // Lichtstrahlen: 3 schräge Dither-Streifen, wandern langsam
    final ray = hex('#2a8a88');
    for (var i = 0; i < 3; i++) {
      final base = ((w * (i + 0.5) / 3 + t * 2.5) % (w + 40)) - 20;
      for (var y = 6; y < l.sky - 14; y++) {
        final x0 = (base + y * 0.45 + i * 6).floor();
        final width = 5 + (y ~/ 20);
        for (var k = 0; k < width; k++) {
          if (bayer[y & 3][(x0 + k) & 3] < 5) g.px(x0 + k, y, ray);
        }
      }
    }
    // Schlafender Wal
    final k = (t / 90) % 1;
    final wx = k * (w + 80) - 60;
    final wy = 30 + sin(t * 0.5) * 2;
    g.image(walSprite.image, wx.roundToDouble(), wy.roundToDouble());
    final ph = (t * 0.5) % 1;
    drawZ(g, wx + 38 + (ph * 4).round(), wy - 4 - (ph * 8).round(), ph > 0.5);
  }

  static final _zuckerWolke = cloudSprite.recolor({
    'o': '#e8b4be', 'w': '#fff0f3', 'W': '#fbd6dc', //
  });

  // Süßigkeitenwald: Keks-Mond, Zuckerwatte-Wolken, funkelnde Zuckerperlen,
  // Rauch aus dem Schornstein des fernen Lebkuchenhauses.
  void _skyKaramell(Px g, double w) {
    final l = layout;
    final mx = w - 30, my = 8.0;
    _moon(g, mx, my, fill: _keksFill, outline: _keksOl, keks: true);
    final ph = (t * 0.5) % 1;
    drawZ(g, mx - 6 - (ph * 4).round(), my + 2 - (ph * 8).round(), ph > 0.5);

    final perlen = [hex('#fff3a0'), hex('#ffb3c6'), hex('#a8f0c8')];
    for (var i = 0; i < 10; i++) {
      if (sin(t * 2.2 + i * 1.7) > 0.5) {
        final x = hash2(i, 15) % w.toInt(), y = 4 + hash2(i, 16) % 66;
        final c = perlen[i % 3];
        g.px(x, y, c);
        g.px(x - 1, y, c);
        g.px(x + 1, y, c);
        g.px(x, y - 1, c);
        g.px(x, y + 1, c);
      }
    }
    for (var i = 0; i < 3; i++) {
      final speed = 3.0 + i * 1.5;
      final x = ((hash2(i, 7) % w.toInt()) + t * speed) % (w + 30) - 20;
      g.image(_zuckerWolke.image, x.roundToDouble(), 14.0 + i * 18);
    }
    // Rauch aus dem Schornstein
    final (sx, sy) = lebkuchenhausRauch(w, l.sky);
    for (var k = 0; k < 4; k++) {
      final q = (t * 0.28 + k * 0.25) % 1;
      final size = 2 + (q * 3).floor();
      g.rect(
        sx + (sin(q * 6 + k) * 3).round(),
        sy - q * 24,
        size,
        size,
        k.isEven ? hex('#fbd6dc') : hex('#fff0f3'),
      );
    }
  }

  void _moon(
    Px g,
    double x,
    double y, {
    Color? fill,
    Color? outline,
    bool keks = false,
  }) {
    final f = fill ?? _moonFill, o = outline ?? _moonOl;
    for (var r = 0; r < moonRows.length; r++) {
      for (var c = 0; c < moonRows[r].length; c++) {
        final ch = moonRows[r][c];
        if (ch == '.') continue;
        if (keks && c == 0 && (r == 3 || r == 4)) continue; // Biss
        g.rect(x + c * 2, y + r * 2, 2, 2, ch == 'o' ? o : f);
      }
    }
    if (keks) {
      for (final (cx, cy) in [(5, 6), (9, 9), (7, 13)]) {
        g.px(x + cx, y + cy, o);
      }
    }
    // geschlossenes Auge und Bäckchen
    g.rect(x + 4, y + 9, 3, 1, hex('#2b2420'));
    g.px(x + 5, y + 13, _moonCheek);
  }
}

// ---------------------------------------------------------------------------

/// Die Spielfigur mit Schatten und kleinem Wipp-Schritt.
class PlayerComponent extends Component {
  PlayerComponent(this.session, this.layout, this.sprite, this.world)
    : super(priority: 4);

  final LevelSession session;
  final WorldLayout layout;
  final PixelSprite sprite;
  final DreamWorld world;

  /// Weltposition (Mitte der Figur). Bewusst keine PositionComponent,
  /// weil wir in Weltkoordinaten zeichnen.
  Vector2 position = Vector2.zero();
  double t = 0;
  bool _faceLeft = false;

  @override
  void update(double dt) {
    t += dt;
    final m = session.mover;
    final c = layout.cellCenter(m.x, m.y);
    position = Vector2(c.dx, c.dy);
    final d = m.moving;
    if (d != null && d.dx != 0) _faceLeft = d.dx < 0;
  }

  @override
  void render(Canvas canvas) {
    final g = Px(canvas);
    final x = position.x.roundToDouble(), y = position.y.roundToDouble();
    g.rect(x - 4, y + 6, 8, 2, world.shadow);
    g.rect(x - 5, y + 7, 10, 1, world.shadow);
    final bob = session.mover.isMoving
        ? ((t * 8).floor() % 2)
        : ((t * 2).floor() % 2);
    g.image(sprite.image, x - 8, y - 9 - bob, flip: _faceLeft);
    g.flush();
  }
}

/// Glühwürmchen und Sternenstaub über dem ganzen Level.
class FirefliesComponent extends Component {
  FirefliesComponent(this.layout, int seed, this.visible, [this.world])
    : super(priority: 6) {
    final rng = Random(seed ^ 0xf1f1);
    final n = (layout.width * layout.height / 2200).round();
    for (var i = 0; i < n; i++) {
      _flies.add((
        rng.nextDouble() * layout.width,
        rng.nextDouble() * layout.height,
        0.3 + rng.nextDouble() * 0.6,
        rng.nextDouble() * 6,
      ));
    }
  }

  final WorldLayout layout;
  final VisibleRect visible;

  /// Welt: Wiese/Spielzimmer Glühwürmchen, Unterwasser Leuchtplankton und
  /// Blasen, Süßigkeitenwald Zucker-Funken.
  final DreamWorld? world;
  final List<(double, double, double, double)> _flies = [];
  double t = 0;

  @override
  void update(double dt) => t += dt;

  @override
  void render(Canvas canvas) {
    final v = visible();
    final g = Px(canvas);
    final h = layout.height;
    final wasser = world == DreamWorld.unterwasser;
    final zucker = world == DreamWorld.suesswald;
    var i = 0;
    for (final (fx, fy, s, p) in _flies) {
      i++;
      if (wasser && i % 6 == 0) {
        // Blase: steigt schneller auf, wackelt
        var y = fy - (t * 11 * s) % h;
        if (y < 0) y += h;
        final x = fx + sin(t * 1.3 + p) * 3;
        if (v.contains(Offset(x, y))) _bubble(g, x, y);
        continue;
      }
      final speed = wasser ? 4 : 8;
      var y = fy - (t * speed * s) % h;
      if (y < 0) y += h;
      final x = fx + sin(t + p) * 3;
      if (!v.contains(Offset(x, y))) continue;
      final glow = sin(t * 3 + p);
      final c = zucker
          ? (glow > 0.2 ? _sugar1 : _sugar2)
          : (glow > 0.2 ? _fly1 : _fly2);
      g.px(x, y, c);
      if (glow > 0.85) {
        g.px(x - 1, y, c);
        g.px(x + 1, y, c);
        g.px(x, y - 1, c);
        g.px(x, y + 1, c);
      }
    }
    g.flush();
  }
}

/// Regenbogen-Nebel mit Grummel (ux-spec 8.3.1, ersetzt den dunklen Nebel).
/// Grummel schrumpft mit jedem gelösten Rätsel (ux-spec 4.1) und zeigt
/// seine Entwicklungsstufe (4.2).
///
/// Performance (8.15 Punkt 6): Die Farbe einer Spalte ist eine Funktion von
/// (x, t). Die Fläche unter der Kante ist ein 4 Zeilen hohes Farbband, das
/// vertikal gekachelt wird (der Dither hängt nur von `y & 3` ab). Das Band
/// wird nur neu gerendert, wenn sich ein Farbwert darin ändert; pro Bild
/// werden sonst nur die Kantenzeilen, Wirbel und Funkel-Kreuze gezeichnet.
class FogComponent extends Component {
  FogComponent(
    this.session,
    this.layout,
    this.visible, {
    this.stufe = 0,
    this.begleiter,
    this.items = const {},
  }) : super(priority: 10);

  final LevelSession session;
  final WorldLayout layout;
  final VisibleRect visible;

  /// Im Level sichtbare Entwicklungsstufe 0–8 (4.1).
  final int stufe;

  /// Begleiter für das Püppchen in Stufe 5 (4.2).
  final Begleiter? begleiter;

  /// Getragene Items (8.5.1): im Level je nach Größe nur Kopf, Gesicht,
  /// Hand, Daneben oder nur das Kopf-Symbol.
  final Map<ItemSlot, String> items;

  /// Zeit für Wirbel und Grummel (läuft immer).
  double t = 0;

  /// Zeit für Farbzyklus und Funkeln: steht bei „Animationen entfernen“
  /// (8.3.1), alles andere läuft weiter.
  double zyklusT = 0;
  double? _grummelX;

  /// Zeit für die Wellen der Kante. Steht, solange das Licht einer Laterne
  /// die Kante formt.
  double _wellenT = 0;

  /// Grummels Platz neben dem Licht einer Laterne (Design-Spec 1.6): Spalte
  /// der Kreuzungsmitte, Seite (−1 links, 1 rechts) und wie weit er schon
  /// dort ist (0 bis 1).
  int _lichtMitte = 0;
  int _lichtSeite = 1;
  double _nebenLicht = 0;
  bool _imHalt = false;

  double _faktor = 1;
  double _von = 1;
  double _nach = 1;
  double _tween = 1;
  double _funkelnBis = -1;
  bool _gestartet = false;
  bool _warWeg = false;

  // Farbband (siehe Klassenkommentar).
  ui.Image? _band;
  List<int> _bandPhasen = const [];
  int _bandX0 = 0;
  bool _bandStatisch = false;
  double _bandZyklusT = 0;
  Paint? _bandPaint;

  /// Wie oft das Band neu gerendert wurde (Test: nicht in jedem Bild).
  int bandRenderCount = 0;

  double get fogTop => layout.cellCenter(0, session.fog.edge).dy + 4;

  /// Die Laterne, an der der Nebel gerade steht, und was von ihr zu sehen ist.
  (Offset, LaternenAnsicht)? get _halt {
    for (final s in session.laternen) {
      if (!s.haeltNebel) continue;
      final k = s.laterne.kreuzung;
      return (
        layout.cellCenter(k.x.toDouble(), k.y.toDouble()),
        LaternenAnsicht.von(s, ruhig: session.animationenAus),
      );
    }
    return null;
  }

  /// Form der Kante während eines Halts (Design-Spec 1.6), sonst `null`.
  NebelForm? get form {
    final h = _halt;
    if (h == null) return null;
    return NebelForm(
      linie: fogTop.round(),
      mitte: h.$1.dx.round(),
      anteil: h.$2.kante,
      welle: _welle,
    );
  }

  /// Wolkenkante: Summe zweier Sinus, ± 5 px, nichts Spitzes (F24).
  int _welle(int x) =>
      (sin((x + _wellenT * 7) / 9) * 3.5 + sin((x - _wellenT * 4) / 5) * 1.5)
          .round();

  /// Zielgröße als Anteil von R: Startgröße, je gelöstem Rätsel kleiner,
  /// an der offenen Tür 30 % (4.1).
  double get zielFaktor => session.grummelGroesse(stufe);

  @override
  void update(double dt) {
    t += dt;
    final halt = _halt;
    if (halt == null || halt.$2.bild == LaternenBild.glut) _wellenT += dt;
    if (!animationenAus) zyklusT += dt;
    final m = session.mover;
    final px = layout.cellCenter(m.x, m.y).dx;
    final target = px + (px < layout.width / 2 ? 30 : -30);
    _grummelX = _grummelX == null
        ? target
        : _grummelX! + (target - _grummelX!) * min(1, dt * 1.2);

    // Schrumpf-Animation: 600 ms, ease-out (4.1).
    final ziel = zielFaktor;
    final weg = session.versteck.wegVonDerKante;
    if (!_gestartet || weg || _warWeg) {
      // Aus dem Versteck kommt er fertig geschrumpft zurück.
      _gestartet = true;
      _faktor = _von = _nach = ziel;
      _tween = 1;
      _funkelnBis = -1;
    } else if (ziel != _nach) {
      _von = _faktor;
      _nach = ziel;
      _tween = 0;
      _funkelnBis = t + schrumpfDauerSekunden;
    }
    if (_tween < 1) {
      _tween = min(1, _tween + dt / schrumpfDauerSekunden);
      final rest = 1.0 - _tween;
      _faktor = _von + (_nach - _von) * (1.0 - rest * rest);
      if (_tween >= 1) _faktor = _nach;
    }
    _warWeg = weg;

    if (halt != null) {
      if (!_imHalt) {
        _lichtMitte = halt.$1.dx.round();
        _lichtSeite = _seiteAmLicht();
      }
      _nebenLicht = halt.$2.kante;
    } else if (_nebenLicht > 0) {
      // Ein Lichtstoß beendet den Halt sofort, Grummel geht in 200 ms zurück.
      _nebenLicht = session.animationenAus
          ? 0
          : max(0.0, _nebenLicht - dt / 0.2);
    }
    _imHalt = halt != null;
  }

  ({int links, int rechts}) get _ueberstand =>
      grummelUeberstand(spriteRadius(_faktor), stufe, items: items);

  /// So nah darf Grummels Mitte der Kreuzungsmitte auf [seite] kommen: 2 px
  /// bleiben zwischen ihm und dem Fuß der Lichtglocke frei.
  int _abstandZumLicht(int seite) {
    final u = _ueberstand;
    return nebelDelleBreite + 3 + (seite < 0 ? u.rechts : u.links);
  }

  /// Die Seite, auf der Grummel gerade ist. Passt er dort nicht ins Bild, die
  /// andere.
  int _seiteAmLicht() {
    final v = visible(), u = _ueberstand;
    bool passt(int seite) {
      final x = _lichtMitte + seite * _abstandZumLicht(seite);
      return x - u.links >= v.left && x + u.rechts + 1 <= v.right;
    }

    final seite = _grummelX!.round() < _lichtMitte ? -1 : 1;
    return passt(seite) || !passt(-seite) ? seite : -seite;
  }

  @override
  void onRemove() {
    _band?.dispose();
    _band = null;
    super.onRemove();
  }

  double _x01(num x) => (x / layout.width).clamp(0.0, 1.0).toDouble();

  /// Phasen-Index am Pixel ([x], [y]) jetzt.
  int _phaseAn(int x, int y) => animationenAus
      ? nebelPhaseStatisch(_x01(x))
      : nebelPhaseAn(zyklusT, _x01(x), x, y);

  /// Nebelphase am Pixel ([x], [y]) jetzt, für das Wölkchen (11.4).
  NebelPhase phaseAn(int x, int y) => nebelPhasen[_phaseAn(x, y)];

  /// Rendert das Band neu, wenn sich ein Wert geändert hat.
  void _bandAktualisieren(int x0, int x1) {
    final statisch = animationenAus;
    final n = x1 - x0 + 1;
    // Im Halt fragen Stau und Nebel im selben Bild danach.
    if (_band != null &&
        _bandX0 == x0 &&
        _bandStatisch == statisch &&
        _bandZyklusT == zyklusT &&
        _bandPhasen.length == n * 4) {
      return;
    }
    _bandZyklusT = zyklusT;
    final phasen = List<int>.filled(n * 4, 0);
    var gleich =
        _band != null &&
        _bandX0 == x0 &&
        _bandStatisch == statisch &&
        _bandPhasen.length == phasen.length;
    for (var i = 0; i < n; i++) {
      for (var y = 0; y < 4; y++) {
        final ph = _phaseAn(x0 + i, y);
        phasen[i * 4 + y] = ph;
        if (gleich && _bandPhasen[i * 4 + y] != ph) gleich = false;
      }
    }
    if (gleich) return;
    final rec = ui.PictureRecorder();
    final pg = Px(Canvas(rec));
    for (var i = 0; i < n; i++) {
      for (var y = 0; y < 4; y++) {
        pg.px(i, y, nebelPhasen[phasen[i * 4 + y]].fuellung);
      }
    }
    pg.flush();
    final bild = rec.endRecording().toImageSync(n, 4);
    _band?.dispose();
    _band = bild;
    _bandPhasen = phasen;
    _bandX0 = x0;
    _bandStatisch = statisch;
    bandRenderCount++;
    _bandPaint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none
      ..shader = ImageShader(
        bild,
        TileMode.clamp,
        TileMode.repeated,
        // Verschiebung um x0 (Spalte 0 des Bandes liegt bei Bühnen-x0).
        Float64List.fromList([
          1,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          1,
          0,
          x0.toDouble(),
          0,
          0,
          1,
        ]),
      );
  }

  /// Füllung und Kante, im Halt mit [form]. Nur die Zeilen ab [ab] und über
  /// [bis].
  void _zeichneKante(
    Canvas canvas,
    int x0,
    int x1,
    double yEnd, {
    NebelForm? form,
    int? ab,
    int? bis,
  }) {
    final g = Px(canvas);
    final umriss = hex(nebelUmrissHex);
    final linie = fogTop.round();
    // Je eine Spalte mehr, für die Flanken am Rand.
    final tops = [
      for (var x = x0 - 1; x <= x1 + 1; x++)
        form == null ? linie + _welle(x) : form.kante(x),
    ];
    bool drin(int y) => (ab == null || y >= ab) && (bis == null || y < bis);

    // Füllung: opak, Kachelband unter der Kante.
    final unten = bis?.toDouble() ?? yEnd;
    for (var x = x0; x <= x1; x++) {
      final oben = max(tops[x - x0 + 1] + 2, ab ?? -0x7fffffff);
      final hoehe = unten - oben;
      if (hoehe > 0) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), oben.toDouble(), 1, hoehe),
          _bandPaint!,
        );
      }
    }
    // Kantenzeilen (nur diese ändern sich in jedem Bild): 1 px Umriss
    // `#4a2f1b`, darunter 2 px helle Kantenfarbe der Phase. An einer steilen
    // Flanke läuft der Umriss bis zur tieferen Nachbarspalte hinunter.
    for (var x = x0; x <= x1; x++) {
      final i = x - x0 + 1, top = tops[i];
      final flanke = form == null
          ? top - 1
          : max(top - 1, max(tops[i - 1], tops[i + 1]) - 2);
      for (var y = top - 1; y <= flanke; y++) {
        if (drin(y)) g.px(x, y, umriss);
      }
      for (var y = max(top, flanke + 1); y < top + 2; y++) {
        if (drin(y)) g.px(x, y, nebelPhasen[_phaseAn(x, y)].kante);
      }
    }
    g.flush();

    if (form == null || !form.steht) return;
    for (final (dx, dy) in nebelStauWirbel) {
      final wx = form.mitte + dx, wy = form.linie + dy;
      final farbe = nebelPhasen[_phaseAn(wx, wy)].wirbel;
      for (var y = wy; y < wy + 2; y++) {
        if (!drin(y)) continue;
        for (var x = max(x0, wx); x <= min(x1, wx + 1); x++) {
          g.px(x, y, farbe);
        }
      }
    }
    g.flush();
  }

  /// Aufsteigende Nebelfetzen in der Kantenfarbe.
  void _zeichneFetzen(Px g, int x0, int x1) {
    for (var i = 0; i < 6; i++) {
      final ph = (t * 0.35 + i * 0.17) % 1;
      if (ph > 0.85) continue;
      final wx =
          x0 + hash2(i, 21) % max<int>(1, x1 - x0) + (sin(t + i) * 4).round();
      final wy = (fogTop - 4 - ph * 26).round();
      final c = nebelPhasen[_phaseAn(wx, wy)].kante;
      g.rect(wx, wy, 3, 2, c);
      g.px(wx + 1, wy - 1, c);
    }
  }

  /// Alles über der Haltelinie, solange eine Laterne den Nebel hält: Stau,
  /// Fetzen und Grummel. Liegt unter der Figur (LA-34, `NebelStauComponent`).
  void zeichneStau(Canvas canvas) {
    final f = form;
    if (f == null) return;
    final v = visible();
    if (f.linie - 30 > v.bottom) return;
    final x0 = v.left.floor() - 1, x1 = v.right.ceil() + 1;
    _bandAktualisieren(x0, x1);
    // Die Fetzen steigen hinter dem Stau auf.
    final g = Px(canvas);
    _zeichneFetzen(g, x0, x1);
    g.flush();
    _zeichneKante(canvas, x0, x1, v.bottom + 4, form: f, bis: f.linie);
    if (session.versteck.wegVonDerKante) return;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(x0 - 40, 0, x1 + 40, f.linie.toDouble()),
        doAntiAlias: false,
      );
    _zeichneGrummel(canvas, g, f);
    g.flush();
    canvas.restore();
  }

  /// Mitte von Grummel an der Kante, ohne Abtauchen. Im Halt sitzt er neben
  /// dem Licht auf der gestauten Kante. Der Weg dorthin ist gerade.
  (int, int) get _grummelOrt {
    final x = (_grummelX ?? layout.width / 2).round();
    final y = fogTop.round() + 1;
    if (_nebenLicht == 0) return (x, y);
    final abstand = max(
      _abstandZumLicht(_lichtSeite),
      _lichtSeite * (x - _lichtMitte),
    );
    final ziel = _lichtMitte + _lichtSeite * abstand;
    return (
      x + ((ziel - x) * _nebenLicht).round(),
      y + (nebelVersatz(abstand) * _nebenLicht).round(),
    );
  }

  /// Ist ein Stück von Grummel an der Kante im Bild? Bis zu 8 px ragt die
  /// Mütze über ihn hinaus.
  bool get grummelImBild =>
      _grummelOrt.$2 - spriteRadius(_faktor) - 8 < visible().bottom;

  @override
  void render(Canvas canvas) {
    final v = visible();
    final top0 = fogTop;
    if (top0 - 30 > v.bottom) return;
    final g = Px(canvas);
    final x0 = v.left.floor() - 1, x1 = v.right.ceil() + 1;
    final yEnd = v.bottom + 4;
    final f = form;

    _bandAktualisieren(x0, x1);
    _zeichneKante(canvas, x0, x1, yEnd, form: f, ab: f?.linie);

    // Wirbel: 7 weiche Blöcke aus 2 × 2 px in der helleren Wirbel-Farbe.
    for (var i = 0; i < 7; i++) {
      final span = (x1 - x0) + 40;
      final dir = i.isOdd ? 1 : -1;
      final cx =
          x0 - 20 + ((hash2(i, 41) % span) + t * (3 + i % 3) * dir) % span;
      final cy =
          top0 + 14 + hash2(i, 43) % 120 + (sin(t * 0.8 + i) * 2).round();
      if (cy > yEnd) continue;
      final rx = 9 + hash2(i, 47) % 8, ry = 3 + hash2(i, 49) % 3;
      final farbe = nebelPhasen[_phaseAn(cx.round(), cy.round())].wirbel;
      for (var yy = -ry; yy <= ry; yy += 2) {
        for (var xx = -rx; xx <= rx; xx += 2) {
          final d = pow(xx / rx, 2) + pow(yy / ry, 2);
          if (d > 1) continue;
          final px = (cx + xx).round(), py = (cy + yy).round();
          if (d < 0.45 || bayer[(py >> 1) & 3][(px >> 1) & 3] < 8) {
            g.px(px, py, farbe);
            g.px(px + 1, py, farbe);
            g.px(px, py + 1, farbe);
            g.px(px + 1, py + 1, farbe);
          }
        }
      }
    }
    if (f == null) _zeichneFetzen(g, x0, x1);
    // 14 Funkel-Kreuze (3 px), wechseln alle 600 ms (stehen bei
    // „Animationen entfernen“).
    final schritt = (zyklusT / 0.6).floor();
    for (var i = 0; i < 14; i++) {
      final sx = x0 + hash2(i + 100, schritt) % max<int>(1, x1 - x0);
      final sy =
          top0.round() +
          8 +
          hash2(i + 200, schritt) % max(1, yEnd - top0.round() - 12);
      if (sy + 1 >= yEnd) continue;
      final c = i.isEven ? _white : _funkelCreme;
      g.px(sx, sy, c);
      g.px(sx - 1, sy, c);
      g.px(sx + 1, sy, c);
      g.px(sx, sy - 1, c);
      g.px(sx, sy + 1, c);
    }

    g.flush();
    if (session.versteck.wegVonDerKante) return;
    if (f == null) {
      _zeichneGrummel(canvas, g, f);
      g.flush();
      return;
    }
    // Im Halt ist er schon im Stau gezeichnet. Hier fehlt, was unter der
    // Haltelinie liegt, bei kleinem Radius ist da nur Nebel.
    final (_, kante) = _grummelOrt;
    if (_saumAb(kante) <= f.linie && items.isEmpty) return;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(x0 - 40, f.linie.toDouble(), x1 + 40, yEnd + 40),
        doAntiAlias: false,
      );
    _zeichneGrummel(canvas, g, f);
    g.flush();
    canvas.restore();
  }

  /// Ab dieser Zeile liegt der Nebel vor Grummel, dessen Mitte ohne Abtauchen
  /// in Zeile [kante] ist.
  int _saumAb(int kante) => kante + max<int>(2, spriteRadius(_faktor) - 6);

  /// Grummel taucht aus dem Nebel auf. Schläft, bis das Kind losläuft.
  void _zeichneGrummel(Canvas canvas, Px g, NebelForm? f) {
    final (gx, kante) = _grummelOrt;
    // Ins Versteck taucht er 6 px tief ab, der Nebel vor ihm bleibt stehen.
    final versteck = session.versteck;
    final gy = versteck.tauchtAb
        ? kante + (6 * versteck.ms / VersteckStand.tauchMs).round()
        : kante;
    final rr = spriteRadius(_faktor);
    drawGrummelStufe(
      g,
      gx,
      gy,
      rr,
      stufe,
      t,
      sleeping: !session.started,
      begleiter: begleiter,
      nebel: (x, y) => phaseAn(x, y).fuellung,
      items: items,
    );
    if (!session.started) {
      final ph = (t * 0.5) % 1;
      drawZ(
        g,
        gx + rr + (ph * 3).round(),
        gy - rr - 3 - (ph * 10).round(),
        ph > 0.5,
      );
    }
    // Funkeln beim Schrumpfen (4.1: Funkeln-Pixel, kein Schrumpf-Ton)
    if (t < _funkelnBis) {
      for (var k = 0; k < 6; k++) {
        final a = t * 6 + k * 1.047;
        final sx = (gx + cos(a) * (rr + 4)).round();
        final sy = (gy + sin(a) * (rr + 2)).round();
        sparkle(g, sx, sy, k.isEven);
      }
    }
    // Der Nebel vor Grummels Saum: er löst sich darin auf. Es ist derselbe
    // Nebel wie daneben, über der Kante ist keiner.
    g.flush();
    final sx = gx - rr - 6, sy = _saumAb(kante);
    _zeichneKante(canvas, sx, sx + 2 * rr + 12, sy + 12.0, form: f, ab: sy);
  }
}

/// Lichtstoß der Mut-Taschenlampe nach einem gelösten Rätsel.
class FlashComponent extends Component {
  FlashComponent() : super(priority: 20);

  double _alpha = 0;
  Offset _at = Offset.zero;

  void trigger(Offset at) {
    _alpha = 0.7;
    _at = at;
  }

  @override
  void update(double dt) => _alpha = max(0, _alpha - dt * 1.5);

  @override
  void render(Canvas canvas) {
    if (_alpha <= 0) return;
    canvas.drawCircle(
      _at,
      90,
      Paint()..color = hex('#fff6c2').withValues(alpha: _alpha * 0.35),
    );
    canvas.drawCircle(
      _at,
      40,
      Paint()..color = hex('#ffd25e').withValues(alpha: _alpha * 0.5),
    );
  }
}
