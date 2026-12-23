import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/spur_verlauf.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flame/components.dart' show Component;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/schaefchen.dart';
import 'helpers/versteck.dart' show Pixel;

/// Schäfchen ohne Oberfläche (UX-Spec 11.2): wecken, einreihen, folgen.

SchafAnsicht _ansicht(LevelSession s, SchafStand schaf) =>
    SchafAnsicht.von(schaf, s.herde.schlafMs, ruhig: s.animationenAus);

/// Session mit einem Schäfchen in einem Gang der Tiefe 1 bzw. tiefer. Die
/// Figur steht auf dem einzigen Nachbarfeld.
LevelSession _amGang({required bool tiefe1}) {
  final plan = plaene(
    3,
    1,
  ).firstWhere((p) => gang(p.maze, p.schaefchen.single).tiefe1 == tiefe1);
  return LevelSession(plan);
}

void main() {
  group('SpurVerlauf', () {
    test(
      'misst um die Ecke, vergisst Altes und kennt keinen zu langen Weg',
      () {
        final v = SpurVerlauf(behalten: 5)..weiter(const Point(0, 0));
        expect(v.hinter(0), const Point<double>(0, 0));
        expect(v.hinter(1), isNull);
        v
          ..weiter(const Point(3, 0))
          ..weiter(const Point(3, 2));
        expect(v.laenge, 5);
        expect(v.hinter(3), const Point<double>(2, 0));
        for (var i = 3; i < 100; i++) {
          v.weiter(Point(3, i.toDouble()));
        }
        expect(v.hinter(5), const Point<double>(3, 94));
        expect(v.hinter(20), isNull);
      },
    );
  });

  test('LA-03: Es schläft und atmet 2 × 800 ms, bis die Figur kommt', () {
    final s = LevelSession(plaene(3, 1).first);
    final schaf = s.herde.staende.single;
    final bilder = <SchafBild>[];
    for (var i = 0; i < 40; i++) {
      final a = _ansicht(s, schaf);
      bilder.add(a.bild);
      expect(a.hub, 0);
      s.update(0.1);
    }
    for (var i = 0; i < 40; i++) {
      expect(
        bilder[i],
        (i ~/ 8).isEven ? SchafBild.schlaeft1 : SchafBild.schlaeft2,
        reason: '${i * 100} ms',
      );
    }
    expect(schaf.zustand, SchafZustand.schlaeft);
    expect(schaf.ort, Point(schaf.platz.x, schaf.platz.y));
    expect(s.herde.kette, isEmpty);

    s.animationenAus = true;
    for (var i = 0; i < 30; i++) {
      s.update(0.1);
      final a = _ansicht(s, schaf);
      expect(a.bild, SchafBild.schlaeft1);
    }
  });

  for (final ruhig in [false, true]) {
    test('Schläft im Seitengang: in jedem Bild genau ein kleines und ein '
        'großes Z, frei voneinander und vom Schäfchen'
        '${ruhig ? ' (ruhig)' : ''}', () async {
      // Linkes oberes weißes Pixel ab der Zellmitte, je 400 ms.
      const klein = [(5, -11), (5, -11), (5, -12), (6, -13), (5, -12), (5, -11)];
      const gross = [
        (9, -19), (9, -20), (10, -21), (10, -22), (10, -21), (9, -20), //
      ];
      final s = LevelSession(plaene(3, 1).first, animationenAus: ruhig);
      final layout = WorldLayout(s.plan.maze);
      final figur = PlayerComponent(
        s,
        layout,
        starBuddyA,
        DreamWorld.wolkenwiese,
      )..update(0);
      final kette = KetteComponent(
        s,
        layout,
        figur,
        starBuddyB,
        DreamWorld.wolkenwiese,
      );
      final platz = s.herde.staende.single.platz;
      final m = layout.cellCenter(platz.x + 0.0, platz.y + 0.0);
      final mx = m.dx.round(), my = m.dy.round();
      final tinte = hex('#2b1c12');
      for (var i = 0; i < 60; i++) {
        final stufe = ruhig ? 0 : (s.herde.schlafMs + 1e-6) ~/ 400 % 6;
        final b = await Pixel.von(
          Rect.fromLTRB(mx - 12.0, my - 26.0, mx + 20.0, my + 8.0),
          kette.render,
        );
        final wo = '${s.herde.schlafMs} ms';
        // Alles über dem Schäfchen: Weiß, Tinte darum herum, sonst nichts.
        Set<(int, int)> form((int, int) ort, List<String> z) => {
          for (final (r, zeile) in z.indexed)
            for (var c = 0; c < 3; c++)
              if (zeile[c] == '#') (mx + ort.$1 + c, my + ort.$2 + r),
        };
        final k = form(klein[stufe], ['###', '.#.', '#..', '###']);
        final g = form(gross[stufe], ['###', '..#', '.#.', '#..', '###']);
        final weiss = k.union(g);
        Set<(int, int)> rand(Iterable<(int, int)> von) => {
          for (final (x, y) in von)
            for (var dx = -1; dx <= 1; dx++)
              for (var dy = -1; dy <= 1; dy++) (x + dx, y + dy),
        };
        expect(rand(k).intersection(rand(g)), isEmpty, reason: wo);
        final zz = rand(weiss);
        for (final (x, y) in b.orte) {
          final f = b.farbe(x, y);
          if (zz.contains((x, y))) {
            expect(
              f,
              weiss.contains((x, y)) ? hex('#ffffff') : tinte,
              reason: '$wo bei ${x - mx}, ${y - my}',
            );
          } else if (y < my - 5) {
            expect(f, isNull, reason: '$wo bei ${x - mx}, ${y - my}');
          } else if (f != null) {
            // Ein Pixel des Schäfchens, mindestens 1 px frei bis zum Z.
            expect(rand([(x, y)]).intersection(zz), isEmpty, reason: wo);
          }
        }
        s.update(0.1);
      }
    });
  }

  group('LA-04 Wecken (W1)', () {
    test('LA-04: Tiefe 1: Vorbeilaufen und Stehen am Abzweig weckt nicht, '
        'Hineinlaufen weckt einmal', () {
      var geprueft = 0;
      for (final plan in plaene(3, 1).take(60)) {
        final c = plan.schaefchen.single, m = plan.maze;
        final g = gang(m, c);
        if (!g.tiefe1) continue;
        final arme = [
          for (final d in Direction.values)
            if (m.isOpen(g.nachbar, d) && m.neighbor(g.nachbar, d) != c)
              m.neighbor(g.nachbar, d),
        ];
        // Kein Halt an Kristall oder Tor.
        if (arme.any(plan.crystals.contains) ||
            arme.contains(m.torOben) ||
            g.nachbar == m.torUnten ||
            plan.crystals.contains(g.nachbar)) {
          continue;
        }
        geprueft++;
        for (final dt in [0.016, 0.1]) {
          final s = LevelSession(plan);
          var rufe = 0;
          s.onSchaefchenWach = (_) => rufe++;
          stelle(s, arme[0]);
          laufeZu(s, g.nachbar, dt: dt);
          laufeZu(s, arme[1], dt: dt);
          laufeZu(s, g.nachbar, dt: dt);
          stelle(s, g.nachbar);
          for (var i = 0; i < 100; i++) {
            bild(s, dt);
          }
          expect(rufe, 0, reason: 'am Abzweig');
          s.steer(richtung(g.nachbar, c));
          bild(s, dt);
          expect(rufe, 1, reason: 'im Gang');
          expect(s.mover.isMoving, isTrue, reason: 'die Figur hält nicht an');
          laufeZu(s, c, dt: dt);
          laufeZu(s, g.nachbar, dt: dt);
          laufeZu(s, c, dt: dt);
          expect(rufe, 1, reason: 'nur einmal');
        }
      }
      expect(geprueft, greaterThan(5));
    });

    test('LA-04: Tiefe 2 oder 3: ein Feld davor weckt, vorher nicht', () {
      final s = _amGang(tiefe1: false);
      final schaf = s.herde.staende.single;
      final n = gang(s.plan.maze, schaf.platz).nachbar;
      while (schaf.zustand == SchafZustand.schlaeft) {
        expect(s.mover.cell == n, isFalse);
        wischeNach(s, schaf.platz);
        bild(s, 0.016);
      }
      expect(s.mover.cell, n);
    });

    test('LA-04: Durch eine Wand weckt nichts', () {
      var geprueft = 0;
      for (final plan in plaene(3, 1).take(40)) {
        final c = plan.schaefchen.single, m = plan.maze;
        for (final d in Direction.values) {
          final n = m.neighbor(c, d);
          if (!m.contains(n) || m.isOpen(c, d)) continue;
          final s = LevelSession(plan);
          stelle(s, n);
          for (var i = 0; i < 20; i++) {
            s.update(0.05);
          }
          expect(s.herde.kette, isEmpty);
          geprueft++;
        }
      }
      expect(geprueft, greaterThan(40));
    });

    test('LA-04: Es wacht in 350 ms auf, mit 3 px Hüpfer, und folgt dann', () {
      final s = _amGang(tiefe1: false);
      final schaf = s.herde.staende.single;
      while (schaf.zustand == SchafZustand.schlaeft) {
        wischeNach(s, schaf.platz);
        bild(s, 0.01);
      }
      final hub = <int, int>{};
      while (schaf.zustand == SchafZustand.wachtAuf) {
        final a = _ansicht(s, schaf);
        expect(a.bild, SchafBild.steht);
        expect(a.zzz, isNull);
        hub[schaf.wachMs!.round()] = a.hub;
        bild(s, 0.01);
      }
      expect(schaf.wachMs, closeTo(350, 1e-6));
      expect(hub[0], 0);
      expect(hub[150], 0);
      expect(hub[250], 3);
      expect(hub[340], lessThan(2));
      while (schaf.zustand == SchafZustand.reihtSichEin) {
        bild(s, 0.01);
      }
      expect(schaf.wachMs, closeTo(650, 1e-6));
      expect(schaf.zustand, SchafZustand.folgt);
    });
  });

  test('LA-07: Im Stehen bleibt der Abstand, das Schwänzchen wackelt alle 2 s, '
      'jeder Wisch gilt sofort', () {
    final plan = plaene(7, 2).first;
    final s = LevelSession(plan);
    weckeAlle(s);
    // Auf den Abzweig, dort ist die Wahl am größten.
    final k = plan.maze
        .shortestPath(plan.schaefchen.last, plan.maze.start)
        .firstWhere(
          (c) =>
              Direction.values.where((d) => plan.maze.isOpen(c, d)).length >= 3,
        );
    laufeZu(s, k);
    s.mover
      ..moving = null
      ..progress = 0;
    bild(s, 0.05);
    final orte = kettenOrte(s.herde);
    bild(s, 0.05);
    final wackelt = <bool>[];
    for (var i = 0; i < 80; i++) {
      expect(kettenOrte(s.herde), orte);
      for (final schaf in s.herde.kette) {
        final a = _ansicht(s, schaf);
        expect(a.hub, 0);
        expect(a.bild, isNot(SchafBild.tapst));
      }
      wackelt.add(_ansicht(s, s.herde.kette.first).bild == SchafBild.wackelt);
      bild(s, 0.05);
    }
    expect(wackelt.where((x) => x), hasLength(8), reason: '2 × 200 ms in 4 s');
    s.animationenAus = true;
    for (var i = 0; i < 50; i++) {
      bild(s, 0.05);
      expect(_ansicht(s, s.herde.kette.first).bild, SchafBild.steht);
    }
    for (final d in Direction.values.where((d) => plan.maze.isOpen(k, d))) {
      stelle(s, k);
      s.steer(d);
      expect(s.mover.moving, d);
      bild(s, 0.016);
      expect(s.mover.progress, closeTo(0.064, 1e-9), reason: 'volles Tempo');
    }
  });

  test('LA-12: Unter dem Nebel schläft es weiter, nach dem Lichtstoß wacht es '
      'auf', () {
    // Der Gang führt von oben hinein: Das Schäfchen liegt schon im Nebel, die
    // Figur noch nicht.
    final plan = plaene(3, 1).firstWhere((p) {
      final c = p.schaefchen.single;
      return gang(p.maze, c).nachbar.y == c.y + 1;
    });
    final s = LevelSession(plan);
    final schaf = s.herde.staende.single, c = schaf.platz;
    var rufe = 0;
    s.onSchaefchenWach = (_) => rufe++;
    s.started = true;
    stelle(s, Cell(c.x, c.y + 1));
    nebelAuf(s, c.y + 0.2);
    s.steer(Direction.down);
    s.update(0.1);
    s.mover.steer(Direction.up);
    s.update(0.05);
    expect(s.status, LevelStatus.playing);
    expect(s.mover.y, lessThan(c.y + 1));
    expect(schaf.zustand, SchafZustand.schlaeft);
    expect(rufe, 0);
    expect(schafAnsage(s, schaf), isNull);
    nebelAuf(s, c.y - 0.5);
    expect(schafAnsage(s, schaf), 'Schäfchen, schläft');
    s.update(0.01);
    expect(schaf.zustand, SchafZustand.wachtAuf);
    expect(schafAnsage(s, schaf), 'Schäfchen folgt dir');
    expect(rufe, 1);
  });

  test(
    'LA-18: Das goldene Glöckchen ist in jedem Bild an derselben Stelle',
    () {
      final fest = {(10, 5), (10, 6)};
      for (final b in SchafBild.values) {
        final rows = schafSprite(b).rows;
        expect(rows.first.length, 16);
        expect(rows, hasLength(b == SchafBild.schlaeft2 ? 9 : 10));
        final gold = {
          for (final (y, r) in rows.indexed)
            for (var x = 0; x < r.length; x++)
              if (r[x] == 'y') (x, y),
        };
        expect(gold, containsAll(fest), reason: '$b');
        expect(rows.join().split('Y'), hasLength(2), reason: '$b');
      }
    },
  );

  group('Kette', () {
    for (final ms in [16, 100]) {
      final dt = ms / 1000;

      test('LA-76: 15, 31 und 47 px entlang des Wegs, nie in einer Wand, bei '
          '$ms ms je Bild', () {
        var bilder = 0, ecken = 0;
        for (final level in [7, 13]) {
          for (final plan in plaene(level, 2).take(4)) {
            final s = LevelSession(plan);
            final layout = WorldLayout(plan.maze);
            final weg = WegMesser(s);
            final rng = Random(plan.seed);
            for (final c in plan.schaefchen) {
              laufeZu(s, c, dt: dt, jeBild: weg.merke);
              for (var t = 0.0; t < 0.8; t += dt) {
                bild(s, dt);
                for (final schaf in s.herde.kette) {
                  expect(aufBoden(layout, schaf.ort), isTrue);
                }
              }
            }
            expect(
              [for (final k in s.herde.kette) k.platz],
              plan.schaefchen,
              reason: 'Reihenfolge des Aufwachens',
            );
            // Kreuz und quer, auch mitten im Gang umdrehen und stehen.
            for (var i = 0; i < 40000 ~/ ms; i++) {
              final m = s.mover;
              if (m.isMoving) {
                if (rng.nextInt(1500 ~/ ms) == 0) s.steer(m.moving!.opposite);
              } else if (rng.nextInt(3) == 0) {
                s.steer(Direction.values[rng.nextInt(4)]);
              }
              bild(s, dt);
              if (s.status != LevelStatus.playing) break;
              weg.merke();
              final orte = kettenOrte(s.herde);
              for (final (k, ort) in orte.indexed) {
                final soll = weg.hinter(15 + 16.0 * k)!;
                expect(
                  abstandPx(ort, soll),
                  lessThan(1),
                  reason: 'Glied $k, Level $level, Seed ${plan.seed}',
                );
                expect(aufBoden(layout, ort), isTrue);
              }
              bilder++;
              if (orte.first.x != orte.last.x && orte.first.y != orte.last.y) {
                ecken++;
              }
            }
          }
        }
        expect(bilder, greaterThan(1000));
        expect(ecken, greaterThan(100));
      });

      test('LA-77: Umdrehen: kein Halt, kein Hüpfer, nach 47 px stimmt die '
          'Reihenfolge, bei $ms ms je Bild', () {
        var geprueft = 0;
        for (final plan in plaene(7, 2).take(40)) {
          if (geprueft >= 8) break;
          final m = plan.maze;
          for (var x = 0; x < m.width; x++) {
            for (final d in [Direction.up, Direction.right]) {
              for (var y = 0; y < m.torReihe!; y++) {
                // Gerades Stück über drei Verbindungen.
                final z = [Cell(x, y)];
                while (z.length < 4 &&
                    m.contains(z.last) &&
                    m.isOpen(z.last, d)) {
                  z.add(m.neighbor(z.last, d));
                }
                if (z.length < 4 || z.any(plan.crystals.contains)) continue;
                if (z.last.y > m.torReihe!) continue;
                final s = LevelSession(plan);
                weckeAlle(s, dt: dt);
                laufeZu(s, z.first, dt: dt);
                stelle(s, z.first);
                while (s.mover.x + s.mover.y < z[2].x + z[2].y + 0.5) {
                  wischeNach(s, z.last);
                  bild(s, dt);
                }
                geprueft++;
                s.steer(d.opposite);
                final weg = WegMesser(s);
                var getroffen = 0;
                while (weg.weg < 47) {
                  final vorher = weg.weg;
                  if (!s.mover.isMoving) s.steer(d.opposite);
                  final alt = Point(s.mover.x, s.mover.y);
                  bild(s, dt);
                  weg.merke();
                  final jetzt = Point(s.mover.x, s.mover.y);
                  if (s.mover.isMoving) {
                    expect(weg.weg - vorher, closeTo(128 * dt, 1e-6));
                  }
                  for (final schaf in s.herde.kette) {
                    expect(_ansicht(s, schaf).hub, lessThanOrEqualTo(1));
                    if (abstandPx(schaf.ort, jetzt) < 8 ||
                        abstandPx(schaf.ort, alt) < 8) {
                      getroffen++;
                    }
                  }
                }
                expect(getroffen, greaterThan(0), reason: 'laufen vorbei');
                final figur = Point(s.mover.x, s.mover.y);
                for (final (k, ort) in kettenOrte(s.herde).indexed) {
                  expect(abstandPx(ort, figur), closeTo(15 + 16 * k, 1));
                  // Hinter der Figur: dort, wo sie herkommt.
                  expect(
                    (ort.x - figur.x) * d.dx + (ort.y - figur.y) * d.dy,
                    greaterThan(0),
                  );
                }
              }
            }
          }
        }
        expect(geprueft, greaterThan(3));
      });

      test('LA-79: In der Sackgasse läuft es in 300 ms auf seinen Platz und '
          'wartet dort, bei $ms ms je Bild', () {
        for (final plan in plaene(7, 2).take(10)) {
          final s = LevelSession(plan);
          final layout = WorldLayout(plan.maze);
          for (final (i, c) in plan.schaefchen.indexed) {
            final schaf = s.herde.staende[i];
            laufeZu(s, c, dt: dt);
            while (schaf.zustand != SchafZustand.folgt) {
              final alt = schaf.ort;
              bild(s, dt);
              expect(aufBoden(layout, schaf.ort), isTrue);
              // Kein Sprung: höchstens der Anteil am ganzen Weg.
              expect(
                abstandPx(schaf.ort, alt),
                lessThanOrEqualTo((31 + 16 * i) * ms / 300 + 0.01),
              );
            }
            expect(schaf.wachMs, lessThan(650 + ms));
            final figur = Point(s.mover.x, s.mover.y);
            expect((s.mover.cell, s.mover.isMoving), (c, false));
            // Figur 16 px, Schäfchen 16 px breit: ganz zu sehen.
            expect(abstandPx(schaf.ort, figur), greaterThanOrEqualTo(22));
            final ort = schaf.ort;
            expect(
              abstandPx(ort, s.herde.verlauf.hinter((31 + 16 * i) / 32)!),
              0,
            );
            for (var k = 0; k < 20; k++) {
              bild(s, dt);
            }
            expect(schaf.ort, ort);
          }
        }
      });
    }

    test('LA-79: Dreht die Figur gleich wieder um, kommt es ohne Sprung in '
        'die Kette', () {
      for (final plan in plaene(7, 2).take(20)) {
        for (final umkehr in [0.05, 0.3, 0.6, 0.9]) {
          final s = LevelSession(plan);
          final layout = WorldLayout(plan.maze);
          final schaf = s.herde.staende.first;
          final n = gang(plan.maze, schaf.platz).nachbar;
          laufeZu(s, n);
          stelle(s, n);
          s.steer(richtung(n, schaf.platz));
          while (s.mover.progress < umkehr) {
            bild(s, 0.01);
          }
          s.steer(richtung(schaf.platz, n));
          for (var i = 0; i < 100; i++) {
            final alt = schaf.ort;
            wischeNach(s, plan.maze.start);
            bild(s, 0.01);
            expect(aufBoden(layout, schaf.ort), isTrue);
            expect(abstandPx(schaf.ort, alt), lessThan(8));
          }
          expect(schaf.zustand, SchafZustand.folgt);
          expect(schaf.ort, s.herde.verlauf.hinter(31 / 32));
        }
      }
    });

    test('LA-79: „Animationen entfernen“: Es steht sofort in der Kette, ohne '
        'Laufbilder', () {
      final s = LevelSession(plaene(7, 2).first)..animationenAus = true;
      final schaf = s.herde.staende.first;
      while (schaf.zustand == SchafZustand.schlaeft) {
        wischeNach(s, schaf.platz);
        bild(s, 0.016);
      }
      for (var i = 0; i < 200; i++) {
        expect(schaf.zustand, SchafZustand.folgt);
        expect(schaf.ort, s.herde.verlauf.hinter(31 / 32));
        final a = _ansicht(s, schaf);
        expect((a.bild, a.hub, a.zzz), (SchafBild.steht, 0, null));
        wischeNach(s, i < 60 ? schaf.platz : s.plan.maze.start);
        bild(s, 0.016);
      }
    });

    test('Laufbilder: 2 zu je 150 ms, das zweite 1 px höher, Blick in '
        'Laufrichtung', () {
      final s = LevelSession(plaene(7, 2).first);
      weckeAlle(s);
      final schaf = s.herde.kette.first;
      final gesehen = <SchafBild>{};
      var links = 0, rechts = 0;
      final m = s.plan.maze;
      for (final ziel in [m.start, s.plan.schaefchen.first, m.start]) {
        laufeZu(
          s,
          ziel,
          jeBild: () {
            final a = _ansicht(s, schaf);
            if (!schaf.laeuft) return;
            gesehen.add(a.bild);
            final zwei = (schaf.gangMs ~/ 150).isOdd;
            expect(a.bild, zwei ? SchafBild.tapst : SchafBild.steht);
            expect(a.hub, zwei ? 1 : 0);
            a.links ? links++ : rechts++;
          },
        );
      }
      expect(gesehen, {SchafBild.steht, SchafBild.tapst});
      expect(links, greaterThan(0));
      expect(rechts, greaterThan(0));
    });

    test('Bei offenem Rätsel stehen die Schäfchen still', () {
      final s = LevelSession(plaene(7, 2).first);
      weckeAlle(s);
      final k = s.plan.crystals.first;
      while (s.activePuzzle == null) {
        wischeNach(s, k);
        s.fog.elapsed = 0;
        s.update(0.016);
      }
      final orte = kettenOrte(s.herde);
      for (var i = 0; i < 200; i++) {
        for (final schaf in s.herde.kette) {
          expect(_ansicht(s, schaf).bild, SchafBild.steht);
        }
        s.update(0.016);
      }
      expect(kettenOrte(s.herde), orte);
    });
  });

  testWidgets('LA-77: Zeichenfolge: Begleiter vor Schäfchen 1 vor '
      'Schäfchen 2, auch beim Umdrehen', (tester) async {
    final plan = plaene(7, 2).first;
    final s = LevelSession(plan), layout = WorldLayout(plan.maze);
    final figur = PlayerComponent(s, layout, starBuddyA, DreamWorld.spielzimmer)
      ..update(0);
    final kette = KetteComponent(
      s,
      layout,
      figur,
      starBuddyB,
      DreamWorld.spielzimmer,
    );
    weckeAlle(s);
    final rng = Random(5);
    var ueberdeckt = 0;
    await tester.runAsync(() async {
      for (var i = 0; i < 300; i++) {
        final m = s.mover;
        if (!m.isMoving) {
          s.steer(Direction.values[rng.nextInt(4)]);
        } else if (rng.nextInt(30) == 0) {
          s.steer(m.moving!.opposite);
        }
        bild(s, 0.016);
        kette.update(0.016);
        figur.update(0.016);
        final o = figur.position;
        final int ox = 80 - o.x.round(), oy = 80 - o.y.round();
        final rec = PictureRecorder();
        kette.render(Canvas(rec)..translate(ox.toDouble(), oy.toDouble()));
        final img = rec.endRecording().toImageSync(160, 160);
        final d = (await img.toByteData())!;
        img.dispose();

        // Von vorn nach hinten: Was schon belegt ist, verdeckt den Rest.
        final belegt = <(int, int)>{};
        void pruefe(PixelSprite p, int x, int y, {required bool links}) {
          for (final (r, zeile) in p.rows.indexed) {
            for (var c = 0; c < zeile.length; c++) {
              final f = p.pal[zeile[c]];
              if (f == null) continue;
              final ort = (x + ox + (links ? p.width - 1 - c : c), y + oy + r);
              if (!belegt.add(ort)) {
                ueberdeckt++;
                continue;
              }
              final v = d.getUint32((ort.$2 * 160 + ort.$1) * 4);
              expect(((v & 0xFF) << 24) | (v >> 8), f.toARGB32());
            }
          }
        }

        final b = kette.begleiterOrt;
        final bx = b.dx.round(), by = b.dy.round();
        pruefe(
          starBuddyB,
          bx - 8,
          by - 9 - ((kette.t * 3).floor() + 1) % 2,
          links: b.dx > o.x,
        );
        for (var x = -4; x < 4; x++) {
          belegt
            ..add((bx + x + ox, by + 6 + oy))
            ..add((bx + x + ox, by + 7 + oy));
        }
        for (final schaf in s.herde.kette) {
          final a = _ansicht(s, schaf), sp = schafSprite(a.bild);
          final m = schafOrt(layout, schaf);
          pruefe(
            sp,
            m.dx.round() - 8,
            m.dy.round() + 5 - sp.height - a.hub,
            links: a.links,
          );
        }
      }
    });
    expect(ueberdeckt, greaterThan(500));
  });

  for (final ms in [16, 100]) {
    testWidgets('Ohne Schäfchen ist der Begleiter Pixel für Pixel wie vorher, '
        '$ms ms je Bild', (tester) async {
      var verschieden = 0, bilder = 0;
      for (final level in [1, 2]) {
        final plan = LevelPlan.generate(level: level, seed: 4);
        final s = LevelSession(plan), layout = WorldLayout(plan.maze);
        final welt = DreamWorld.forLevel(level);
        final figur = PlayerComponent(s, layout, starBuddyA, welt)..update(0);
        final alt = BegleiterVorher(figur, starBuddyB, welt);
        final neu = KetteComponent(s, layout, figur, starBuddyB, welt);
        final rng = Random(level);
        Future<Uint8List> roh(Component c) async {
          final rec = PictureRecorder();
          final m = figur.position;
          c.render(
            Canvas(rec)
              ..translate(48 - m.x.roundToDouble(), 48 - m.y.roundToDouble()),
          );
          final img = rec.endRecording().toImageSync(96, 96);
          final d = await img.toByteData();
          img.dispose();
          return d!.buffer.asUint8List();
        }

        await tester.runAsync(() async {
          for (var i = 0; i < 400; i++) {
            final m = s.mover;
            if (!m.isMoving) {
              s.steer(Direction.values[rng.nextInt(4)]);
            } else if (rng.nextInt(1200 ~/ ms) == 0) {
              s.steer(m.moving!.opposite);
            }
            bild(s, ms / 1000);
            alt.update(ms / 1000);
            neu.update(ms / 1000);
            figur.update(ms / 1000);
            final a = await roh(alt), b = await roh(neu);
            expect(a.any((x) => x != 0), isTrue);
            bilder++;
            for (var k = 0; k < a.length; k++) {
              if (a[k] != b[k]) {
                verschieden++;
                break;
              }
            }
          }
        });
      }
      expect(bilder, 800);
      expect(verschieden, 0);
    });
  }
}
