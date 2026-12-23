import 'dart:ui' as ui;

import 'package:dreamfall/core/fog.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/glitzerspur.dart' show SpurFarben;
import 'package:dreamfall/game/laternen.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/laterne_sprite.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';

/// Laternen gegen den Nebel (UX-Spec 11.3), ohne Oberfläche.

LevelSession _session(int level, int anzahl) =>
    LevelSession(planMitLaternen(level, anzahl))..started = true;

LaternenAnsicht _bild(LaternenStand l, {bool ruhig = false}) =>
    LaternenAnsicht.von(l, ruhig: ruhig);

double _haltelinie(LaternenStand l) => l.laterne.kreuzung.y - 0.625;

/// Spielt in Schritten von [dt], bis [fertig] gilt. Gibt die Zeit zurück.
double _bis(LevelSession s, double dt, bool Function() fertig) {
  var t = 0.0;
  for (var i = 0; !fertig(); i++) {
    expect(i, lessThan(100000), reason: 'kommt nicht zum Ende');
    s.update(dt);
    t += dt;
  }
  return t;
}

void main() {
  test('LA-21: Laterne auf einer Wandkachel, Fuß nie auf dem Boden, nie in '
      'der Reihe von Tor-Pfosten und Bett', () {
    for (final (level, anzahl) in [(2, 1), (5, 2), (9, 2), (14, 3)]) {
      for (var seed = 1; seed <= 40; seed++) {
        final p = LevelPlan.generate(level: level, seed: seed);
        final l = WorldLayout(p.maze);
        expect(p.laternen.length, lessThanOrEqualTo(anzahl));
        for (final laterne in p.laternen) {
          final (r, c) = laterne.wandkachel;
          final grund = 'Level $level, Seed $seed, $laterne';
          expect(l.isFloor(r, c), isFalse, reason: grund);
          final (kr, kc) = l.cellTile(laterne.kreuzung);
          expect((r - kr).abs(), 1, reason: grund);
          expect((c - kc).abs(), 1, reason: grund);
          expect(r, isNot(l.torKachel!.$1), reason: grund);
          // Der Fuß (Zeile 9 bis 13 des Sprites) liegt ganz auf der Kachel.
          final ort = laternenOrt(l, laterne);
          expect(ort.dx, l.tileX(c) + 4, reason: grund);
          expect(ort.dy + 9, greaterThanOrEqualTo(l.tileY(r)), reason: grund);
          expect(ort.dy + 14, lessThanOrEqualTo(l.tileY(r) + 16));
          expect(
            ort.dy,
            l.tileY(r) - (l.isFloor(r + 1, c) ? 6 : 3),
            reason: grund,
          );
        }
      }
    }
  });

  testWidgets('LA-21: brennt sie, liegt der Lichtkreis auf der Kreuzung', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final (level, anzahl) in [(2, 1), (5, 2), (9, 2), (13, 3)]) {
        final s = _session(level, anzahl);
        final welt = DreamWorld.forLevel(level);
        final l = WorldLayout(s.plan.maze);
        final licht = LichtkreisComponent(s, l, welt);
        Future<Set<(int, int)>> pixel(ui.Color farbe) async {
          final rec = ui.PictureRecorder();
          licht.render(ui.Canvas(rec));
          final w = l.width.ceil(), h = l.height.ceil();
          final img = await rec.endRecording().toImage(w, h);
          final d = (await img.toByteData())!;
          final argb = farbe.toARGB32();
          final rgba = ((argb & 0xFFFFFF) << 8) | 0xFF;
          return {
            for (var y = 0; y < h; y++)
              for (var x = 0; x < w; x++)
                if (d.getUint32((y * w + x) * 4) == rgba) (x, y),
          };
        }

        final flaeche = hex('#fff6c2');
        expect(await pixel(flaeche), isEmpty, reason: 'aus: kein Licht');
        zuendeAn(s, s.laternen.first);
        s.update(0.3);
        final k = s.laternen.first.laterne.kreuzung;
        final m = l.cellCenter(k.x.toDouble(), k.y.toDouble());
        final hell = await pixel(flaeche);
        expect(hell.length, greaterThan(120));
        for (final (x, y) in hell) {
          expect(
            (ui.Offset(x.toDouble(), y.toDouble()) - m).distance,
            lessThan(14),
          );
        }
        // Dieselbe Bayer-Matrix wie im Rest der Welt.
        for (final (x, y) in hell) {
          final d = (ui.Offset(x.toDouble(), y.toDouble()) - m).distance;
          if (d < 12.5) {
            expect(bayer[y & 3][x & 3], lessThan(d < 8 ? 8 : 4));
          }
        }
        if (welt != DreamWorld.wolkenwiese) {
          final rand = await pixel(hex(SpurFarben.von(welt).kern));
          expect(rand, hasLength(24), reason: '$welt');
        }
      }
    });
  });

  group('LA-22 Anzünden', () {
    test('LA-22: ab 6 px vor der Kreuzungsmitte, einmal, ohne Anhalten', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      final (von, richtung) = zugang(s, l);
      final gemeldet = <Object>[];
      s.onLaterneAngezuendet = gemeldet.add;
      stelle(s, von);
      s.steer(richtung);
      // 1 px je Schritt: 32 px je Feld, 4 Felder je Sekunde.
      const px = 1 / 128;
      for (var i = 0; i < 25; i++) {
        s.update(px);
      }
      expect(l.zustand, LaternenZustand.aus, reason: '7 px davor');
      s.update(px);
      expect(l.zustand, LaternenZustand.brennt, reason: '6 px davor');
      expect(s.mover.moving, richtung, reason: 'die Figur läuft weiter');
      expect(s.mover.progress, closeTo(26 / 32, 1e-9));
      for (var i = 0; i < 40; i++) {
        s.update(px);
      }
      expect(gemeldet, [l.laterne]);
    });

    test('LA-22: umdrehen 5 px vor der Mitte zündet auch an', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      final (von, richtung) = zugang(s, l);
      stelle(s, von);
      s.steer(richtung);
      s.update(27 / 128);
      s.steer(richtung.opposite);
      expect(l.zustand, LaternenZustand.brennt);
    });

    test('LA-22: ein großer Zeitschritt läuft nicht an ihr vorbei', () {
      for (final dt in [0.1, 2.0]) {
        final s = _session(2, 1);
        final l = s.laternen.single;
        final (von, richtung) = zugang(s, l);
        var gemeldet = 0;
        s.onLaterneAngezuendet = (_) => gemeldet++;
        stelle(s, von);
        s.steer(richtung);
        // An der Kreuzung geht es gleich weiter.
        for (final d in [richtung, ...Direction.values]) {
          if (d != richtung.opposite &&
              s.plan.maze.isOpen(l.laterne.kreuzung, d)) {
            s.mover.queued = d;
            break;
          }
        }
        for (var t = 0.0; t < 2; t += dt) {
          s.update(dt);
        }
        expect(s.mover.cell, isNot(von));
        expect(gemeldet, 1, reason: 'Schritt $dt');
      }
    });

    test('LA-22: Funke, kleine Flamme, Flamme; Lichtkreis in 2 Stufen', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      expect(_bild(l).bild, LaternenBild.aus);
      expect(_bild(l).licht, 0);
      zuendeAn(s, l);
      // Von hier an zählt nur noch die Uhr.
      final rest = l.anMs!;
      expect(rest, lessThan(100));
      s.update((50 - rest) / 1000);
      expect(_bild(l).bild, LaternenBild.aus);
      expect(_bild(l).funkeDocht, isTrue);
      expect(_bild(l).licht, 0);
      s.update(0.1);
      expect(_bild(l).bild, LaternenBild.klein);
      expect(_bild(l).licht, 1);
      s.update(0.1);
      expect(_bild(l).bild, LaternenBild.an1);
      expect(_bild(l).licht, 2);
      s.update(0.4);
      expect(_bild(l).bild, LaternenBild.an2);
      s.update(0.4);
      expect(_bild(l).bild, LaternenBild.an1);
    });

    test('„Animationen entfernen“: sofort an, im Halt ohne Flackern', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      zuendeAn(s, l);
      expect(_bild(l, ruhig: true).bild, LaternenBild.an1);
      expect(_bild(l, ruhig: true).licht, 2);
      nebelAuf(s, _haltelinie(l) - 0.01);
      _bis(s, 0.016, () => l.haeltNebel);
      while (l.haeltNebel) {
        expect(_bild(l, ruhig: true).bild, LaternenBild.an1);
        expect(_bild(l, ruhig: true).funkeHub, isNull);
        s.update(0.1);
      }
      expect(_bild(l, ruhig: true).bild, LaternenBild.glut);
    });
  });

  group('LA-24 Halt', () {
    test('LA-24: ein Halt dauert ½ Reihenzeit, Kante y − 0,625, dann glimmt '
        'die Laterne und der Nebel läuft weiter', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      zuendeAn(s, l);
      nebelAuf(s, _haltelinie(l) - 0.05);
      _bis(s, 0.016, () => l.haeltNebel);
      final kante = s.fog.edge, zeit = s.fog.remainingSeconds;
      expect(kante, closeTo(_haltelinie(l), 1e-9));
      final halb = 0.5 * s.plan.timeLimit / s.plan.maze.height;
      final rest = l.haltRest;
      expect(halb - rest, inInclusiveRange(0, 0.0161));
      final t = _bis(s, 0.016, () {
        if (!l.haeltNebel) return true;
        expect(s.fog.edge, kante, reason: 'die Kante steht');
        expect(s.fog.remainingSeconds, zeit, reason: 'die Zeitleiste steht');
        return false;
      });
      expect(t, closeTo(rest, 0.017));
      expect(l.zustand, LaternenZustand.glimmt);
      expect(_bild(l).bild, LaternenBild.glut);
      expect(_bild(l).licht, 0);
      s.update(0.5);
      expect(s.fog.edge, greaterThan(kante));
    });

    test('LA-24: drei Laternen halten nacheinander, nie zwei zugleich; '
        'Summe bei 16 ms, 100 ms und 2 s gleich', () {
      for (final dt in [0.016, 0.1, 2.0]) {
        final s = _session(13, 3);
        for (final l in s.laternen.reversed) {
          zuendeAn(s, l);
        }
        final start = s.fog.elapsed;
        final reihenfolge = <LaternenStand>[];
        final t = _bis(s, dt, () {
          final jetzt = [
            for (final l in s.laternen)
              if (l.haeltNebel) l,
          ];
          expect(jetzt.length, lessThanOrEqualTo(1));
          for (final l in jetzt) {
            if (!reihenfolge.contains(l)) reihenfolge.add(l);
          }
          return s.laternen.every((l) => l.zustand == LaternenZustand.glimmt);
        });
        expect(reihenfolge, s.laternen);
        final gehalten = t - (s.fog.elapsed - start);
        expect(
          gehalten,
          closeTo(1.5 * s.plan.timeLimit / s.plan.maze.height, 1e-6),
          reason: 'Schritt $dt',
        );
      }
    });

    test('LA-24: ein einziger Schritt über alle Kanten verbraucht jeden '
        'Halt', () {
      final fog = Fog(timeLimit: 100, height: 10);
      // Reihenfolge des Anzündens ist egal.
      final b = fog.halteBei(6, 5);
      final a = fog.halteBei(2, 5);
      fog.update(100);
      expect(fog.elapsed, closeTo(90, 1e-9));
      expect([a.rest, b.rest], [0, 0]);
    });

    test('Flamme im Halt je 300 ms, Funkel-Kreuz steigt in 600 ms 6 px und '
        'macht 200 ms Pause', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      zuendeAn(s, l);
      s.update(1);
      nebelAuf(s, _haltelinie(l));
      expect(l.zustand, LaternenZustand.haelt);
      final hub = <int?>{};
      LaternenBild? vorher;
      var wechsel = 0;
      for (var i = 0; i < 160; i++) {
        s.update(0.01);
        final a = _bild(l);
        expect(a.licht, 2);
        expect(a.funkeHub == null, l.haltMs % 800 >= 600);
        hub.add(a.funkeHub);
        if (vorher != null && a.bild != vorher) wechsel++;
        vorher = a.bild;
      }
      expect(hub, {0, 1, 2, 3, 4, 5, 6, null});
      expect(wechsel, 5, reason: '1600 ms, Wechsel je 300 ms');
    });

    test(
      'glüht in den letzten 600 ms aus: klein mit halbem Licht, dann Glut',
      () {
        final s = _session(2, 1);
        final l = s.laternen.single;
        zuendeAn(s, l);
        nebelAuf(s, _haltelinie(l));
        final kante = s.fog.edge;
        s.update(l.haltRest - 0.65);
        expect(l.zustand, LaternenZustand.haelt);
        s.update(0.1);
        expect(l.zustand, LaternenZustand.gluehtAus);
        expect(_bild(l).bild, LaternenBild.klein);
        expect(_bild(l).licht, 1);
        s.update(0.3);
        expect(_bild(l).bild, LaternenBild.glut);
        expect(_bild(l).licht, 0);
        expect(s.fog.edge, kante, reason: 'der Nebel steht noch');
      },
    );
  });

  test('LA-25: Lichtstoß im Halt, der Rest bleibt und wird später '
      'verbraucht', () {
    for (final dt in [0.016, 0.1, 2.0]) {
      final s = _session(2, 1);
      final l = s.laternen.single;
      zuendeAn(s, l);
      final halb = l.haltRest;
      nebelAuf(s, _haltelinie(l));
      s.update(2);
      expect(l.haltRest, closeTo(halb - 2, 1e-9));
      final linie = s.fog.elapsed;
      s
        ..activePuzzle = s.plan.crystals.first
        ..solvePuzzle();
      expect(s.fog.elapsed, linie - 6, reason: 'der Nebel weicht');
      expect(l.zustand, LaternenZustand.brennt);
      s.update(5);
      expect(l.haltRest, closeTo(halb - 2, 1e-9), reason: 'Rest bleibt');
      final t = _bis(s, dt, () => l.zustand == LaternenZustand.glimmt);
      expect(
        t - (s.fog.elapsed - (linie - 1)),
        closeTo(halb - 2, 1e-6),
        reason: 'Schritt $dt',
      );
    }
  });

  test('LA-26: nicht angezündet: kein Halt, keine Meldung, Bild bleibt', () {
    final s = _session(2, 1);
    final l = s.laternen.single;
    s.onLaterneAngezuendet = (_) => fail('kein Anzünden');
    stelle(s, s.plan.maze.exit);
    nebelAuf(s, l.laterne.kreuzung.y - 1);
    final vorher = s.fog.elapsed;
    var t = 0.0;
    while (s.fog.edge < l.laterne.kreuzung.y + 0.5) {
      s.update(0.1);
      t += 0.1;
      expect(l.zustand, LaternenZustand.aus);
      expect(_bild(l).bild, LaternenBild.aus);
    }
    expect(s.fog.elapsed, closeTo(vorher + t, 1e-6), reason: 'kein Halt');
  });

  test('LA-27: glimmt: hält nicht noch einmal und lässt sich nach einem '
      'Lichtstoß nicht wieder anzünden', () {
    final s = _session(2, 1);
    final l = s.laternen.single;
    zuendeAn(s, l);
    nebelAuf(s, _haltelinie(l));
    s.update(l.haltRest);
    expect(l.zustand, LaternenZustand.glimmt);
    s.fog.pushBack(6);
    s.onLaterneAngezuendet = (_) => fail('nicht wieder anzünden');
    zuendeAn(s, l);
    expect(l.zustand, LaternenZustand.glimmt);
    final vorher = s.fog.elapsed;
    s.update(8);
    expect(s.fog.elapsed, closeTo(vorher + 8, 1e-9));
  });

  test('LA-28: Pause hält die Halte-Uhr an, ein Rätsel nicht', () {
    final s = _session(2, 1);
    final l = s.laternen.single;
    zuendeAn(s, l);
    nebelAuf(s, _haltelinie(l));
    s.update(1);
    final rest = l.haltRest, ms = l.haltMs;
    s.paused = true;
    s.update(3);
    expect(l.haltRest, rest);
    s.paused = false;
    s.activePuzzle = s.plan.crystals.first;
    s.update(1);
    expect(l.haltRest, closeTo(rest - 1, 1e-9));
    expect(l.haltMs, ms, reason: 'die Animation steht im Rätsel');
    final kante = s.fog.edge;
    s.update(l.haltRest);
    expect(s.fog.edge, kante);
    s.update(1);
    expect(s.activePuzzle, isNotNull);
    expect(s.fog.edge, greaterThan(kante), reason: 'der Nebel läuft weiter');
  });

  group('L2 spät angezündet', () {
    test('L2: Kante zwischen Haltelinie und Kreuzung, Halt sofort an dieser '
        'Stelle, ganze ½ Reihenzeit', () {
      for (final dt in [0.016, 0.1, 2.0]) {
        final s = _session(2, 1);
        final l = s.laternen.single;
        nebelAuf(s, l.laterne.kreuzung.y - 0.3);
        final (von, richtung) = zugang(s, l);
        stelle(s, von);
        // Der Weg von der Seite liegt auf derselben Höhe, von unten nicht.
        expect(von.y, l.laterne.kreuzung.y);
        s.steer(richtung);
        while (l.zustand == LaternenZustand.aus) {
          s.update(0.016);
        }
        expect(l.haeltNebel, isTrue, reason: 'hält sofort');
        final kante = s.fog.edge, start = s.fog.elapsed;
        expect(kante, greaterThan(_haltelinie(l)));
        expect(kante, lessThan(l.laterne.kreuzung.y));
        final halb = 0.5 * s.fog.reihenzeit;
        final schon = halb - l.haltRest;
        expect(schon, inInclusiveRange(0, 0.0161));
        stelle(s, s.plan.maze.exit);
        final t = _bis(s, dt, () {
          if (l.haeltNebel) expect(s.fog.edge, kante);
          return l.zustand == LaternenZustand.glimmt;
        });
        expect(t + schon - (s.fog.elapsed - start), closeTo(halb, 1e-6));
      }
    });

    test('L2: unter dem Nebel nicht anzündbar', () {
      final s = _session(2, 1);
      final l = s.laternen.single;
      final k = l.laterne.kreuzung;
      // Der Nebel hat die Kreuzung, aber noch nicht die Figur 5 px darüber.
      nebelAuf(s, k.y + 0.02);
      s.mover
        ..cell = k
        ..moving = Direction.up
        ..progress = 5 / 32;
      s.update(0.001);
      expect(s.status, LevelStatus.playing);
      expect(l.zustand, LaternenZustand.aus);
    });
  });

  test('„Eingeholt“ rechnet mit derselben Uhr: an der Laterne ½ Reihenzeit '
      'später', () {
    double bisEingeholt({required bool an}) {
      final s = _session(2, 1);
      final l = s.laternen.single;
      if (an) zuendeAn(s, l);
      stelle(s, zugang(s, l).$1);
      nebelAuf(s, l.laterne.kreuzung.y - 1);
      return _bis(s, 0.016, () => s.status == LevelStatus.caught);
    }

    final p = planMitLaternen(2, 1);
    expect(
      bisEingeholt(an: true) - bisEingeholt(an: false),
      closeTo(0.5 * p.timeLimit / p.maze.height, 0.033),
    );
  });

  test('Level 1: keine Laterne, die Nebel-Uhr läuft bitgleich wie vorher', () {
    for (var seed = 1; seed <= 20; seed++) {
      final p = LevelPlan.generate(level: 1, seed: seed);
      final s = LevelSession(p)..started = true;
      expect(s.laternen, isEmpty);
      stelle(s, p.maze.exit);
      var uhr = 0.0;
      for (var i = 0; i < 500; i++) {
        s.update(0.016);
        uhr += 0.016;
      }
      expect(s.fog.elapsed, uhr);
    }
  });
}
