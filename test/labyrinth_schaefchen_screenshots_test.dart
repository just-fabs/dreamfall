@Tags(['screenshot'])
library;

// Bilder der Schäfchen (UX-Spec 11.2, Design-Spec 1.4). Ausgabe nach
// `build/screenshots/la-b4-*.png`, je ein Ausschnitt und das ganze Handy-Bild.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';

class _Szene {
  _Szene(this.tester, this.g, this.key);

  final WidgetTester tester;
  final DreamfallGame g;
  final GlobalKey key;

  LevelSession get s => g.session;

  Future<void> frames(int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<SpielBild> bild() => SpielBild.von(tester, g, key);

  /// Läuft zu Schäfchen [i], bis es folgt.
  Future<void> wecke(int i) async {
    final schaf = s.herde.staende[i];
    while (schaf.zustand != SchafZustand.folgt || s.mover.isMoving) {
      if (schaf.zustand == SchafZustand.schlaeft) wischeNach(s, schaf.platz);
      await frames(1);
    }
  }

  Rect um(Offset mitte) =>
      Rect.fromCenter(center: mitte, width: 128, height: 112);

  /// Anteil der Sprite-Pixel, die im Bild genau so zu sehen sind.
  double sichtbar(
    SpielBild b,
    PixelSprite sprite,
    double x,
    double y, {
    required bool links,
  }) {
    var da = 0, alle = 0;
    for (final (r, zeile) in sprite.rows.indexed) {
      for (var c = 0; c < zeile.length; c++) {
        final farbe = sprite.pal[zeile[c]];
        if (farbe == null) continue;
        alle++;
        final cx = links ? sprite.width - 1 - c : c;
        if (b.farbe(x + cx, y + r) == farbe) da++;
      }
    }
    return da / alle;
  }

  double schafSichtbar(SpielBild b, SchafStand schaf) {
    final a = SchafAnsicht.von(schaf, s.herde.schlafMs, ruhig: false);
    final o = schafOrt(g.layout, schaf), sprite = schafSprite(a.bild);
    return sichtbar(
      b,
      sprite,
      o.dx.roundToDouble() - 8,
      o.dy.roundToDouble() + 5 - sprite.height - a.hub,
      links: a.links,
    );
  }

  /// Die Figur samt Gesicht; Wippen 0 oder 1 px, Blick links oder rechts.
  double figurSichtbar(SpielBild b) {
    final p = g.world.children.whereType<PlayerComponent>().single;
    final x = p.position.x.roundToDouble() - 8;
    final y = p.position.y.roundToDouble() - 9;
    return [
      for (final links in [false, true])
        for (final bob in [0, 1])
          sichtbar(b, p.sprite, x, y - bob, links: links),
    ].reduce(max);
  }
}

Future<_Szene> _starte(
  WidgetTester tester,
  int level, {
  bool Function(DreamfallGame g)? wenn,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  for (var seed = 1; seed < 40; seed++) {
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: DreamfallApp(
          key: UniqueKey(),
          seed: seed,
          startLevel: level,
          setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
        ),
      ),
    );
    final g = tester
        .widget<GameWidget<DreamfallGame>>(
          find.byType(GameWidget<DreamfallGame>),
        )
        .game!;
    final szene = _Szene(tester, g, key);
    await szene.frames(30);
    if (freieSchafe(g.session.plan, level < 7 ? 1 : 2) &&
        (wenn?.call(g) ?? true)) {
      return szene;
    }
  }
  throw StateError('kein Seed für Level $level');
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  for (final (level, tag) in [
    (3, 'wiese'),
    (7, 'spielzimmer'),
    (9, 'unterwasser'),
    (13, 'suesswald'),
  ]) {
    testWidgets('LA-03, LA-76: schläft und folgt um die Ecke: $tag', (
      tester,
    ) async {
      final z = await _starte(tester, level);
      final s = z.s, schaf = s.herde.staende.first;

      // Schläft: Die Figur steht ein paar Felder davor, damit es im Bild ist.
      final weg = s.plan.maze.shortestPath(s.plan.maze.start, schaf.platz);
      final davor = weg[max(0, weg.length - 4)];
      while (s.mover.cell != davor) {
        wischeNach(s, schaf.platz);
        await z.frames(1);
      }
      s.mover
        ..moving = null
        ..progress = 0;
      await z.frames(60);
      while (s.herde.schlafMs % 2000 < 1200 || s.herde.schlafMs % 1600 > 800) {
        await z.frames(1);
      }
      expect(schaf.zustand, SchafZustand.schlaeft);
      final schlaf = await z.bild();
      expect(z.schafSichtbar(schlaf, schaf), greaterThan(0.95));
      final mitte = schafOrt(z.g.layout, schaf);
      final z2 = SchafAnsicht.von(schaf, s.herde.schlafMs, ruhig: false).zzz!;
      expect([for (final zz in z2) zz.gross], [false, true]);
      for (final zz in z2) {
        expect(
          schlaf.farbe(mitte.dx + zz.x, mitte.dy + zz.y),
          hex('#ffffff'),
          reason: 'Zzz',
        );
        expect(
          schlaf.farbe(mitte.dx + zz.x, mitte.dy + zz.y - 1),
          hex('#2b1c12'),
          reason: 'Tinte-Rand',
        );
      }
      await schlaf.speichere(tester, 'la-b4-schlaeft-$tag', z.um(mitte));

      // Kette um die Ecke.
      for (var i = 0; i < s.herde.staende.length; i++) {
        await z.wecke(i);
      }
      bool ecke() {
        final o = kettenOrte(s.herde);
        final f = Point(s.mover.x, s.mover.y);
        final hinten = o.last;
        return s.mover.isMoving &&
            (hinten.x - f.x).abs() * 32 > 9 &&
            (hinten.y - f.y).abs() * 32 > 14 &&
            // Kein Umkehren mehr in der Kette.
            abstandPx(o[0], f) > 10 &&
            [for (var i = 1; i < o.length; i++) abstandPx(o[i], o[i - 1])]
                .every((d) => d > 11);
      }

      for (var i = 0; i < 3000 && !ecke(); i++) {
        wischeNach(s, s.plan.maze.start);
        if (s.mover.cell == s.plan.maze.start) {
          wischeNach(s, schaf.platz);
        }
        await z.frames(1);
      }
      expect(ecke(), isTrue);
      final kette = await z.bild();
      expect(z.figurSichtbar(kette), greaterThan(0.97));
      for (final k in s.herde.kette) {
        expect(z.schafSichtbar(kette, k), greaterThan(0.7), reason: '$k');
      }
      await kette.speichere(
        tester,
        'la-b4-kette-$tag',
        z.um(z.g.layout.cellCenter(s.mover.x, s.mover.y)),
      );
    });
  }

