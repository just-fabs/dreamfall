import 'dart:math' show max;

import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/versteck.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/schaefchen.dart';
import 'helpers/versteck.dart';

/// Grummels Versteck (UX-Spec 11.4, Design-Spec 1.7 und 1.9): Regel, Lage und
/// Bild ohne das ganze Spiel.

final _mund = hex('#5b2a3a');
final _umriss = hex('#2b2420');
final _muetze = {hex('#ffd25e'), hex('#fdf8ef')};

LevelSession _vorDemTor(LevelPlan p, {double dt = 0.016}) {
  final s = LevelSession(p);
  kommVorsTor(s, anzahl: 0, dt: dt);
  return s;
}

/// Läuft durchs Tor, bis Grummel sich versteckt.
LevelSession _versteckt(LevelPlan p, {bool imBild = false}) {
  final s = _vorDemTor(p)..grummelImBild = () => imBild;
  insTor(s);
  while (!s.versteck.aktiv) {
    bild(s, 0.016);
  }
  return s;
}

/// Die Umgebung des Verstecks: Boden, Grummel, Wände, Mütze.
class _Szene {
  _Szene(this.p, {int? stufe, this.items = const {}})
    : s = LevelSession(p),
      layout = WorldLayout(p.maze),
      stufe = stufe ?? stufeFuerLevel(p.level) {
    s
      ..solved.add(p.crystals.first)
      ..versteck.beginne(abtauchen: false);
  }

  final LevelPlan p;
  final LevelSession s;
  final WorldLayout layout;
  final int stufe;
  final Map<ItemSlot, String> items;

  VersteckComponent teil({required bool oben}) =>
      VersteckComponent(s, layout, stufe: stufe, items: items, oben: oben);

  int get r => teil(oben: false).radius;
  (int, int) get mitte => versteckOrt(layout, p.versteck!, r);
  int get unten => unterkante(layout, p.versteck!);
  Offset get zellMitte =>
      layout.cellCenter(p.versteck!.x + 0.0, p.versteck!.y + 0.0);
  Rect get flaeche => Rect.fromCenter(center: zellMitte, width: 48, height: 48);

  Future<Pixel> ganz({bool mitGrummel = true}) {
    final welt = DreamWorld.forLevel(p.level);
    final e = renderStaticLayers(layout, p, welt, const []);
    return Pixel.von(flaeche, (c) {
      drawPixelImage(c, e.boden, 0, 0);
      if (mitGrummel) teil(oben: false).render(c);
      drawPixelImage(c, e.oben, 0, 0);
      if (mitGrummel) teil(oben: true).render(c);
    });
  }

  /// Nur Grummel, nichts davor.
  Future<Pixel> allein() => Pixel.von(flaeche, teil(oben: false).render);
}

