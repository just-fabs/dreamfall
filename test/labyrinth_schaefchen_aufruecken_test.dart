import 'dart:math';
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
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle, zuendeAn;
import 'helpers/schaefchen.dart';

/// Die Kette am Nebel (UX-Spec 11.2, LA-78): Schäfchen rücken zur Figur auf.

/// Figur steht, zwei Schäfchen hängen senkrecht unter ihr, der Nebel ist
/// noch weit weg.
LevelSession _senkrecht({bool ruhig = false, int welche = 0}) {
  final (plan, unten) = [
    for (final p in plaene(7, 2).take(20))
      if (senkrechterGang(p) case final c?) (p, c),
  ][welche];
  final s = LevelSession(plan)..animationenAus = ruhig;
  haengeSenkrecht(s, unten);
  return s;
}

/// Zwei Schäfchen folgen, die Figur hat eben Kristall 1 erreicht, sein Rätsel
/// ist offen.
LevelSession _amKristall1(LevelPlan plan, {required bool ruhig}) {
  final s = LevelSession(plan)..animationenAus = ruhig;
  weckeAlle(s);
  for (var i = 0; i < 5000 && s.activePuzzle == null; i++) {
    wischeNach(s, plan.crystals.first);
    s.fog.elapsed = 0;
    s.update(0.016);
  }
  expect(s.activePuzzle, plan.crystals.first);
  expect(s.herde.kette, hasLength(2));
  return s;
}

/// Level und Seeds, in denen die Kette an Kristall 1 um eine Ecke hängt. In
/// Level 7 ist das selten.
const _eckSeeds = [
  (7, [31, 189, 385, 394]),
  (10, [20, 21, 30, 35]),
  (13, [11, 22, 25, 26]),
];

/// Das hintere Schäfchen steht tiefer als die Figur und um eine Ecke, dort
/// springt sein Ziel, wenn der Nebel kommt.
bool _umDieEcke(LevelSession s) {
  final k = s.herde.kette.last.ort;
  return k.y < s.mover.y - 0.9 && (k.x - s.mover.x).abs() * 32 > 6;
}

/// Abstände der Schäfchen zur stehenden Figur in px, gerade nach unten.
List<double> _tief(LevelSession s) => [
  for (final k in s.herde.kette) (s.mover.y - k.ort.y) * 32,
];

/// Freie px zwischen Nebelkante und Unterkante: Beide liegen 4 px unter dem
/// Punkt, mit dem gerechnet wird.
double _frei(LevelSession s, SchafStand k) => (k.ort.y - s.fog.edge) * 32;

/// Nebelkante [px] unter der Figurmitte.
void _nebelUnter(LevelSession s, double px) => nebelAuf(s, s.mover.y - px / 32);

/// Ein Schäfchen ist eben aufgewacht, da geht das Rätsel an einem Kristall
/// nebenan auf. `null`, wenn der Plan diese Lage nicht hergibt. [jeBild] läuft
/// nach jedem Bild ab dem Loslaufen.
LevelSession? _aufgewachtAmKristall(
  LevelPlan plan, {
  double dt = 0.016,
  void Function(LevelSession s)? jeBild,
}) {
  final m = plan.maze;
  for (final c in plan.schaefchen) {
    final n = gang(m, c).nachbar;
    for (final k in plan.crystals) {
      final weg = m.shortestPath(n, k);
      if (weg.length > 3) continue;
      final s = LevelSession(plan);
      if (!plan.imUnterenRaum(c)) loeseRaetsel1(s);
      stelle(s, n);
      s.steer(richtung(n, c));
      // Kurz hinein, sofort umdrehen und weiter zum Kristall.
      for (var i = 0; i < 100 && s.activePuzzle == null; i++) {
        s.fog.elapsed = 0;
        if (s.herde.kette.isNotEmpty) {
          final i = weg.indexOf(s.mover.cell);
          if (s.mover.moving == richtung(n, c)) {
            s.steer(richtung(c, n));
          } else if (i >= 0 && i + 1 < weg.length) {
            s.steer(richtung(weg[i], weg[i + 1]));
          }
        }
        s.update(dt);
        jeBild?.call(s);
      }
      if (s.activePuzzle == k &&
          s.herde.kette.isNotEmpty &&
          s.herde.kette.single.wachMs! < 650) {
        return s;
      }
    }
  }
  return null;
}

