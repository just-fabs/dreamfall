@Tags(['screenshot'])
library;

// Bilder der Kette am Nebel (UX-Spec 11.2 und 11.3: LA-78, LA-34). Ausgabe
// nach `build/screenshots/la-b5-*.png`, je ein Ausschnitt und das ganze
// Handy-Bild.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/nebel_form.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';
import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';

typedef _Pixel = ({int x, int y, Color farbe});

class _Szene {
  _Szene(this.tester, this.g, this.key);

  final WidgetTester tester;
  final DreamfallGame g;
  final GlobalKey key;

  LevelSession get s => g.session;

  Future<void> frames(int n, [int ms = 16]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<SpielBild> bild() => SpielBild.von(tester, g, key);

  Offset get figurOrt => g.layout.cellCenter(s.mover.x, s.mover.y);

  Rect get ausschnitt =>
      Rect.fromCenter(center: figurOrt, width: 128, height: 112);

  /// Die Welt steht, bis Kamera und Grummel an ihrem Platz sind.
  Future<void> zurRuhe() async {
    s.paused = true;
    await frames(80, 100);
    s.paused = false;
  }

  List<_Pixel> _pixel(PixelSprite sp, int x, int y, {required bool links}) => [
    for (final (r, zeile) in sp.rows.indexed)
      for (var c = 0; c < zeile.length; c++)
        if (sp.pal[zeile[c]] case final farbe?)
          (x: x + (links ? sp.width - 1 - c : c), y: y + r, farbe: farbe),
  ];

  List<_Pixel> schaf(SchafStand k) {
    final a = SchafAnsicht.von(k, s.herde.schlafMs, ruhig: false);
    final o = schafOrt(g.layout, k), sp = schafSprite(a.bild);
    return _pixel(
      sp,
      o.dx.round() - 8,
      o.dy.round() + 5 - sp.height - a.hub,
      links: a.links,
    );
  }

  /// Alle Stellen, die die Figur in irgendeiner Lage deckt.
  Set<(int, int)> get figur {
    final p = g.world.children.whereType<PlayerComponent>().single;
    final x = p.position.x.round() - 8, y = p.position.y.round() - 9;
    return {
      for (final links in [false, true])
        for (final bob in [0, 1])
          for (final q in _pixel(p.sprite, x, y - bob, links: links))
            (q.x, q.y),
      // Schatten.
      for (var dx = 0; dx < 16; dx++)
        for (var dy = 14; dy < 18; dy++) (x + dx, y + dy),
    };
  }
}

Future<_Szene> _starte(
  WidgetTester tester,
  Cell? Function(LevelSession s) platz, {
  int hoch = 2,
  void Function(LevelSession s)? vorher,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  for (var seed = 1; seed < 80; seed++) {
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: DreamfallApp(
          key: UniqueKey(),
          seed: seed,
          startLevel: 7,
          setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
        ),
      ),
    );
    final g = tester
        .widget<GameWidget<DreamfallGame>>(
          find.byType(GameWidget<DreamfallGame>),
        )
        .game!;
    final z = _Szene(tester, g, key);
    await z.frames(30);
    final s = z.s;
    if (!freieSchafe(s.plan, 2)) continue;
    final unten = platz(s);
    if (unten == null) continue;
    // Die Szene wird ohne Oberfläche gestellt, Rätsel gelten als gelöst.
    s.onPuzzleReached = null;
    vorher?.call(s);
    haengeSenkrecht(s, unten, hoch: hoch);
    expect(s.herde.kette, hasLength(2));
    // Glühwürmchen fliegen durchs Bild.
    g.world.children.whereType<FirefliesComponent>().single.removeFromParent();
    await z.zurRuhe();
    return z;
  }
  throw StateError('kein passendes Labyrinth');
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('LA-78: Der Nebel steigt bis „eingeholt“, in jedem Bild sind die '
      'Schäfchen zu sehen oder hinter der Figur', (tester) async {
    final z = await _starte(tester, (s) => senkrechterGang(s.plan));
    final s = z.s, kette = s.herde.kette;
    double tief(int i) => (s.mover.y - kette[i].ort.y) * 32;
    double nebel() => (s.mover.y - s.fog.edge) * 32;
    nebelAuf(s, s.mover.y - 54 / 32);

    var bilder = 0, zwei = false, dahinter = false;
    var meiste = 0;
    while (nebel() > 1) {
      await z.frames(1, 100);
      expect(s.status, LevelStatus.playing);
      final b = await z.bild();
      bilder++;
      final belegt = z.figur;
      for (final (i, k) in kette.indexed) {
        final frei = [
          for (final q in z.schaf(k))
            if (belegt.add((q.x, q.y))) q,
        ];
        if (tief(i) <= 4 + 1e-6 || frei.isEmpty) continue;
        // Die Wellen der Kante reichen bis 6 px über sie und dürfen die
        // untersten 3 Zeilen streifen. Kopf und Rücken bleiben frei, davor
        // ziehen nur einzelne Fetzen (7 px) vorbei.
        final unten = schafOrt(z.g.layout, k).dy.round() + 4;
        final weg = frei
            .where((q) => q.y <= unten - 3 && b.farbe(q.x, q.y) != q.farbe)
            .length;
        meiste = max(meiste, weg);
        expect(
          weg,
          lessThan(17),
          reason: 'Bild $bilder, Schäfchen ${i + 1}, ${tief(i)} px',
        );
      }
      if (!zwei && nebel() < 30) {
        zwei = true;
        expect(tief(1), closeTo(26, 0.5));
        expect(tief(0), closeTo(18, 0.5));
        expect(kette.every((k) => k.aufgerueckt), isTrue);
        await b.speichere(tester, 'la-b5-aufgerueckt-zwei', z.ausschnitt);
      }
      if (!dahinter && nebel() < 7) {
        dahinter = true;
        expect(tief(0), closeTo(4, 1e-6));
        expect(tief(1), closeTo(4, 1e-6));
        await b.speichere(tester, 'la-b5-hinter-figur', z.ausschnitt);
      }
    }
    // ignore: avoid_print
    print(
      'LA-78: $bilder Bilder, höchstens $meiste px an Kopf und Rücken verdeckt',
    );
    expect(zwei && dahinter, isTrue);
    expect(bilder, greaterThan(100));
  });

