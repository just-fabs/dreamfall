@Tags(['screenshot'])
library;

// Bildsatz am Endstand der Aufgaben im Labyrinth, mit denselben Szenen und
// Ausschnitten wie die freigegebenen Bilder: ganzes Handy-Bild
// (180 × 400 Welt-Pixel) und für Grummel 48 × 44 um sein Versteck. Ausgabe
// nach `build/screenshots/la-b12-*.png`.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/geschafft_karte.dart' show ladeSchrift;
import 'helpers/laternen.dart';
import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';
import 'helpers/versteck.dart';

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

  /// Die Welt steht, bis Kamera und Grummel an ihrem Platz sind.
  Future<void> setzen() async {
    s.paused = true;
    await frames(80, 100);
    s.paused = false;
  }

  Future<SpielBild> bild() => SpielBild.von(tester, g, key);

  Offset ort(num x, num y) => g.layout.cellCenter(x + 0.0, y + 0.0);

  Future<void> speichere(SpielBild b, String name, Offset mitte, Size gross) =>
      b.speichere(
        tester,
        'la-b12-$name',
        Rect.fromCenter(
          center: mitte,
          width: gross.width,
          height: gross.height,
        ),
      );

  /// Anteil der Pixel von [schaf], die im Bild genau so zu sehen sind.
  double sichtbar(SpielBild b, SchafStand schaf) {
    final a = SchafAnsicht.von(schaf, s.herde.schlafMs, ruhig: false);
    final o = schafOrt(g.layout, schaf), sprite = schafSprite(a.bild);
    var da = 0, alle = 0;
    for (final (r, zeile) in sprite.rows.indexed) {
      for (var c = 0; c < zeile.length; c++) {
        final farbe = sprite.pal[zeile[c]];
        if (farbe == null) continue;
        alle++;
        final x = a.links ? sprite.width - 1 - c : c;
        final y = o.dy.roundToDouble() + 5 - sprite.height - a.hub + r;
        if (b.farbe(o.dx.roundToDouble() - 8 + x, y) == farbe) da++;
      }
    }
    return da / alle;
  }

  int zaehle(SpielBild b, Offset mitte, Size gross, Set<Color> farben) {
    var n = 0;
    for (var y = -gross.height ~/ 2; y < gross.height ~/ 2; y++) {
      for (var x = -gross.width ~/ 2; x < gross.width ~/ 2; x++) {
        if (farben.contains(b.farbe(mitte.dx + x, mitte.dy + y))) n++;
      }
    }
    return n;
  }
}

Future<_Szene> _starte(
  WidgetTester tester,
  int level,
  bool Function(DreamfallGame g) wenn,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  for (var seed = 1; seed < 120; seed++) {
    final key = GlobalKey();
    final g = await starteSpiel(tester, level: level, seed: seed, key: key);
    if (wenn(g)) return _Szene(tester, g, key);
  }
  throw StateError('kein Seed für Level $level');
}