/// Level und Seeds, in denen das Schäfchen in dieser Lage früher im Nebel
/// stehen blieb.
const _aufwachSeeds = [
  (4, [3, 8, 139]),
  (7, [7, 30, 169]),
  (10, [28, 59, 193]),
];

void main() {
  test('Spur: größter Abstand, der noch hoch genug liegt', () {
    // Hinunter, zur Seite, hinauf.
    final v = SpurVerlauf(behalten: 20)
      ..weiter(const Point(0, 3))
      ..weiter(const Point(0, 0))
      ..weiter(const Point(2, 0))
      ..weiter(const Point(2, 4));
    expect(v.abstandAbHoehe(3, 0), 3);
    expect(v.abstandAbHoehe(3, 2), 2);
    expect(v.abstandAbHoehe(5, 0), 5);
    expect(v.abstandAbHoehe(5, 0.5), 3.5);
    expect(v.abstandAbHoehe(8, 1), 8, reason: 'hinter der Senke');
    expect(v.abstandAbHoehe(6.5, 1), 3);
    expect(v.abstandAbHoehe(8, 5), 0);
    expect(v.abstandAbHoehe(-1, 0), 0);
  });

  for (final ms in [16, 100]) {
    test('LA-78: Der Nebel steigt bis „eingeholt“: Die Schäfchen rücken Stück '
        'für Stück auf, keines ist allein verdeckt, bei $ms ms je Bild', () {
      for (final welche in [0, 1, 2]) {
        final s = _senkrecht(welche: welche);
        // Dasselbe Level ohne wache Schäfchen.
        final ohne = LevelSession(s.plan)..started = true;
        stelle(ohne, s.mover.cell);
        _nebelUnter(s, 53);
        ohne.fog.elapsed = s.fog.elapsed;

        var bilder = 0, beideZuSehen = 0, ganzDahinter = 0;
        while (s.status == LevelStatus.playing) {
          final alt = _tief(s);
          s.update(ms / 1000);
          ohne.update(ms / 1000);
          expect(s.status, ohne.status, reason: 'gleichzeitig eingeholt');
          expect(s.fog.elapsed, ohne.fog.elapsed);
          bilder++;

          final nebel = (s.mover.y - s.fog.edge) * 32;
          final t = _tief(s);
          expect(t[1], closeTo((nebel - 4).clamp(4, 47), 1e-6));
          expect(t[0], closeTo((nebel - 12).clamp(4, 31), 1e-6));
          for (final (i, k) in s.herde.kette.indexed) {
            expect((t[i] - alt[i]).abs(), lessThan(1), reason: 'kein Sprung');
            expect(k.aufgerueckt, t[i] < 31 + 16 * i - 1e-6);
            // Allein verdeckt hieße: nicht hinter der Figur und zu tief.
            if (t[i] > 4 + 1e-6) {
              expect(_frei(s, k), greaterThan(4 - 1e-6));
            }
            // Der Nebel schiebt langsam, da trippelt es nicht.
            final a = SchafAnsicht.von(k, s.herde.schlafMs, ruhig: false);
            expect(a.bild, isNot(SchafBild.tapst));
          }
          if (t[1] - t[0] > 8 - 1e-6) beideZuSehen++;
          if (t[0] == t[1]) ganzDahinter++;
        }
        expect(s.status, LevelStatus.caught);
        expect(bilder, greaterThan(100));
        // Beide sind zu sehen, bis der Nebel 16 px unter der Figurmitte steht.
        // Erst auf der letzten Viertelreihe liegen beide hinter der Figur.
        expect(beideZuSehen / bilder, closeTo(37 / 53, 0.02));
        expect(ganzDahinter / bilder, closeTo(8 / 53, 0.02));
      }
    });
  }

  test('LA-78: Auslöser sind höchstens 4 px, es dauert 300 ms, sanft raus', () {
    final s = _senkrecht();
    _nebelUnter(s, 51.5);
    s.update(0.001);
    expect(_tief(s), [31, 47], reason: '4,5 px frei');
    // Der Nebel ist auf einmal 16 px näher.
    _nebelUnter(s, 35);
    final verlauf = <int, double>{};
    for (var ms = 10; ms <= 300; ms += 10) {
      s.update(0.01);
      verlauf[ms] = _tief(s)[1];
    }
    // Der Nebel selbst steigt in der Zeit um weniger als 1 px.
    expect(verlauf[10], greaterThan(45));
    expect(verlauf[150], closeTo(31 + 16 / 4, 1));
    expect(verlauf[280], greaterThan(_frei(s, s.herde.kette[1]) + 26));
    expect(_frei(s, s.herde.kette[1]), closeTo(4, 1e-6));
    expect(_tief(s)[1] - _tief(s)[0], closeTo(8, 1e-6));
  });

  for (final ms in [16, 100]) {
    test('LA-78: Lichtstoß mitten im Aufrücken: kein Sprung, danach stimmen '
        '31 und 47 px, bei $ms ms je Bild', () {
      for (final nach in [0.05, 0.1, 0.2, 0.29, 0.5]) {
        final s = _senkrecht();
        _nebelUnter(s, 60);
        s.update(0.001);
        _nebelUnter(s, 12);
        var alt = _tief(s);
        void bilder(double sekunden) {
          for (var t = 0.0; t < sekunden - 1e-9; t += ms / 1000) {
            s.update(ms / 1000);
            final jetzt = _tief(s);
            for (final (i, x) in jetzt.indexed) {
              // Sanft raus: am Anfang doppelt so schnell wie im Mittel.
              expect((x - alt[i]).abs(), lessThan(2 * 43 * ms / 300 + 1));
            }
            alt = jetzt;
          }
        }

        bilder(nach);
        final mitten = _tief(s);
        expect(mitten[1], lessThan(47));
        s.fog.pushBack(30);
        expect(_frei(s, s.herde.kette[1]), greaterThan(4));
        bilder(0.1);
        expect(_tief(s)[1], greaterThan(mitten[1]));
        expect(_tief(s)[1], lessThan(47), reason: 'noch unterwegs');
        bilder(0.2 + ms / 1000);
        expect(_tief(s)[0], closeTo(31, 1e-6));
        expect(_tief(s)[1], closeTo(47, 1e-6));
        expect(s.herde.kette.any((k) => k.aufgerueckt), isFalse);
      }
    });
  }

  test('LA-78: „Animationen entfernen“: sofort am Zielplatz, hin und '
      'zurück', () {
    final s = _senkrecht(ruhig: true);
    for (final (px, soll) in [
      (60.0, [31.0, 47.0]),
      (30.0, [18.0, 26.0]),
      (9.0, [4.0, 5.0]),
      (40.0, [28.0, 36.0]),
      (60.0, [31.0, 47.0]),
    ]) {
      _nebelUnter(s, px);
      s.update(0.001);
      for (final (i, x) in _tief(s).indexed) {
        expect(x, closeTo(soll[i], 0.05), reason: 'Nebel bei $px px');
      }
    }
  });

  test('LA-78: Auf gleicher Höhe mit der Figur rückt keines auf', () {
    var geprueft = 0;
    for (final plan in plaene(7, 2).take(20)) {
      final m = plan.maze;
      for (var y = 1; y < m.torReihe!; y++) {
        final reihe = [for (var x = 0; x < 3; x++) Cell(x, y)];
        if (!m.isOpen(reihe[0], Direction.right) ||
            !m.isOpen(reihe[1], Direction.right)) {
          continue;
        }
        final s = LevelSession(plan);
        weckeAlle(s);
        laufeZu(s, reihe.first);
        laufeZu(s, reihe.last);
        stelle(s, reihe.last);
        if (s.herde.kette.any((k) => k.ort.y != y)) continue;
        nebelAuf(s, y - 0.3);
        while (s.status == LevelStatus.playing) {
          s.update(0.05);
          expect(s.herde.kette.any((k) => k.aufgerueckt), isFalse);
        }
        geprueft++;
      }
    }
    expect(geprueft, greaterThan(3));
  });

  test(
    'LA-78: Beim Laufen dicht über dem Nebel bleibt keines darin zurück',
    () {
      var knapp = 0, bilder = 0;
      for (final plan in plaene(7, 2).take(20)) {
        final layout = WorldLayout(plan.maze);
        for (var lauf = 0; lauf < 6; lauf++) {
          final s = LevelSession(plan);
          weckeAlle(s);
          laufeZu(s, plan.maze.start);
          final rng = Random(lauf);
          nebelAuf(s, -0.6);
          for (var i = 0; i < 2500; i++) {
            final m = s.mover;
            if (!m.isMoving) {
              s.steer(Direction.values[rng.nextInt(4)]);
            } else if (rng.nextInt(40) == 0) {
              s.steer(m.moving!.opposite);
            }
            final alt = [for (final k in s.herde.kette) k.ort];
            s.update(0.016);
            if (s.activePuzzle != null) {
              // Ohne Lichtstoß, damit der Nebel dicht bleibt.
              final stand = s.fog.elapsed;
              s.solvePuzzle();
              s.fog.elapsed = stand;
            }
            if (s.status != LevelStatus.playing) break;
            bilder++;
            for (final (n, k) in s.herde.kette.indexed) {
              final frei = _frei(s, k);
              final hinterFigur =
                  abstandPx(k.ort, Point(m.x, m.y)) < 8 || k.ort.y >= m.y;
              if (frei < 4) knapp++;
              expect(
                frei > -1 || hinterFigur,
                isTrue,
                reason: 'Seed ${plan.seed}, Lauf $lauf, Bild $i: $frei px',
              );
              expect(aufBoden(layout, k.ort), isTrue);
              expect(abstandPx(k.ort, alt[n]), lessThan(10));
            }
          }
        }
      }
      expect(bilder, greaterThan(5000));
      expect(knapp, greaterThan(50), reason: 'der Nebel war nahe');
    },
  );

  test('LA-78: Steigt der Nebel im Rätsel, weichen sie ihm ohne Laufbilder '
      'aus', () {
    final s = _senkrecht();
    _nebelUnter(s, 53);
    s.activePuzzle = s.plan.crystals.last;
    while ((s.mover.y - s.fog.edge) * 32 > 25) {
      s.update(0.1);
      expect(_frei(s, s.herde.kette[1]), greaterThan(4 - 1e-6));
      for (final k in s.herde.kette) {
        expect(k.laeuft, isFalse);
      }
    }
    expect(_tief(s)[1], lessThan(22));
  });

  for (final (ms, ruhig) in [(16, false), (100, false), (16, true)]) {
    test('LA-78: Im Rätsel an Kristall 1 rückt die Kette auch um eine Ecke '
        'auf: nach höchstens 300 ms sind wieder 4 px frei, $ms ms je Bild'
        '${ruhig ? ', „Animationen entfernen“' : ''}', () {
      for (final (level, seeds) in _eckSeeds) {
        for (final seed in seeds) {
          final plan = LevelPlan.generate(level: level, seed: seed);
          expect(freieSchafe(plan, 2), isTrue, reason: 'Vorbedingung');
          final s = _amKristall1(plan, ruhig: ruhig);
          expect(_umDieEcke(s), isTrue, reason: 'Vorbedingung');
          var spruenge = 0;
          final layout = WorldLayout(plan.maze);
          final wo = 'Level $level, Seed ${plan.seed}';
          nebelAuf(s, s.mover.y - 2);
          final gang = [for (final k in s.herde.kette) k.gangMs];
          final schlaf = s.herde.schlafMs;
          final knapp = [0, 0];
          for (var i = 0; i < 20000; i++) {
            final alt = [for (final k in s.herde.kette) k.ort];
            s.update(ms / 1000);
            if (s.status != LevelStatus.playing) break;
            // Der kleinste Abstand zur Figur sind 4 px.
            final vorn = s.herde.verlauf.hinter(Schafherde.figurLuecke)!;
            final platz = (vorn.y - s.fog.edge) * 32 > 4 - 1e-6;
            for (final (n, k) in s.herde.kette.indexed) {
              final frei = !platz || _frei(s, k) > 4 - 1e-6;
              knapp[n] = frei ? 0 : knapp[n] + ms;
              if (!frei || abstandPx(k.ort, alt[n]) > 2) spruenge++;
              expect(
                knapp[n],
                lessThanOrEqualTo(ruhig ? 0 : 300),
                reason: '$wo, Schäfchen $n, Bild $i: ${_frei(s, k)} px',
              );
              expect(aufBoden(layout, k.ort), isTrue, reason: wo);
              // Es gleitet, Beine, Atem und Schwänzchen stehen.
              expect((k.laeuft, k.gangMs), (false, gang[n]), reason: wo);
            }
            expect(s.herde.schlafMs, schlaf);
          }
          expect(s.status, LevelStatus.caught, reason: wo);
          expect(spruenge, greaterThan(0), reason: '$wo: um die Ecke');
        }
      }
    });
  }

  test('LA-78: Pause mitten im Aufrücken im Rätsel: Nichts bewegt sich, '
      'danach geht es weiter', () {
    final s = _senkrecht();
    _nebelUnter(s, 60);
    s.activePuzzle = s.plan.crystals.first;
    s.update(0.016);
    _nebelUnter(s, 30);
    s.update(0.1);
    final mitten = _tief(s);
    expect(mitten[1], inExclusiveRange(27, 46), reason: 'noch unterwegs');
    s.paused = true;
    for (var i = 0; i < 50; i++) {
      s.update(0.016);
    }
    expect(_tief(s), mitten);
    s.paused = false;
    s
      ..update(0.1)
      ..update(0.1);
    expect(_frei(s, s.herde.kette[1]), closeTo(4, 1e-6));
  });

  for (final ms in [16, 100]) {
    test('LA-78: Geht das Rätsel auf, während es aufwacht, reiht es sich noch '
        'ein und weicht dem Nebel, bei $ms ms je Bild', () {
      for (final (level, seeds) in _aufwachSeeds) {
        for (final seed in seeds) {
          // 0,3 Reihen Luft, und so knapp, dass es gleich ausweichen muss.
          for (final luft in [0.3, 0.1]) {
            final s = _aufgewachtAmKristall(
              LevelPlan.generate(level: level, seed: seed),
            )!;
            final wo = 'Level $level, Seed $seed, Luft $luft';
            final k = s.herde.kette.single;
            nebelAuf(s, min(k.ort.y, s.mover.y) - luft);
            // Fertig nach 650 ms, aufgerückt nach weiteren 300 ms, je 1 Bild
            // Spielraum.
            final frist = 650 + ms + 300 + ms;
            var seitWecken = k.wachMs!;
            final gangMs = k.gangMs, schlaf = s.herde.schlafMs;
            for (var i = 0; i < 20000; i++) {
              s.update(ms / 1000);
              if (s.status != LevelStatus.playing) break;
              seitWecken += ms;
              expect((k.laeuft, k.gangMs), (false, gangMs), reason: wo);
              expect(s.herde.schlafMs, schlaf, reason: wo);
              if (seitWecken < frist) continue;
              // Der kleinste Abstand zur Figur sind 4 px.
              final vorn = s.herde.verlauf.hinter(Schafherde.figurLuecke)!;
              if ((vorn.y - s.fog.edge) * 32 <= 4 - 1e-6) continue;
              final frei = _frei(s, k);
              expect(
                frei,
                greaterThan(4 - 1e-6),
                reason: '$wo, $seitWecken ms nach dem Wecken: $frei px',
              );
            }
            expect(s.status, LevelStatus.caught, reason: wo);
            expect(k.zustand, SchafZustand.folgt, reason: wo);
          }
        }
      }
    });
  }

  for (final ms in [16, 50]) {
    test('Die Wach-Uhr zählt jedes Bild genau einmal, auch das, in dem das '
        'Rätsel aufgeht, bei $ms ms je Bild', () {
      var geprueft = 0;
      for (final (level, seeds) in _aufwachSeeds) {
        for (final seed in seeds) {
          double? vorher;
          void pruefe(LevelSession s) {
            final jetzt = s.herde.staende
                .firstWhere(
                  (k) => k.wachMs != null,
                  orElse: () => s.herde.staende.first,
                )
                .wachMs;
            final alt = vorher;
            vorher = jetzt;
            if (jetzt == null) return;
            // Im Bild des Weckens steht sie auf 0.
            expect(jetzt, closeTo(alt == null ? 0 : alt + ms, 1e-6));
          }

          final s = _aufgewachtAmKristall(
            LevelPlan.generate(level: level, seed: seed),
            dt: ms / 1000,
            jeBild: pruefe,
          );
          if (s == null) continue;
          for (var i = 0; i < 20; i++) {
            s.update(ms / 1000);
            pruefe(s);
          }
          geprueft++;
        }
      }
      expect(geprueft, greaterThan(3));
    });
  }

  test('Pause im Rätsel hält auch das Aufwachen an, danach geht es weiter', () {
    final s = _aufgewachtAmKristall(LevelPlan.generate(level: 7, seed: 169))!;
    final k = s.herde.kette.single;
    s.update(0.016);
    final (wach, ort) = (k.wachMs!, k.ort);
    expect(wach, lessThan(650));
    s.paused = true;
    for (var i = 0; i < 100; i++) {
      s.update(0.016);
    }
    expect((k.wachMs, k.ort), (wach, ort));
    s.paused = false;
    s.update(0.016);
    expect(k.wachMs, closeTo(wach + 16, 1e-6));
  });

  test('LA-34: An einer Laterne zählt für die Schäfchen die Haltelinie, nicht '
      'der Stau', () {
    // Ein Schäfchen liegt höher als die Laterne, ist also noch zu wecken.
    final plan = plaene(7, 2).firstWhere(
      (p) =>
          p.laternen.isNotEmpty &&
          p.schaefchen.any((c) => c.y > p.laternen.first.kreuzung.y),
    );
    final s = LevelSession(plan);
    final l = s.laternen.first;
    s.started = true;
    zuendeAn(s, l);
    final k = l.laterne.kreuzung;
    nebelAuf(s, k.y - 0.626);
    while (!l.haeltNebel) {
      s.update(0.016);
    }
    final kante = s.fog.edge;
    expect(kante, closeTo(k.y - 0.625, 1e-9));
    final platz = plan.schaefchen.firstWhere((c) => c.y > k.y);
    final herde = Schafherde(plan.maze, [platz], s.fog);
    // Weckt es in seinem Gang, dann führt die Spur senkrecht über die Linie.
    final n = gang(plan.maze, platz).nachbar;
    herde
      ..figurBei(Point(n.x.toDouble(), n.y.toDouble()), ruhig: true)
      ..figurBei(Point((n.x + platz.x) / 2, (n.y + platz.y) / 2), ruhig: true)
      ..figurBei(Point(k.x.toDouble(), kante), ruhig: true)
      ..figurBei(Point(k.x.toDouble(), kante + 34 / 32), ruhig: true)
      ..aufstellen(16, warten: false, ruhig: true);
    // Ohne Nebel stünde es 3 px über der Linie, jetzt sind es 4 px. Der Stau
    // reicht bis 8 px darüber und ändert daran nichts.
    expect((herde.kette.single.ort.y - kante) * 32, closeTo(4, 1e-6));
  });

  testWidgets('LA-78: Zeichenfolge: aufgerückte Schäfchen vor dem Begleiter, '
      'ohne Nebel dahinter', (tester) async {
    final s = _senkrecht();
    final layout = WorldLayout(s.plan.maze);
    const welt = DreamWorld.spielzimmer;
    final figur = PlayerComponent(s, layout, starBuddyA, welt)..update(0);
    final kette = KetteComponent(s, layout, figur, starBuddyB, welt);
    expect(figur.priority, greaterThan(kette.priority));
    final ox = 80 - figur.position.x.round();
    final oy = 80 - figur.position.y.round();
    var ueberBegleiter = 0;
    await tester.runAsync(() async {
      for (var nebel = 52.0; nebel > 8; nebel--) {
        _nebelUnter(s, nebel);
        s.update(0.3);
        kette.update(0.3);
        final rec = PictureRecorder();
        kette.render(Canvas(rec)..translate(ox.toDouble(), oy.toDouble()));
        final img = rec.endRecording().toImageSync(160, 160);
        final d = (await img.toByteData())!;
        img.dispose();
        final b = kette.begleiterOrt;
        // Schäfchen 1 liegt vor Schäfchen 2.
        final belegt = <(int, int)>{};
        for (final k in s.herde.kette.where((k) => k.aufgerueckt)) {
          final a = SchafAnsicht.von(k, 0, ruhig: false);
          final PixelSprite sp = schafSprite(a.bild);
          final m = schafOrt(layout, k);
          for (final (r, zeile) in sp.rows.indexed) {
            for (var c = 0; c < zeile.length; c++) {
              final f = sp.pal[zeile[c]];
              if (f == null) continue;
              final x = m.dx.round() - 8 + (a.links ? sp.width - 1 - c : c);
              final y = m.dy.round() + 5 - sp.height - a.hub + r;
              if (!belegt.add((x, y))) continue;
              if ((x - b.dx).abs() < 6 && (y - b.dy).abs() < 6) {
                ueberBegleiter++;
              }
              final v = d.getUint32(((y + oy) * 160 + x + ox) * 4);
              expect(((v & 0xFF) << 24) | (v >> 8), f.toARGB32());
            }
          }
        }
      }
    });
    expect(ueberBegleiter, greaterThan(300));
  });
}
