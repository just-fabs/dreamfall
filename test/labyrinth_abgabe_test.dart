import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/abgabe.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/game/sternchen.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/bett_sprite.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show stelle;
import 'helpers/schaefchen.dart';

/// Abgabe am Tor ohne Oberfläche (UX-Spec 11.2): Zeitplan, Nebel, Zählung,
/// Bett.

/// Zählt die Rückrufe einer Session.
class _Rufe {
  _Rufe(LevelSession s) {
    s
      ..onSchaefchenAbgabe = ((_) => abgaben++)
      ..onSchaefchenStern = (() => sterne++)
      ..onBettLichtstoss = ((_) => licht++);
  }

  int abgaben = 0, sterne = 0, licht = 0;

  (int, int, int) get alle => (abgaben, sterne, licht);
}

/// Session mit [anzahl] folgenden Schäfchen vor dem offenen Tor.
LevelSession _vorDemTor(
  int anzahl, {
  LevelPlan? plan,
  bool vonOben = false,
  double dt = 0.016,
  bool ruhig = false,
}) {
  final s = LevelSession(
    plan ?? plaene(anzahl == 1 ? 3 : 7, anzahl == 1 ? 1 : 2).first,
  )..animationenAus = ruhig;
  kommVorsTor(s, anzahl: anzahl, vonOben: vonOben, dt: dt);
  expect(s.herde.kette, hasLength(anzahl));
  expect(s.herde.abgaben, isEmpty);
  return s;
}

/// Ein Bild mit dem Nebel in [reihen] Reihen Höhe, ohne dass er steigt. Gibt
/// zurück, um wie viele Reihen er gewichen ist.
double _bildMitNebel(LevelSession s, double dt, {double reihen = 1.5}) {
  final vorher = s.fog.elapsed = reihen * s.fog.reihenzeit;
  s.update(dt);
  final weg = (vorher + dt - s.fog.elapsed) / s.fog.reihenzeit;
  return weg.abs() < 0.1 ? 0 : weg;
}

/// Läuft durchs Tor bis zum Bild, in dem die Figur das Tor-Feld verlässt.
void _durchsTor(LevelSession s, {double dt = 0.016}) {
  final m = s.plan.maze;
  final von = s.mover.cell;
  s.steer(richtung(von, von == m.torUnten ? m.torOben! : m.torUnten!));
  for (var i = 0; i < 100; i++) {
    final p = s.mover.progress;
    _bildMitNebel(s, dt);
    if (s.herde.abgaben.isNotEmpty) {
      expect(p, lessThan(0.75), reason: 'im Bild davor noch im Tor-Feld');
      if (s.mover.cell == von) {
        expect(s.mover.progress, inInclusiveRange(0.75, 1));
      }
      return;
    }
    if (s.mover.cell == von) expect(s.mover.progress, lessThan(0.75));
  }
  throw StateError('keine Abgabe');
}

