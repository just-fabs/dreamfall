@Tags(['screenshot'])
library;

// Bildsatz am Endstand der Aufgaben im Labyrinth, mit denselben Szenen und
// Ausschnitten wie die freigegebenen Bilder: ganzes Handy-Bild
// (180 × 400 Welt-Pixel) und für Grummel 48 × 44 um sein Versteck. Dazu
// Grummel neben dem Licht, an der Nebelkante, beim Hüpfen und im Versteck.
// Ausgabe nach `build/screenshots/la-f1-*.png`.

import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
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
import 'helpers/versteck_fund.dart' show solange, solangeAsync;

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
        'la-f1-$name',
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

  FogComponent get nebel => g.world.children.whereType<FogComponent>().single;

  /// Stellt den Farbzyklus so, dass bei [x] die Phase nach [phase] endet und
  /// rechts davon noch [phase] ist.
  void farbgrenze(double x, int phase) {
    solange(
      () =>
          nebel.phaseAn(x.round(), 0) != nebelPhasen[phase + 1] ||
          nebel.phaseAn(x.round() + 20, 0) != nebelPhasen[phase],
      () => nebel.zyklusT += 0.1,
    );
  }

  /// Körper von Grummel links und rechts von [x] auf Höhe der Kante.
  (int, int) grummelNeben(SpielBild b, double x, double linie) => (
    zaehle(b, Offset(x - 40, linie - 10), const Size(80, 30), {grummelKoerper}),
    zaehle(b, Offset(x + 40, linie - 10), const Size(80, 30), {grummelKoerper}),
  );

  /// Grummel sitzt im Versteck, die Figur steht drei Felder davor.
  Future<List<Cell>> amVersteck() async {
    final v = s.plan.versteck!;
    final weg = s.plan.maze.shortestPath(v, s.plan.maze.torOben!);
    loeseRaetsel1(s);
    solange(() => !s.torOffen, () => s.update(0.016));
    s
      ..started = true
      ..versteck.beginne(abtauchen: false);
    nebelAuf(s, v.y - 5.0);
    stelle(s, weg[3]);
    await setzen();
    await frames(60);
    expect(s.versteck.lugt, isTrue);
    return weg;
  }

  /// Läuft hin und wartet bis [ms] nach dem Finden.
  Future<void> finde(List<Cell> weg, double ms) async {
    await solangeAsync(() => !s.versteck.gefunden, () async {
      if (!s.mover.isMoving) {
        s.steer(richtung(s.mover.cell, weg[weg.indexOf(s.mover.cell) - 1]));
      }
      await frames(1, 10);
    });
    await solangeAsync(() => s.versteck.fundMs < ms, () => frames(1, 10));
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

/// Ein Versteck mit freiem Weg davor, wie im freigegebenen Bild.
bool _freiesVersteck(DreamfallGame g) {
  final p = g.session.plan;
  if (p.versteck == null || seiteVon(p) == Seite.beide) return false;
  final weg = p.maze.shortestPath(p.versteck!, p.maze.torOben!);
  return weg.length >= 5 && !weg.take(5).any(p.crystals.contains);
}

/// Level 2, die Laterne in der mittleren Spalte hält den Nebel seit [ms]. Die
/// Figur ist zwei Reihen weiter oben in [spalte]. Ein Rätsel ist gelöst.
Future<(_Szene, Offset)> _halt(
  WidgetTester tester, {
  required int spalte,
  double ms = 700,
}) async {
  final z = await _starte(tester, 2, (g) {
    final p = g.session.plan, l = p.laternen.single;
    return p.maze.width == 3 &&
        l.kreuzung.x == 1 &&
        l.kreuzung.y <= 6 &&
        // Die Laterne steht rechts von der Kreuzung.
        l.wandkachel.$2 * 16 + 40 >
            g.layout.cellCenter(l.kreuzung.x + 0.0, 0).dx;
  });
  final s = z.s, l = s.laternen.single, k = l.laterne.kreuzung;
  s.started = true;
  loeseRaetsel1(s);
  zuendeAn(s, l);
  stelle(s, Cell(spalte, k.y + 2));
  await z.setzen();
  nebelAuf(s, k.y - 0.7);
  await solangeAsync(() => !l.haeltNebel || l.haltMs < ms, () => z.frames(1));
  expect(l.zustand, LaternenZustand.haelt);
  return (z, z.ort(k.x, k.y) + const Offset(0, 24));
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
    // Beide Z in der Ruhelage, eingeatmet.
    await solangeAsync(
      () => s.herde.schlafMs % 2400 > 380 || s.herde.schlafMs % 1600 > 780,
      () => z.frames(1),
    );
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
    await solangeAsync(
      () => s.herde.abgaben.isEmpty || s.herde.abgaben.single.ms < 800,
      () => z.frames(1, 10),
    );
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
    for (final (name, spalte) in [
      // Wie im freigegebenen Bild: Grummel sitzt rechts vom Licht.
      ('laterne-haelt', 2),
      ('grummel-links-vom-licht', 0),
    ]) {
      final (z, linie) = await _halt(tester, spalte: spalte);
      z.farbgrenze(linie.dx + 10, nebelMint);
      await z.frames(1);
      final b = await z.bild();
      expect(
        z.zaehle(b, linie - const Offset(0, 10), const Size(22, 10), {
          hex('#ffd25e'),
        }),
        greaterThan(25),
        reason: 'Lichtglocke',
      );
      final (links, rechts) = z.grummelNeben(b, linie.dx, linie.dy);
      expect(spalte == 2 ? links : rechts, 0);
      expect(spalte == 2 ? rechts : links, greaterThan(40));
      // Lage wie im freigegebenen Bild: Haltelinie in der Mitte.
      await z.speichere(b, name, linie, const Size(120, 254));
      await z.speichere(b, '$name-nah', linie, const Size(128, 80));
    }
  });

  testWidgets('Kette mit zwei Schäfchen unter der Lichtglocke, Level 7', (
    tester,
  ) async {
    final z = await _starte(
      tester,
      7,
      (g) =>
          freieSchafe(g.session.plan, 2) &&
          senkrechterGang(g.session.plan, anLaterne: true) != null,
    );
    final s = z.s;
    s.onPuzzleReached = null;
    haengeSenkrecht(s, senkrechterGang(s.plan, anLaterne: true)!);
    await z.setzen();
    final l = s.laternen.firstWhere((l) => l.laterne.kreuzung == s.mover.cell);
    nebelAuf(s, s.mover.y - 0.7);
    await solangeAsync(
      () => !l.haeltNebel || l.haltMs < 700,
      () => z.frames(1),
    );
    expect(s.herde.kette, hasLength(2));
    await z.speichere(
      await z.bild(),
      'kette-unter-der-glocke',
      z.ort(s.mover.x, s.mover.y),
      const Size(128, 112),
    );
  });

  for (final (level, welt) in [
    (3, 'wiese'),
    (5, 'spielzimmer'),
    (9, 'unterwasser'),
    (13, 'suesswald'),
  ]) {
    testWidgets('Grummel an der Nebelkante: $welt', (tester) async {
      final z = await _starte(tester, level, (g) => true);
      final s = z.s, m = s.plan.maze;
      s.started = true;
      stelle(s, Cell(m.width ~/ 2, 5));
      nebelAuf(s, 3.2);
      await z.setzen();
      final px = z.ort(s.mover.x, 0).dx;
      final x = px + (px < z.g.layout.width / 2 ? 30 : -30);
      z.farbgrenze(x - 10, nebelGelb);
      await z.frames(1);
      final kante = Offset(x, z.nebel.fogTop);
      final b = await z.bild();
      expect(
        z.zaehle(b, kante, const Size(40, 40), {grummelKoerper}),
        greaterThan(40),
      );
      await z.speichere(b, 'kante-$welt', kante, const Size(96, 72));
    });
  }

  for (final (level, name) in [
    (4, 'grummel-lugt'),
    (5, 'versteck-stufe2'),
    (9, 'versteck-stufe4'),
    (11, 'versteck-stufe5'),
  ]) {
    testWidgets('Grummel lugt aus dem Versteck, Level $level', (tester) async {
      final z = await _starte(tester, level, _freiesVersteck);
      await z.amVersteck();
      final v = z.s.plan.versteck!, b = await z.bild();
      const gross = Size(48, 44);
      final ort = z.ort(v.x, v.y);
      expect(z.zaehle(b, ort, gross, {grummelKoerper}), greaterThan(20));
      expect(z.zaehle(b, ort, gross, {hex('#5b2a3a')}), greaterThan(3));
      await z.speichere(b, name, ort, gross);
    });
  }

  for (final (level, name) in [
    (4, 'grummel-gefunden'),
    (7, 'huepfer-level7'),
    (9, 'huepfer-level9'),
    (11, 'huepfer-level11'),
    (15, 'huepfer-level15'),
  ]) {
    testWidgets('Grummel hüpft beim Finden, Level $level', (tester) async {
      final z = await _starte(tester, level, _freiesVersteck);
      await z.finde(await z.amVersteck(), 425);
      final v = z.s.plan.versteck!, b = await z.bild();
      const gross = Size(48, 44);
      final ort = z.ort(v.x, v.y);
      expect(z.zaehle(b, ort, gross, {grummelKoerper}), greaterThan(20));
      await z.speichere(b, name, ort, gross);
      if (level == 4) await z.speichere(b, 'huepfer-level4', ort, gross);
    });
  }

  testWidgets('Zähler direkt nach der Abgabe, Level 7', (tester) async {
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
    await solangeAsync(
      () => s.herde.abgaben.isEmpty || s.herde.abgaben.single.ms < 1450,
      () => z.frames(1, 10),
    );
    expect(s.schaefchenAbgegeben, 2);
    await z.frames(3);
    final sicht = z.g.camera.visibleWorldRect;
    await z.speichere(
      await z.bild(),
      'zaehler-nach-abgabe',
      sicht.topCenter + const Offset(0, 24),
      Size(sicht.width, 48),
    );
  });
}