void main() {
  setUp(() => animationenAusOverride = false);
  tearDown(() => animationenAusOverride = null);

  group('LA-41: Beginn', () {
    test('wenn die Figur das offene Tor-Feld zum ersten Mal nach oben '
        'verlässt, auch bei großen Schritten', () {
      for (final level in [4, 7, 13]) {
        for (final dt in [0.016, 0.1, 0.3]) {
          final p = plaeneMitVersteck(level).first;
          final s = _vorDemTor(p, dt: 0.016);
          expect(s.versteck.aktiv, isFalse);
          insTor(s);
          final tor = p.maze.torUnten!.y;
          while (!s.versteck.aktiv) {
            expect(s.mover.y, lessThan(tor + 0.75), reason: 'dt $dt');
            bild(s, dt);
          }
          expect(s.mover.y, greaterThanOrEqualTo(tor + 0.75 - 1e-9));
          expect(s.versteck.lugt, isTrue);
        }
      }
    });

    test('nicht beim Umdrehen im Tor-Feld', () {
      final s = _vorDemTor(plaeneMitVersteck(4).first);
      insTor(s);
      while (s.mover.progress < 0.5) {
        bild(s, 0.016);
      }
      s.steer(richtung(s.plan.maze.torOben!, s.plan.maze.torUnten!));
      for (var i = 0; i < 100; i++) {
        bild(s, 0.016);
      }
      expect(s.versteck.aktiv, isFalse);
    });

    test('Der Rückweg durchs Tor ändert nichts', () {
      final s = _versteckt(plaeneMitVersteck(4).first);
      final m = s.plan.maze;
      stelle(s, m.torOben!);
      s.steer(richtung(m.torOben!, m.torUnten!));
      for (var i = 0; i < 40; i++) {
        final ms = s.versteck.ms;
        bild(s, 0.016);
        expect(s.versteck.lugt, isTrue);
        expect(s.versteck.ms, greaterThan(ms));
      }
      expect(s.mover.cell.y, lessThanOrEqualTo(m.torReihe!));
      stelle(s, m.torUnten!);
      insTor(s);
      final ms = s.versteck.ms;
      for (var i = 0; i < 40; i++) {
        bild(s, 0.016);
      }
      expect(s.versteck.ms, greaterThan(ms), reason: 'beginnt nicht neu');
    });

    test('Level ohne Versteck: Er bleibt an der Nebelkante', () {
      final ohne = [
        LevelPlan.generate(level: 3, seed: 1),
        for (var seed = 1; seed < 200; seed++)
          LevelPlan.generate(level: 4, seed: seed),
      ].where((p) => p.versteck == null && p.maze.torUnten != null).take(4);
      expect(ohne, hasLength(4));
      for (final p in ohne) {
        final s = _vorDemTor(p)..grummelImBild = () => true;
        insTor(s);
        for (var i = 0; i < 60; i++) {
          bild(s, 0.016);
          expect(s.versteck.aktiv, isFalse);
          expect(versteckAnsage(s), isNull);
        }
      }
    });

    test('Abtauchen 400 ms, nur wenn er im Bild ist; ohne Animationen '
        'sofort', () {
      final p = plaeneMitVersteck(4).first;
      final s = _versteckt(p, imBild: true);
      while (s.versteck.ms < 400) {
        expect((s.versteck.tauchtAb, s.versteck.lugt), (true, false));
        expect(versteckAnsage(s), isNull);
        bild(s, 0.016);
      }
      expect((s.versteck.tauchtAb, s.versteck.lugt), (false, true));
      expect(versteckAnsage(s), 'Da lugt jemand hervor');
      expect(_versteckt(p).versteck.lugt, isTrue);

      final ruhig = _vorDemTor(p)
        ..animationenAus = true
        ..grummelImBild = () => true;
      insTor(ruhig);
      while (!ruhig.versteck.aktiv) {
        bild(ruhig, 0.016);
      }
      expect(ruhig.versteck.lugt, isTrue);
    });
  });

  group('LA-45: Ende, wenn er nicht gefunden wird', () {
    test('sobald Rätsel 2 aufgeht', () {
      final s = _versteckt(plaeneMitVersteck(4).first);
      final m = s.plan.maze, k = s.plan.crystals.last;
      final n = Direction.values
          .where((d) => m.isOpen(k, d))
          .map((d) => m.neighbor(k, d))
          .first;
      stelle(s, n);
      s.steer(richtung(n, k));
      while (s.activePuzzle == null) {
        expect(s.versteck.lugt, isTrue);
        s.fog.elapsed = 0;
        s.update(0.016);
      }
      expect(s.activePuzzle, k);
      expect(s.versteck.aktiv, isFalse);
      expect(versteckAnsage(s), isNull);
    });

    test('sobald der Nebel seine Zelle deckt, und er kommt nicht wieder', () {
      final s = _versteckt(plaeneMitVersteck(4).first);
      final m = s.plan.maze, platz = s.plan.versteck!;
      stelle(s, m.exit);
      nebelAuf(s, platz.y - 0.02);
      while (!s.unterNebel(platz)) {
        expect(s.versteck.lugt, isTrue);
        s.update(0.016);
      }
      expect(s.status, LevelStatus.playing);
      expect(s.versteck.aktiv, isFalse);
      // Der Nebel weicht, das Kind geht noch einmal durchs Tor.
      nebelAuf(s, -1);
      stelle(s, m.torUnten!);
      insTor(s);
      for (var i = 0; i < 40; i++) {
        s.update(0.016);
        expect(s.versteck.aktiv, isFalse);
      }
      expect(s.mover.y, greaterThan(m.torReihe!));
    });
  });

  test('LA-52: Pause und Rätsel halten die Uhr an', () {
    final s = _versteckt(plaeneMitVersteck(4).first);
    final ms = s.versteck.ms;
    s.paused = true;
    for (var i = 0; i < 50; i++) {
      s.update(0.016);
    }
    expect(s.versteck.ms, ms);
    s
      ..paused = false
      ..activePuzzle = s.plan.crystals.first;
    for (var i = 0; i < 50; i++) {
      s.fog.elapsed = 0;
      s.update(0.016);
    }
    expect(s.versteck.ms, ms);
    s
      ..activePuzzle = null
      ..update(0.016);
    expect(s.versteck.ms, greaterThan(ms));
  });

  test('Genau ein Grummel in jedem Bild: Kante im Bild, Kante außerhalb, '
      'Rückweg, Ende durch Nebel', () async {
    final p = plaeneMitVersteck(4).first;
    for (final kanteImBild in [true, false]) {
      final s = _vorDemTor(p);
      final m = p.maze, layout = WorldLayout(m);
      const stufe = 1;
      late Rect sicht;
      final nebel = FogComponent(s, layout, () => sicht, stufe: stufe);
      s.grummelImBild = () => nebel.grummelImBild;
      final teile = [
        for (final oben in [false, true])
          VersteckComponent(s, layout, stufe: stufe, oben: oben),
      ];
      final v = layout.cellCenter(p.versteck!.x + 0.0, p.versteck!.y + 0.0);

      Future<void> pruefe(String wo) async {
        nebel.update(0.016);
        final kante = nebel.fogTop;
        // Der Bildrand liegt weit unter der Kante oder ein Stück darüber.
        sicht = Rect.fromLTRB(
          0,
          0,
          layout.width,
          kanteImBild ? kante + 40 : kante - 40,
        );
        if (!nebel.grummelImBild) {
          expect(kanteImBild, isFalse);
        }
        final anKante = (await Pixel.von(
          Rect.fromLTWH(0, kante.floorToDouble() - 40, layout.width, 80),
          (c) => nebel.render(c),
        )).mit(grummelKoerper).length;
        final imVersteck = (await Pixel.von(
          Rect.fromCenter(center: v, width: 48, height: 48),
          (c) {
            for (final t in teile) {
              t.render(c);
            }
          },
        )).mit(grummelKoerper).length;
        if (kanteImBild) {
          expect(
            [anKante > 10, imVersteck > 10].where((x) => x),
            hasLength(1),
            reason: '$wo: $anKante an der Kante, $imVersteck im Versteck',
          );
          expect(anKante == 0 || imVersteck == 0, isTrue, reason: wo);
        } else {
          // Er ist nicht im Bild oder sitzt schon im Versteck.
          expect(anKante, 0);
          expect(imVersteck > 10, s.versteck.aktiv, reason: wo);
        }
      }

      nebelAuf(s, m.torUnten!.y - 2.0);
      insTor(s);
      var bilder = 0;
      while (!s.versteck.aktiv || s.versteck.ms < 600) {
        await pruefe('hinauf ${s.versteck.ms}');
        s.update(0.016);
        bilder++;
      }
      expect(bilder, greaterThan(40));
      stelle(s, m.torOben!);
      nebelAuf(s, m.torUnten!.y - 2.0);
      s.steer(richtung(m.torOben!, m.torUnten!));
      for (var i = 0; i < 20; i++) {
        await pruefe('zurück $i');
        s.update(0.016);
      }
      expect(s.versteck.lugt, isTrue);
      stelle(s, m.exit);
      nebelAuf(s, p.versteck!.y - 0.01);
      for (var i = 0; i < 30; i++) {
        await pruefe('Nebel $i');
        s.update(0.016);
      }
      expect(s.versteck.aktiv, isFalse);
    }
  });

  test('Abtauchen: sinkt gleichmäßig 6 px, der Nebel vor ihm bleibt '
      'stehen', () async {
    final p = plaeneMitVersteck(4).first;
    final s = LevelSession(p)
      ..started = true
      ..solved.add(p.crystals.first);
    nebelAuf(s, 3);
    final layout = WorldLayout(p.maze);
    final nebel = FogComponent(
      s,
      layout,
      () => Rect.fromLTWH(0, 0, layout.width, layout.height),
      stufe: 1,
    )..update(0.5);
    Future<(int, int)> koerper() async {
      final y = (await Pixel.von(
        Rect.fromLTWH(0, nebel.fogTop.floorToDouble() - 30, layout.width, 60),
        (c) => nebel.render(c),
      )).mit(grummelKoerper).map((o) => o.$2).toList()..sort();
      return (y.first, y.last);
    }

    final (oben, unten) = await koerper();
    s.versteck.beginne(abtauchen: true);
    for (final (ms, px) in [(0, 0), (100, 2), (200, 3), (300, 5), (399, 6)]) {
      s.versteck.weiter(ms - s.versteck.ms);
      final (o, u) = await koerper();
      expect(o, oben + px, reason: '$ms ms');
      expect(u, lessThanOrEqualTo(unten + 1), reason: 'taucht ein');
    }
  });

  test('Lage nach der Tabelle der Design-Spec 1.7', () {
    expect(
      [
        for (final r in [9, 8, 7, 6]) versteckHub(r),
      ],
      [7, 7, 7, 5],
    );
    for (final (level, r) in [
      (4, 9), (5, 9), (6, 9), (7, 8), (8, 8), (9, 8), (10, 8), //
      (11, 7), (12, 7), (13, 7), (14, 7), (15, 6), (16, 6),
    ]) {
      for (final p in plaeneMitVersteck(level, seeds: 20)) {
        final z = _Szene(p);
        expect(z.r, r, reason: 'Level $level');
        final (x, y) = z.mitte;
        expect(z.unten - y, r == 6 ? 5 : 7);
        expect(
          x - z.zellMitte.dx.round(),
          r <= 7
              ? 0
              : const {
                  Seite.links: 2,
                  Seite.rechts: -2,
                  Seite.beide: 0,
                }[seiteVon(p)],
        );
      }
    }
  });

  test('LA-54: Radius 6 bis 9: Ohren, Augen und Lächeln frei, der Bauch '
      'hinter der Wand', () async {
    final gesehen = <(int, Seite)>{};
    for (final level in [4, 5, 7, 9, 11, 13, 15]) {
      for (final p in plaeneMitVersteck(level, seeds: 200)) {
        final z = _Szene(p);
        if (!gesehen.add((z.r, seiteVon(p)))) continue;
        final wo = 'Level $level, Radius ${z.r}, ${seiteVon(p)}';
        final ganz = await z.ganz(), allein = await z.allein();
        final leer = await z.ganz(mitGrummel: false);
        final (cx, cy) = z.mitte;
        bool frei((int, int) o) =>
            allein.farbe(o.$1, o.$2) == null ||
            ganz.farbe(o.$1, o.$2) == allein.farbe(o.$1, o.$2);

        final mund = allein.mit(_mund).toList();
        expect(mund.length, greaterThanOrEqualTo(5), reason: wo);
        expect(mund.every(frei), isTrue, reason: '$wo: Mund');

        // Augen: Ringe um (cx ± Abstand, Augenlinie).
        final er = (z.r * 0.26 + 0.6).round();
        final ab = er + 2 > (z.r * 0.4).round() ? er + 2 : (z.r * 0.4).round();
        final ey = cy - (z.r * 0.18).round();
        final verdeckt = <int>{};
        for (var y = ey - er - 1; y <= ey + er + 1; y++) {
          for (var x = cx - ab - er - 1; x <= cx + ab + er + 1; x++) {
            if (!frei((x, y))) verdeckt.add(x - cx);
          }
        }
        // Im Gang von oben ist die Zelle schmaler als beide Augen.
        expect(
          verdeckt,
          z.r >= 8 && seiteVon(p) == Seite.beide ? {-9, 8, 9} : isEmpty,
          reason: '$wo: Augen',
        );

        // Ohren: alles über den Augen, das in der Zelle liegt.
        final links = z.zellMitte.dx.round() - 8;
        for (final o in allein.orte) {
          if (o.$1 < links || o.$1 >= links + 16) continue;
          if (o.$2 >= z.unten - 16 && o.$2 < ey) {
            expect(frei(o), isTrue, reason: '$wo: Kopf $o');
          }
          // Bauch: Unter der Zelle ist nur Wand.
          if (o.$2 >= z.unten) {
            expect(ganz.farbe(o.$1, o.$2), leer.farbe(o.$1, o.$2), reason: wo);
          }
        }
        expect(
          allein.orte.any(
            (o) => o.$2 >= z.unten && allein.farbe(o.$1, o.$2) != null,
          ),
          isTrue,
          reason: '$wo: Der Körper geht hinter der Wand weiter',
        );
      }
    }
    expect({for (final g in gesehen) g.$1}, {6, 7, 8, 9});
    for (final r in [8, 9]) {
      expect(gesehen.where((g) => g.$1 == r), hasLength(3), reason: 'r $r');
    }
  });

  test('LA-54: Ohren alle 2,4 s für 200 ms, Blinzeln alle 3,6 s für 150 ms, '
      'sonst keine Bewegung', () async {
    final z = _Szene(plaeneMitVersteck(4).first);
    final ey = z.mitte.$2 - 2;
    final ohren = <int>[], zu = <int>[];
    Set<(int, int)>? mund;
    for (var ms = 5; ms < 8000; ms += 25) {
      z.s.versteck.weiter(ms - z.s.versteck.ms);
      final b = await z.allein();
      final oben = b.orte
          .where((o) => b.farbe(o.$1, o.$2) != null)
          .map((o) => o.$2)
          .reduce((a, c) => a < c ? a : c);
      expect(oben, isIn([z.unten - 16, z.unten - 15]), reason: '$ms ms');
      if (oben == z.unten - 16) ohren.add(ms);
      if (b.mit(hex('#fbf7ee')).where((o) => o.$2 <= ey).isEmpty) zu.add(ms);
      final m = b.mit(_mund).toSet();
      expect(m, mund ??= m, reason: 'bleibt am Platz');
    }
    List<int> fenster(int von, int bis) => [
      for (var ms = 5; ms < bis; ms += 25)
        if (ms >= von) ms,
    ];
    expect(ohren, [
      for (final k in [0, 1, 2]) ...fenster(2200 + 2400 * k, 2400 + 2400 * k),
    ]);
    expect(zu, [...fenster(3400, 3550), ...fenster(7000, 7150)]);

    // „Animationen entfernen“: ein Bild, auch wo sonst Ohren und Lider gehen.
    z.s.animationenAus = true;
    final still = (await z.allein()).daten.buffer.asUint8List();
    for (final ms in [9500, 10700, 12000]) {
      z.s.versteck.weiter(ms - z.s.versteck.ms);
      expect((await z.allein()).daten.buffer.asUint8List(), still);
    }
  });

  test('LA-47: In jeder Entwicklungsstufe lieb: Lächeln, keine Zähne, keine '
      'Brauen, nichts Dunkles hinter ihm', () async {
    final p = plaeneMitVersteck(4)
        .firstWhere((p) => seiteVon(p) != Seite.beide);
    for (var stufe = 1; stufe <= 7; stufe++) {
      final z = _Szene(p, stufe: stufe);
      final ganz = await z.ganz(), allein = await z.allein();
      final leer = await z.ganz(mitGrummel: false);
      final (cx, cy) = z.mitte;
      for (final (x, y) in ganz.orte) {
        // Außerhalb seines Bildes ist der Boden unverändert.
        if (allein.farbe(x, y) == null) {
          expect(ganz.farbe(x, y), leer.farbe(x, y), reason: 'Stufe $stufe');
        }
      }
      // Der Mund lächelt: Die Mitte liegt tiefer als die Winkel.
      final mund = allein.mit(_mund).toList();
      final tief = mund.where((o) => o.$1 == cx).map((o) => o.$2).single;
      final winkel = mund
          .where((o) => (o.$1 - cx).abs() >= 2)
          .map((o) => o.$2)
          .reduce((a, b) => a < b ? a : b);
      expect(tief, greaterThan(winkel));
      // Keine Zähne: nichts Weißes zwischen den Mundwinkeln.
      final halb = mund.map((o) => (o.$1 - cx).abs()).reduce(max);
      for (var y = winkel; y <= tief; y++) {
        for (var x = cx - halb; x <= cx + halb; x++) {
          expect(
            allein.farbe(x, y),
            isNot(anyOf(hex('#ffffff'), hex('#fbf7ee'))),
          );
        }
      }
      // Keine Brauen: kein Umriss frei zwischen Kopfkante und Augen.
      final er = (z.r * 0.26 + 0.6).round();
      final ey = cy - (z.r * 0.18).round();
      final braue = [
        for (var x = cx - 3; x <= cx + 3; x++)
          for (var y = ey - er - 3; y < ey - er - 1; y++)
            if (y > cy - (z.r * 0.92).round() + 1 &&
                allein.farbe(x, y) == _umriss)
              (x, y),
      ];
      expect(braue, isEmpty, reason: 'Stufe $stufe');
    }
  });

  test('LA-53: Level 13 und 15: Mütze und Bommel ganz zu sehen, auch über der '
      'oberen Wand', () async {
    for (final level in [13, 15]) {
      final seiten = <Seite>{};
      for (final p in plaeneMitVersteck(level, seeds: 200)) {
        if (!seiten.add(seiteVon(p))) continue;
        final z = _Szene(p);
        final ganz = await z.ganz(), allein = await z.allein();
        final (cx, cy) = z.mitte;
        final capY = cy - (z.r * 0.95).round();
        var ueber = 0, n = 0;
        for (var y = capY - 7; y <= capY + 1; y++) {
          for (var x = cx - 7; x <= cx + 7; x++) {
            if (!_muetze.contains(allein.farbe(x, y))) continue;
            n++;
            if (y < z.unten - 16) ueber++;
            expect(
              ganz.farbe(x, y),
              allein.farbe(x, y),
              reason: '$level $x $y',
            );
          }
        }
        expect(n, greaterThan(60));
        expect(ueber, greaterThanOrEqualTo(level == 13 ? 15 : 6));
      }
      expect(seiten, hasLength(greaterThanOrEqualTo(2)));
    }
  });

  test('Was er auf dem Kopf trägt, liegt vor der oberen Wand, die Schleife '
      'nicht', () async {
    final p = plaeneMitVersteck(5)
        .firstWhere((p) => seiteVon(p) == Seite.rechts);
    final kopf = itemsImSlot(ItemSlot.kopf).first.id;
    final z = _Szene(p, items: {ItemSlot.kopf: kopf});
    final ohne = await _Szene(p).ganz(), mit = await z.ganz();
    final allein = await z.allein();
    final wand = z.unten - 16;
    var n = 0;
    for (final (x, y) in mit.orte.where((o) => o.$2 < wand)) {
      final (cx, _) = z.mitte;
      if ((x - cx).abs() <= 7 && allein.farbe(x, y) != null) {
        n++;
        expect(mit.farbe(x, y), allein.farbe(x, y));
      } else {
        expect(mit.farbe(x, y), ohne.farbe(x, y));
      }
    }
    expect(n, greaterThan(0));
  });

  test('Größe bleibt die von der Nebelkante', () {
    for (final level in [4, 7, 13, 15]) {
      final z = _Szene(plaeneMitVersteck(level).first);
      final nebel = FogComponent(
        z.s,
        z.layout,
        () => Rect.zero,
        stufe: z.stufe,
      );
      expect(z.r, spriteRadius(nebel.zielFaktor));
    }
  });
}