void main() {
  test('Zeitplan: jeder Stern und der Lichtstoß genau einmal, bei jeder '
      'Schrittweite', () {
    for (final schritt in [1.0, 16.0, 100.0, 5000.0]) {
      final a = Abgabe(2);
      final sterne = <double>[], licht = <double>[];
      while (a.ms < 3000) {
        final f = a.weiter(schritt);
        for (var i = 0; i < f.sterne; i++) {
          sterne.add(a.ms);
        }
        if (f.licht) licht.add(a.ms);
      }
      expect(sterne, hasLength(2));
      expect(licht, hasLength(1));
      if (schritt > 100) continue;
      expect(sterne[0], inInclusiveRange(550, 549 + schritt));
      expect(sterne[1], inInclusiveRange(700, 699 + schritt));
      expect(licht[0], inInclusiveRange(900, 899 + schritt));
    }
  });

  for (final ms in [16, 100]) {
    final dt = ms / 1000;
    for (final vonOben in [false, true]) {
      final wie = '${vonOben ? 'von oben' : 'von unten'}, $ms ms je Bild';
      for (final n in [1, 2]) {
        test('LA-08, LA-80: $n Schäfchen $wie: Absprung bei 31 und 47 px, '
            'Landung und Einschlafen nach der Tabelle', () {
          final s = _vorDemTor(n, vonOben: vonOben, dt: dt);
          final rufe = _Rufe(s);
          _durchsTor(s, dt: dt);
          expect(rufe.alle, (1, 0, 0));
          expect(s.schaefchenAbgegeben, n, reason: 'zählt sofort');
          expect(s.herde.kette, isEmpty);
          final a = s.herde.abgaben.single;
          final schafe = s.herde.schafeVon(a);
          expect(schafe, hasLength(n));
          expect(
            [for (final k in schafe) k.bettPlatz],
            [for (var i = 0; i < n; i++) i],
          );

          final ab = <int, double>{}, da = <int, double>{};
          for (var t = ms; t <= 2000; t += ms) {
            _bildMitNebel(s, dt);
            for (final (i, k) in schafe.indexed) {
              if (!k.abgesprungen) {
                expect(k.zustand, SchafZustand.wirdAbgegeben);
                // Bis dahin läuft es in der Kette mit.
                expect(k.ort, s.herde.verlauf.hinter((31 + 16 * i) / 32));
              } else if (!ab.containsKey(i)) {
                ab[i] = t.toDouble();
                expect(
                  abstandPx(k.ort, s.herde.verlauf.hinter((31 + 16 * i) / 32)!),
                  lessThan(1),
                );
              }
              if (k.zustand == SchafZustand.imBett) {
                da.putIfAbsent(i, () => t.toDouble());
              }
              expect(k.aufgerueckt, isFalse);
            }
          }
          for (var i = 0; i < n; i++) {
            expect(ab[i], inInclusiveRange(120 * (i + 1), 120 * (i + 1) + ms));
            expect(da[i], inInclusiveRange(420 + 120 * i, 420 + 120 * i + ms));
          }
          expect(rufe.alle, (1, n, 1));
        });

        test('LA-09: $n Schäfchen $wie: Der Nebel weicht bei 900 ms einmal um '
            '$n × ½ Reihe', () {
          final s = _vorDemTor(n, vonOben: vonOben, dt: dt);
          final rufe = _Rufe(s);
          _durchsTor(s, dt: dt);
          final gewichen = <int, double>{};
          for (var t = ms; t <= 3000; t += ms) {
            final weg = _bildMitNebel(s, dt);
            if (weg != 0) gewichen[t] = weg;
            expect(rufe.licht, t >= 900 ? 1 : 0, reason: '$t ms');
          }
          expect(gewichen, hasLength(1));
          expect(gewichen.keys.single, inInclusiveRange(900, 900 + ms));
          expect(gewichen.values.single, closeTo(n * 0.5, 1e-6));
        });
      }

      test('0 Schäfchen $wie: nichts passiert', () {
        final s = _vorDemTor(0, vonOben: vonOben, dt: dt);
        final rufe = _Rufe(s);
        final m = s.plan.maze;
        final von = s.mover.cell;
        s.steer(richtung(von, vonOben ? m.torUnten! : m.torOben!));
        for (var t = 0; t < 2000; t += ms) {
          expect(_bildMitNebel(s, dt), 0);
        }
        expect(rufe.alle, (0, 0, 0));
        expect(s.schaefchenAbgegeben, 0);
        expect(s.herde.abgaben, isEmpty);
      });
    }
  }

  test('LA-80: Schäfchen 2 steht noch um die Ecke und landet trotzdem im '
      'Bett', () {
    // Genau 1 px je Bild, damit die Figur auf der Feldmitte anhält.
    const dt = 1 / 128;
    var geprueft = 0;
    for (final plan in plaene(7, 2).take(40)) {
      final m = plan.maze;
      final s = _vorDemTor(2, plan: plan, dt: dt);
      // Der Weg kommt von der Seite unter das Tor.
      if (s.herde.begleiter!.x == m.torUnten!.x) continue;
      _durchsTor(s, dt: dt);
      final hinten = s.herde.schafeVon(s.herde.abgaben.single).last;
      // Die Figur bleibt gleich hinter dem Tor stehen.
      while (s.mover.cell != m.torOben) {
        _bildMitNebel(s, dt);
      }
      stelle(s, m.torOben!);
      while (!hinten.abgesprungen) {
        _bildMitNebel(s, dt);
      }
      expect(hinten.ort.x, isNot(m.torUnten!.x), reason: 'um die Ecke');
      final figur = Point(s.mover.x, s.mover.y);
      final o = hinten.ort, ecke = m.torUnten!;
      expect(
        ((figur.y - ecke.y) + (o.x - ecke.x).abs()) * 32,
        closeTo(47, 1),
        reason: 'entlang des Wegs',
      );
      final layout = WorldLayout(m);
      while (hinten.zustand != SchafZustand.imBett) {
        _bildMitNebel(s, dt);
      }
      expect(
        sprungOrt(layout, s, hinten).$1,
        layout.bettOrt! + const Offset(5, -7),
      );
      geprueft++;
    }
    expect(geprueft, greaterThan(3));
  });

  test('LA-08: Der Sprung ist ein Bogen von 6 px zum Liegeplatz im Bett', () {
    final s = _vorDemTor(2), layout = WorldLayout(s.plan.maze);
    _durchsTor(s);
    final schafe = s.herde.schafeVon(s.herde.abgaben.single);
    final hoch = [0.0, 0.0];
    for (var i = 0; i < 700; i++) {
      _bildMitNebel(s, 0.001);
      for (final (k, schaf) in schafe.indexed) {
        if (schaf.zustand != SchafZustand.wirdAbgegeben ||
            !schaf.abgesprungen) {
          continue;
        }
        final (o, links) = sprungOrt(layout, s, schaf);
        final von = layout.cellCenter(schaf.ort.x, schaf.ort.y);
        final nach =
            layout.bettOrt! + Offset(k == 0 ? -3 : 5, k == 0 ? -5 : -7);
        final gerade = von.dy - 5 + (nach.dy - von.dy + 5) * schaf.sprung;
        hoch[k] = max(hoch[k], gerade - o.dy);
        expect(links, nach.dx < von.dx - 8);
        final a = SchafAnsicht.von(schaf, 0, ruhig: false);
        expect((a.bild, a.zzz), (SchafBild.steht, null));
      }
    }
    for (final h in hoch) {
      expect(h, inInclusiveRange(5.5, 7));
    }
  });

  test('Umdrehen: im Tor-Feld und zurück ist eine Abgabe, davor nicht', () {
    final s = _vorDemTor(1), rufe = _Rufe(s);
    final hoch = richtung(s.plan.maze.torUnten!, s.plan.maze.torOben!);
    s.steer(hoch);
    while (s.mover.progress < 0.18) {
      _bildMitNebel(s, 0.008);
    }
    s.steer(hoch.opposite);
    _bildMitNebel(s, 0.03);
    expect(s.herde.kette, hasLength(1));
    stelle(s, s.plan.maze.torUnten!);
    s.steer(hoch);
    while (s.mover.progress < 0.5) {
      _bildMitNebel(s, 0.008);
    }
    expect(rufe.abgaben, 0);
    s.steer(hoch.opposite);
    while (s.mover.y - s.plan.maze.torUnten!.y > 0.25) {
      expect(rufe.abgaben, 0);
      _bildMitNebel(s, 0.008);
    }
    expect(rufe.abgaben, 1);
    expect(s.schaefchenAbgegeben, 1);
  });

  test('LA-08, LA-14: Im Bett bleiben sie bis zum Levelende, auch wenn die '
      'Figur mehrmals durchs Tor läuft und den Schlafplatz besucht', () {
    final s = _vorDemTor(2), rufe = _Rufe(s);
    final m = s.plan.maze;
    var wach = 0;
    s.onSchaefchenWach = (_) => wach++;
    _durchsTor(s);
    for (final ziel in [
      m.torOben!,
      m.torUnten!,
      s.plan.schaefchen[0],
      s.plan.schaefchen[1],
      m.torOben!,
      m.torUnten!,
    ]) {
      laufeZu(s, ziel);
    }
    expect(rufe.alle, (1, 2, 1));
    expect(wach, 0);
    expect(s.schaefchenAbgegeben, 2);
    expect(s.herde.kette, isEmpty);
    expect(s.herde.laufende, isEmpty);
    for (final k in s.herde.staende) {
      expect(k.zustand, SchafZustand.imBett);
      expect(schafAnsage(s, k), 'Schäfchen im Bett');
    }
  });

  test('LA-14: Zwei Abgaben kurz nacheinander: jede hat ihre eigene Uhr und '
      'ihren Lichtstoß, das zweite liegt hinten', () {
    final s = _vorDemTor(1, plan: plaene(7, 2).first), rufe = _Rufe(s);
    _durchsTor(s);
    // Das zweite wacht gleich danach auf.
    final m = s.plan.maze, zwei = s.herde.staende[1];
    final n = gang(m, zwei.platz).nachbar;
    stelle(s, n);
    s.steer(richtung(n, zwei.platz));
    while (s.herde.kette.isEmpty) {
      _bildMitNebel(s, 0.016);
    }
    expect(zwei.reihe, 0);
    stelle(s, m.torUnten!);
    s.steer(richtung(m.torUnten!, m.torOben!));
    final weg = <double>[];
    for (var i = 0; i < 200; i++) {
      final w = _bildMitNebel(s, 0.016);
      if (w != 0) weg.add(w);
      if (i == 20) {
        expect(s.herde.abgaben, hasLength(2));
        expect(s.herde.abgaben.first.ms, lessThan(900));
      }
    }
    expect(weg, [closeTo(0.5, 1e-6), closeTo(0.5, 1e-6)]);
    expect(rufe.alle, (2, 2, 2));
    expect([for (final k in s.herde.staende) k.bettPlatz], [0, 1]);
    expect(s.schaefchenAbgegeben, 2);
  });

  test('Rätsel und Pause mitten in der Abgabe halten die Uhr an, der Nebel '
      'weicht genau einmal', () {
    for (final halt in [0.05, 0.3, 0.6, 0.85]) {
      for (final raetsel in [true, false]) {
        final s = _vorDemTor(2), rufe = _Rufe(s);
        _durchsTor(s);
        while (s.herde.abgaben.single.ms < halt * 1000) {
          _bildMitNebel(s, 0.01);
        }
        final a = s.herde.abgaben.single, vorher = a.ms;
        final orte = [for (final k in s.herde.staende) (k.zustand, k.sprung)];
        if (raetsel) {
          s.activePuzzle = s.plan.crystals.last;
        } else {
          s.paused = true;
        }
        for (var i = 0; i < 200; i++) {
          s.fog.elapsed = 1.5 * s.fog.reihenzeit;
          s.update(0.01);
        }
        expect(a.ms, vorher);
        expect([for (final k in s.herde.staende) (k.zustand, k.sprung)], orte);
        expect(rufe.licht, 0);
        s.activePuzzle = null;
        s.paused = false;
        var weg = 0.0;
        for (var i = 0; i < 200; i++) {
          weg += _bildMitNebel(s, 0.01);
        }
        expect(weg, closeTo(1, 1e-6));
        expect(rufe.alle, (1, 2, 1));
      }
    }
  });

  group('LA-10 Tür', () {
    LevelSession anDieTuer(LevelSession s) {
      final m = s.plan.maze;
      s.solved.addAll(s.plan.crystals);
      final n = m.neighbor(
        m.exit,
        Direction.values.firstWhere((d) => m.isOpen(m.exit, d)),
      );
      stelle(s, n);
      s.steer(richtung(n, m.exit));
      while (s.status == LevelStatus.playing) {
        bild(s, 0.016);
      }
      expect(s.status, LevelStatus.won);
      return s;
    }

    test('LA-10: Folgende Schäfchen zählen an der Tür, ohne Lichtstoß', () {
      for (final n in [0, 1, 2]) {
        final s = _vorDemTor(n), rufe = _Rufe(s);
        anDieTuer(s);
        expect(s.schaefchenAbgegeben, n);
        expect(rufe.alle, (0, 0, 0));
        expect(s.herde.abgaben, isEmpty);
      }
    });

    test('LA-10: Tür vor Ablauf der 900 ms: Die Abgabe am Tor zählt trotzdem, '
        'jedes Schäfchen einmal', () {
      final s = _vorDemTor(1, plan: plaene(7, 2).first), rufe = _Rufe(s);
      _durchsTor(s);
      final zwei = s.herde.staende[1];
      final n = gang(s.plan.maze, zwei.platz).nachbar;
      stelle(s, n);
      s.steer(richtung(n, zwei.platz));
      while (s.herde.kette.isEmpty) {
        bild(s, 0.016);
      }
      anDieTuer(s);
      expect(s.herde.abgaben.single.ms, lessThan(900));
      expect(rufe.licht, 0);
      expect(s.schaefchenAbgegeben, 2);
    });
  });

  test('LA-15: „Animationen entfernen“: sofort im Bett, Töne und Lichtstoß zur '
      'selben Zeit, keine Bewegung', () {
    final s = _vorDemTor(2, ruhig: true), rufe = _Rufe(s);
    _durchsTor(s);
    final licht = BettLichtComponent(s, WorldLayout(s.plan.maze));
    var weg = 0.0;
    for (var t = 0; t < 2000; t += 10) {
      for (final k in s.herde.staende) {
        expect(k.zustand, SchafZustand.imBett);
        final a = SchafAnsicht.von(k, s.herde.schlafMs, ruhig: true);
        expect((a.bild, a.hub, a.links), (SchafBild.schlaeft1, 0, false));
      }
      expect(bettZzz(s, ruhig: true), (x: 21, y: -11, gross: false));
      expect(licht.stufe, 0);
      expect(
        rufe.sterne,
        t < 550
            ? 0
            : t < 700
            ? 1
            : 2,
        reason: '$t ms',
      );
      expect(rufe.licht, t < 900 ? 0 : 1, reason: '$t ms');
      weg += _bildMitNebel(s, 0.01);
    }
    expect(weg, closeTo(1, 1e-6));
    expect(s.schaefchenAbgegeben, 2);
  });

  test('Im Bett: Atmen, Zzz ab 700 ms, Lichtstoß 900 bis 1500 ms in zwei '
      'Stufen', () {
    final s = _vorDemTor(2);
    _durchsTor(s);
    final licht = BettLichtComponent(s, WorldLayout(s.plan.maze));
    final bilder = <SchafBild>{};
    for (var t = 0; t < 4000; t += 10) {
      final z = bettZzz(s, ruhig: false);
      expect(z == null, t < 700, reason: '$t ms');
      if (t == 700) expect(z, (x: 21, y: -11, gross: false));
      if (t == 1800) expect(z!.gross, isTrue);
      final soll = t < 900 || t >= 1500 ? 0 : (t < 1200 ? 2 : 1);
      expect(licht.stufe, soll, reason: '$t ms');
      final k = s.herde.staende.first;
      if (k.zustand == SchafZustand.imBett) {
        final a = SchafAnsicht.von(k, s.herde.schlafMs, ruhig: false);
        bilder.add(a.bild);
        expect(a.zzz, isNull, reason: 'ein Z je Bett');
      }
      _bildMitNebel(s, 0.01);
    }
    expect(bilder, {SchafBild.schlaeft1, SchafBild.schlaeft2});
  });

  testWidgets('Der Lichtring liegt um das Bett und lässt Schäfchen, Z und '
      'Tor-Laterne frei, links und rechts vom Tor', (tester) async {
    for (final rechts in [false, true]) {
      final plan = plaene(
        7,
        2,
      ).firstWhere((p) => WorldLayout(p.maze).bettRechts == rechts);
      final s = _vorDemTor(2, plan: plan), l = WorldLayout(plan.maze);
      _durchsTor(s);
      final bett = l.bettOrt!, licht = BettLichtComponent(s, l);
      final (_, tor) = l.torKachel!;
      final anzahl = <int, int>{};
      var beruehrt = 0;
      for (final ms in [1000, 1300]) {
        while (s.herde.abgaben.single.ms < ms) {
          _bildMitNebel(s, 0.01);
        }
        final rec = PictureRecorder();
        licht.render(Canvas(rec)..translate(40 - bett.dx, 40 - bett.dy));
        final img = rec.endRecording().toImageSync(100, 80);
        final d = (await tester.runAsync(img.toByteData))!;
        img.dispose();
        final hell = {
          for (var y = 0; y < 80; y++)
            for (var x = 0; x < 100; x++)
              if (d.getUint8((y * 100 + x) * 4 + 3) > 0) (x - 40, y - 40),
        };
        anzahl[ms] = hell.length;
        for (final (x, y) in hell) {
          final dx = x - 9, dy = y - 1;
          expect(dx * dx / 169 + dy * dy / 81, greaterThanOrEqualTo(1));
          expect(dx * dx / 400 + dy * dy / 256, lessThan(1));
        }
        // Laterne und 1 px rundum, gemessen an der Tor-Kachel.
        final links = l.tileX(tor) + (rechts ? 20 : -12) - bett.dx.toInt();
        for (var y = 0; y <= 6; y++) {
          for (var x = 0; x < 8; x++) {
            expect(hell, isNot(contains((links.toInt() + x, y))));
          }
        }
        final z = bettZzz(s, ruhig: false)!;
        for (var y = -1; y < 5; y++) {
          for (var x = -1; x < 4; x++) {
            expect(hell, isNot(contains((z.x + x, z.y + y))));
            final dx = z.x + x - 9, dy = z.y + y - 1;
            if (dx * dx / 400 + dy * dy / 256 < 1) beruehrt++;
          }
        }
        for (final k in s.herde.staende) {
          final rows = schafSprite(
            SchafAnsicht.von(k, s.herde.schlafMs, ruhig: false).bild,
          ).rows;
          final o = bettVersatz(s, k);
          for (final (y, zeile) in rows.indexed) {
            for (var x = 0; x < zeile.length; x++) {
              if (zeile[x] == '.') continue;
              final px = o.dx.toInt() + x;
              final py = o.dy.toInt() + 10 - rows.length + y;
              expect(hell, isNot(contains((px, py))));
            }
          }
        }
      }
      expect(beruehrt, greaterThan(5), reason: 'das Z ragt in den Ring');
      expect(anzahl[1000], greaterThan(150));
      expect(anzahl[1300]! / anzahl[1000]!, closeTo(0.55, 0.1));
    }
  });

  test('LA-09: Sterne: Hüpfer bei 550 und 700 ms, Flug ab 900, Zahl bei '
      '1400 ms', () {
    for (final ruhig in [false, true]) {
      final a = Abgabe(2), e = SternchenEffekte();
      e.startSchaefchen(a, const [Offset.zero, Offset(9, 0)], ruhig: ruhig);
      for (var t = 0; t <= 2000; t += 10) {
        final n = t >= (ruhig ? 900 : 1400) ? 2 : 0;
        expect(e.angezeigt, n, reason: '$t ms');
        final fliegt = !ruhig && t >= 900 && t < 1400;
        expect(e.aktiv.where((x) => x.fliegt), hasLength(fliegt ? 2 : 0));
        if (e.aktiv.length == 2) {
          expect([for (final x in e.aktiv) x.ms], [t - 550, t - 700]);
        }
        final hupft = !ruhig && t >= 1400 && t < 1600;
        expect(e.ankunftMs != null, hupft, reason: '$t ms');
        a.weiter(10);
        e.update(0.01);
      }
      expect(e.aktiv, isEmpty);
    }
  });

  test('Level endet vor dem Flug: Alle Sterne stehen im Zähler', () {
    for (final t in [0.0, 600.0, 1000.0, 1450.0]) {
      final a = Abgabe(2), e = SternchenEffekte();
      e.startSchaefchen(a, const [Offset.zero, Offset(9, 0)], ruhig: false);
      a.weiter(t);
      e
        ..update(t / 1000)
        ..beenden();
      expect(e.angezeigt, 2, reason: '$t ms');
      expect(e.aktiv, isEmpty);
    }
  });

  group('Bett', () {
    test(
      'Form und Farben wie in der Design-Spec, vorderer Rand ab Zeile 5',
      () {
        const form = [
          '..oooooooooooooo..',
          '.oaaaaaaaaaaaaaao.',
          'oaaccccccccccccaao',
          'oaccccccccccccccao',
          'oabccccccccccccbao',
          'oabbbbbbbbbbbbbbao',
          '.obbbbbbbbbbbbbbo.',
          '..oooooooooooooo..',
        ];
        for (final w in DreamWorld.values) {
          final rows = bettSprite(w).rows;
          expect(rows[0].length, bettBreite);
          for (var y = 0; y < 8; y++) {
            for (var x = 0; x < 18; x++) {
              final rippe =
                  w == DreamWorld.unterwasser &&
                  y == 1 &&
                  const [3, 7, 10, 14].contains(x);
              expect(rows[y][x], rippe ? 'b' : form[y][x], reason: '$w $x $y');
            }
          }
          expect(bettSprite(w, nurRand: true).rows, form.sublist(5));
        }
      },
    );

    test('Lage links, in der Mitte und rechts, in allen vier Welten: nie auf '
        'Boden oder Pfosten, immer im Raster der Design-Spec', () {
      final lagen = <(DreamWorld, String)>{};
      for (var level = 3; level <= 16; level++) {
        for (var seed = 1; seed <= 25; seed++) {
          final p = LevelPlan.generate(level: level, seed: seed);
          final l = WorldLayout(p.maze);
          final (r, c) = l.torKachel!;
          final lage = c == 1
              ? 'links'
              : c == l.cols - 2
              ? 'rechts'
              : 'mitte';
          lagen.add((DreamWorld.forLevel(level), lage));
          final o = l.bettOrt!, tor = Offset(l.tileX(c), l.tileY(r));
          expect(l.bettRechts, lage == 'links');
          expect(o - tor, Offset(lage == 'links' ? 31 : -33, 0));
          // Die Kachel unter dem Bett ist Wand und kein Pfosten.
          final kachel = (r, ((o.dx + 9 - l.tileX(0)) / 16).floor());
          expect(l.isFloor(kachel.$1, kachel.$2), isFalse);
          expect(l.pfosten, isNot(contains(kachel)));
          expect(kachel.$2, inInclusiveRange(1, l.cols - 2));
          for (final (y, zeile) in bettSprite(
            DreamWorld.wolkenwiese,
          ).rows.indexed) {
            for (var x = 0; x < zeile.length; x++) {
              if (zeile[x] == '.') continue;
              final px = o.dx + x, py = o.dy + y;
              final k = ((px - l.tileX(0)) / 16).floor();
              expect(l.isFloor(r, k), isFalse, reason: 'Boden');
              // Höchstens die eine überstehende Spalte ragt zum Pfosten.
              if (k != kachel.$2) expect(x == 0 || x == 17, isTrue);
              for (final (_, pc) in l.pfosten) {
                final laterne = Rect.fromLTWH(
                  l.tileX(pc) + 5,
                  l.tileY(r) + 1,
                  6,
                  5,
                );
                expect(laterne.contains(Offset(px + 0.5, py + 0.5)), isFalse);
              }
            }
          }
          for (final laterne in p.laternen) {
            expect(laterne.wandkachel, isNot(kachel));
          }
        }
      }
      expect(lagen, {
        for (final w in DreamWorld.values)
          for (final lage in ['links', 'mitte', 'rechts']) (w, lage),
      });
    });
  });
}