void main() {
  setUpAll(ladeSchrift);
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('Schäfchen schläft, Level 3', (tester) async {
    List<Object> weg(LevelPlan p) =>
        p.maze.shortestPath(p.maze.start, p.schaefchen.single);
    final z = await _starte(
      tester,
      3,
      (g) =>
          freieSchafe(g.session.plan, 1) &&
          g.session.plan.schaefchen.single.y >= 3 &&
          g.session.plan.schaefchen.single.y <= g.session.plan.torReihe - 2 &&
          weg(g.session.plan).length > 4,
    );
    final s = z.s, schaf = s.herde.staende.single;
    final w = s.plan.maze.shortestPath(s.plan.maze.start, schaf.platz);
    laufeZu(s, w[w.length - 4]);
    stelle(s, w[w.length - 4]);
    s.started = true;
    nebelAuf(s, s.mover.y - 1.4);
    await z.setzen();
    while (s.herde.schlafMs % 2000 < 1200 || s.herde.schlafMs % 1600 > 800) {
      await z.frames(1);
    }
    expect(schaf.zustand, SchafZustand.schlaeft);
    final b = await z.bild();
    expect(z.sichtbar(b, schaf), greaterThan(0.95));
    await z.speichere(
      b,
      'schaf-schlaeft',
      schafOrt(z.g.layout, schaf),
      const Size(128, 112),
    );
  });

  testWidgets('Kette mit zwei Schäfchen um die Ecke, Level 7', (tester) async {
    final z = await _starte(tester, 7, (g) => freieSchafe(g.session.plan, 2));
    final s = z.s, m = s.plan.maze;
    weckeAlle(s);
    bool ecke() {
      final o = kettenOrte(s.herde);
      return s.mover.isMoving &&
          (o.last.x - s.mover.x).abs() * 32 > 9 &&
          (o.last.y - s.mover.y).abs() * 32 > 14 &&
          abstandPx(o[0], Point(s.mover.x, s.mover.y)) > 10 &&
          [for (var i = 1; i < o.length; i++) abstandPx(o[i], o[i - 1])]
              .every((d) => d > 11);
    }

    var ziel = m.torUnten!;
    for (var i = 0; i < 3000 && !ecke(); i++) {
      if (s.mover.cell == ziel) ziel = ziel == m.start ? m.torUnten! : m.start;
      wischeNach(s, ziel);
      s.fog.elapsed = 0;
      await z.frames(1);
      if (s.activePuzzle != null) z.g.puzzleSolved();
    }
    expect(ecke(), isTrue);
    nebelAuf(s, max(-1, s.mover.y - 3.5));
    await z.setzen();
    final b = await z.bild();
    for (final k in s.herde.kette) {
      expect(z.sichtbar(b, k), greaterThan(0.7));
    }
    await z.speichere(
      b,
      'schaf-kette',
      z.ort(s.mover.x, s.mover.y),
      const Size(128, 112),
    );
  });

  testWidgets('Abgabe: zwei im Bett, zwei Sterne, Level 7', (tester) async {
    final z = await _starte(
      tester,
      7,
      (g) => freieSchafe(g.session.plan, 2) && !g.layout.bettRechts,
    );
    final s = z.s;
    kommVorsTor(s);
    nebelAuf(s, s.plan.torUnten.y - 2.6);
    await z.setzen();
    insTor(s);
    while (s.herde.abgaben.isEmpty || s.herde.abgaben.single.ms < 800) {
      await z.frames(1, 10);
    }
    expect(s.schaefchenAbgegeben, 2);
    final b = await z.bild();
    final bett = z.g.layout.bettOrt!;
    for (final d in const [Offset(0, -17), Offset(11, -19)]) {
      var da = 0, alle = 0;
      for (final (y, zeile) in sternchenSprite.rows.indexed) {
        for (var x = 0; x < zeile.length; x++) {
          final f = sternchenSprite.pal[zeile[x]];
          if (f == null) continue;
          alle++;
          if (b.farbe(bett.dx + d.dx + x, bett.dy + d.dy + y) == f) da++;
        }
      }
      // Ein Glühwürmchen darf davor fliegen.
      expect(da / alle, greaterThan(0.9), reason: 'Stern bei $d');
    }
    await z.speichere(
      b,
      'abgeben-2',
      bett + const Offset(20, 0),
      const Size(128, 96),
    );
  });

  testWidgets('Laterne hält den Nebel, Level 2', (tester) async {
    final z = await _starte(
      tester,
      2,
      (g) => g.session.plan.laternen.single.kreuzung.y <= 6,
    );
    final s = z.s, l = s.laternen.single;
    s.started = true;
    zuendeAn(s, l);
    final k = l.laterne.kreuzung;
    stelle(s, s.plan.maze.exit);
    // Zwei Reihen über der Kreuzung, in einer Spalte neben ihr.
    final figur = [
      for (var x = 0; x < s.plan.maze.width; x++)
        if (x != k.x) x,
    ].first;
    s.mover.cell = s.plan.route.firstWhere(
      (c) => c.y == k.y + 2 && c.x == figur,
      orElse: () => s.plan.route.firstWhere((c) => c.y == k.y + 2),
    );
    await z.setzen();
    nebelAuf(s, k.y - 0.7);
    while (!l.haeltNebel || l.haltMs < 700) {
      await z.frames(1);
    }
    expect(l.zustand, LaternenZustand.haelt);
    final b = await z.bild();
    final linie = z.ort(k.x, k.y) + const Offset(0, 24);
    expect(
      z.zaehle(b, linie - const Offset(0, 10), const Size(22, 10), {
        hex('#ffd25e'),
      }),
      greaterThan(25),
      reason: 'Lichtglocke',
    );
    // Lage wie im freigegebenen Bild: Haltelinie in der Mitte.
    await z.speichere(b, 'laterne-haelt', linie, const Size(120, 254));
  });

  testWidgets('Grummel lugt und wird gefunden, Level 4', (tester) async {
    final z = await _starte(tester, 4, (g) {
      final p = g.session.plan;
      if (p.versteck == null || seiteVon(p) == Seite.beide) return false;
      final weg = p.maze.shortestPath(p.versteck!, p.maze.torOben!);
      return weg.length >= 5 && !weg.take(5).any(p.crystals.contains);
    });
    final s = z.s, v = s.plan.versteck!;
    final weg = s.plan.maze.shortestPath(v, s.plan.maze.torOben!);
    loeseRaetsel1(s);
    while (!s.torOffen) {
      s.update(0.016);
    }
    s
      ..started = true
      ..versteck.beginne(abtauchen: false);
    nebelAuf(s, v.y - 5.0);
    stelle(s, weg[3]);
    await z.setzen();
    await z.frames(60);
    expect(s.versteck.lugt, isTrue);
    const gross = Size(48, 44);
    final mund = {hex('#5b2a3a')};
    var b = await z.bild();
    expect(
      z.zaehle(b, z.ort(v.x, v.y), gross, {grummelKoerper}),
      greaterThan(20),
    );
    expect(z.zaehle(b, z.ort(v.x, v.y), gross, mund), greaterThan(3));
    await z.speichere(b, 'grummel-lugt', z.ort(v.x, v.y), gross);

    while (!s.versteck.gefunden) {
      if (!s.mover.isMoving) {
        s.steer(richtung(s.mover.cell, weg[weg.indexOf(s.mover.cell) - 1]));
      }
      await z.frames(1, 10);
    }
    while (s.versteck.fundMs < 425) {
      await z.frames(1, 10);
    }
    b = await z.bild();
    expect(
      z.zaehle(b, z.ort(v.x, v.y), gross, {grummelKoerper}),
      greaterThan(40),
    );
    await z.speichere(b, 'grummel-gefunden', z.ort(v.x, v.y), gross);
  });
}