  testWidgets('LA-77: Umdrehen mitten in der Begegnung, das Gesicht der Figur '
      'ist in jedem Bild frei', (tester) async {
    // Weit genug über dem Nebel, sonst sitzt Grummel vor der Figur.
    final z = await _starte(
      tester,
      7,
      wenn: (g) {
        final p = g.session.plan;
        final weg = p.maze.shortestPath(p.schaefchen.last, p.maze.start);
        return weg.take(4).every((c) => c.y >= 2);
      },
    );
    final s = z.s;
    await z.wecke(0);
    await z.wecke(1);
    // Aus der Sackgasse hinaus: Die Figur läuft an der ganzen Kette vorbei.
    var bilder = 0, begegnet = 0, gespeichert = false;
    var weg = 0.0;
    var alt = Point(s.mover.x, s.mover.y);
    while (weg < 47) {
      wischeNach(s, s.plan.maze.start);
      await z.frames(1);
      final jetzt = Point(s.mover.x, s.mover.y);
      weg += abstandPx(jetzt, alt);
      alt = jetzt;
      final b = await z.bild();
      expect(z.figurSichtbar(b), greaterThan(0.97), reason: 'Bild $bilder');
      bilder++;
      final naechstes = s.herde.kette
          .map((k) => abstandPx(k.ort, jetzt))
          .reduce(min);
      if (naechstes < 10) begegnet++;
      if (naechstes < 7 && naechstes > 3 && !gespeichert) {
        gespeichert = true;
        await b.speichere(
          tester,
          'la-b4-umdrehen',
          z.um(z.g.layout.cellCenter(jetzt.x, jetzt.y)),
        );
      }
    }
    expect(bilder, greaterThan(15));
    expect(begegnet, greaterThan(4));
    expect(gespeichert, isTrue);
  });

  testWidgets('LA-79: In der Sackgasse steht es ganz sichtbar in der Kette', (
    tester,
  ) async {
    final z = await _starte(tester, 3);
    await z.wecke(0);
    await z.frames(20);
    final b = await z.bild();
    expect(z.schafSichtbar(b, z.s.herde.kette.single), greaterThan(0.97));
    expect(z.figurSichtbar(b), greaterThan(0.97));
    await b.speichere(
      tester,
      'la-b4-wartet-wiese',
      z.um(z.g.layout.cellCenter(z.s.mover.x, z.s.mover.y)),
    );
  });
}