  testWidgets('LA-34: Auf der Kreuzung selbst liegt nur das Licht der Glocke '
      'über ihnen, kein Nebel', (tester) async {
    final z = await _starte(
      tester,
      (s) => senkrechterGang(s.plan, anLaterne: true),
    );
    final s = z.s, kette = s.herde.kette;
    final l = s.laternen.firstWhere((l) => l.laterne.kreuzung == s.mover.cell);
    nebelAuf(s, s.mover.y - 0.7);
    while (!l.haeltNebel || l.haltMs < 700) {
      await z.frames(1);
    }
    expect((kette[1].ort.y - s.fog.edge) * 32, closeTo(4, 1e-6));
    final b = await z.bild();
    final belegt = z.figur;
    final licht = [hex('#ffd25e'), hex('#fff6c2'), hex('#d99a2b')];
    var alle = 0;
    for (final k in kette) {
      for (final q in z.schaf(k)) {
        if (!belegt.add((q.x, q.y))) continue;
        alle++;
        expect([q.farbe, ...licht], contains(b.farbe(q.x, q.y)));
      }
    }
    expect(alle, greaterThan(100));
    await b.speichere(tester, 'la-b5-unter-der-glocke', z.ausschnitt);
  });

  testWidgets('LA-34: Folgende Schäfchen im Stau verdeckt er nie', (
    tester,
  ) async {
    late LaternenStand l;
    final z = await _starte(
      tester,
      hoch: 1,
      (s) {
        // Ein senkrechter Gang direkt neben der Kreuzung, über der Haltelinie.
        final m = s.plan.maze;
        for (l in s.laternen) {
          final k = l.laterne.kreuzung;
          if (k.y < 2 || k.y >= m.torReihe!) continue;
          for (final dx in [-1, 1]) {
            final n = Cell(k.x + dx, k.y);
            if (m.contains(n) && m.isOpen(n, Direction.down)) {
              return Cell(n.x, n.y - 1);
            }
          }
        }
        return null;
      },
      vorher: (s) {
        s.started = true;
        zuendeAn(s, l);
        stelle(s, s.plan.maze.start);
      },
    );
    final s = z.s, kette = s.herde.kette;
    expect(l.zustand, LaternenZustand.brennt);
    nebelAuf(s, l.laterne.kreuzung.y - 0.7);
    while (!l.haeltNebel || l.haltMs < 700) {
      await z.frames(1);
    }
    expect(l.zustand, LaternenZustand.haelt);

    // Aufgerückt bis 4 px über die Haltelinie, nicht über den Stau.
    final nebel = z.g.world.children.whereType<FogComponent>().single;
    final linie = nebel.fogTop.round();
    final mitte = nebel.form!.mitte;
    expect((kette[1].ort.y - s.fog.edge) * 32, closeTo(4, 1e-6));
    expect(abstandPx(kette[0].ort, kette[1].ort), closeTo(8, 1e-6));

    final b = await z.bild();
    final belegt = z.figur;
    var alle = 0, imStau = 0, verdeckt = 0;
    for (final k in kette) {
      for (final q in z.schaf(k)) {
        if (!belegt.add((q.x, q.y))) continue;
        expect(q.y, lessThan(linie));
        alle++;
        if (q.y >= linie + nebelVersatz(q.x - mitte) - 1) imStau++;
        if (b.farbe(q.x, q.y) != q.farbe) verdeckt++;
      }
    }
    // ignore: avoid_print
    print('LA-34: $alle Pixel frei, $imStau im Stau, $verdeckt verdeckt');
    await b.speichere(tester, 'la-b5-stau-laterne', z.ausschnitt);
    expect(verdeckt, 0);
    expect(imStau, greaterThan(20));

    // Daneben steht der Stau wirklich höher als ihre Unterkante.
    final farben = {
      for (final p in nebelPhasen) ...[p.kante, p.fuellung, p.wirbel],
    };
    final sx = schafOrt(z.g.layout, kette[1]).dx.round();
    var daneben = 0;
    for (final x in [sx - 10, sx + 9]) {
      if (nebelVersatz(x - mitte) > -6) continue;
      for (var y = linie - 4; y < linie; y++) {
        if (farben.contains(b.farbe(x, y))) daneben++;
      }
    }
    expect(daneben, greaterThan(2));
  });
}
