import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/versteck_stand.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/versteck.dart';
import 'package:dreamfall/game/versteck_fund.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/schaefchen.dart';
import 'helpers/versteck.dart';
import 'helpers/versteck_fund.dart';

/// Grummel finden (UX-Spec 11.4, Design-Spec 1.7 und 1.9), ohne das ganze
/// Spiel.

const _alleLevel = [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];

/// Je Tiefe und Richtung ein Plan, einmal gesucht.
final _alle = fundPlaene(_alleLevel);

/// Die Figur ist nie näher als ein Feld an Grummels Zellmitte.
void _haeltAbstand(LevelSession s, String wo) {
  final v = s.plan.versteck!;
  final weg = (s.mover.x - v.x).abs() + (s.mover.y - v.y).abs();
  expect(weg, greaterThanOrEqualTo(1 - 1e-9), reason: wo);
}

/// Grummel, wie ihn das Spiel zeichnet: Nebelkante, Versteck, Fund, Figur.
class _Buehne {
  _Buehne(this.s, {Map<ItemSlot, String> items = const {}})
    : layout = WorldLayout(s.plan.maze) {
    final st = stufeFuerLevel(s.plan.level);
    nebel = FogComponent(
      s,
      layout,
      () => Rect.fromLTWH(0, 0, layout.width, layout.height),
      stufe: st,
    )..update(0);
    versteck = [
      for (final oben in [false, true])
        VersteckComponent(s, layout, stufe: st, oben: oben),
    ];
    fund = VersteckFundComponent(
      s,
      layout,
      stufe: st,
      items: items,
      phaseAn: nebel.phaseAn,
    );
    figur = PlayerComponent(
      s,
      layout,
      kidSprite(Figur.junge, Haarfarbe.braun),
      DreamWorld.forLevel(s.plan.level),
    )..update(0);
  }

  final LevelSession s;
  final WorldLayout layout;
  late final FogComponent nebel;
  late final List<VersteckComponent> versteck;
  late final VersteckFundComponent fund;
  late final PlayerComponent figur;

  void weiter(double dt) {
    nebel.update(dt);
    figur.update(dt);
  }

  Offset get mitte {
    final v = s.plan.versteck!;
    return layout.cellCenter(v.x + 0.0, v.y + 0.0);
  }

  Rect get umVersteck =>
      Rect.fromCenter(center: mitte, width: 104, height: 104);

  Future<Pixel> amVersteck() => Pixel.von(umVersteck, (c) {
    for (final v in versteck) {
      v.render(c);
    }
    fund.render(c);
  });

  Future<Pixel> dieFigur() => Pixel.von(umVersteck, figur.render);

  Future<Pixel> anDerKante() => Pixel.von(
    Rect.fromLTWH(0, nebel.fogTop.floorToDouble() - 40, layout.width, 80),
    nebel.render,
  );
}

int _oben(Pixel p, Color f) =>
    p.mit(f).map((o) => o.$2).reduce((a, b) => a < b ? a : b);

/// So weit reicht der Körper mit Radius [r] über Grummels Mitte.
Future<int> _kopfHoehe(int r) async {
  final p = await Pixel.von(const Rect.fromLTWH(-30, -30, 60, 60), (c) {
    final g = Px(c);
    drawGrummelStufe(g, 0, 0, r, 2, 1);
    g.flush();
  });
  return -_oben(p, grummelKoerper);
}

void main() {
  setUp(() => animationenAusOverride = false);
  tearDown(() => animationenAusOverride = null);

  group('LA-55, W3: Die Figur bleibt vor Grummel stehen', () {
    test('Tiefe 1, 2 und 3, aus jeder Richtung: Er ist gefunden, sobald die '
        'Figurmitte die Zelle davor erreicht', () {
      final plaene = _alle;
      expect({for (final k in plaene.keys) k.$1}, {1, 2, 3});
      expect(
        {for (final k in plaene.keys) k.$2},
        {Direction.left, Direction.right, Direction.down},
      );
      for (final MapEntry(:key, value: p) in plaene.entries) {
        for (final dt in [0.016, 0.033, 0.1]) {
          final wo = '$key, dt $dt';
          final s = versteckt(p);
          var gekichert = 0;
          s.onGrummelGefunden = () => gekichert++;
          final von = anlauf(s), ziel = davor(p);
          s.steer(richtung(von, ziel));
          if (key.$1 == 1) s.steer(zuGrummel(p));
          solange(() => !s.versteck.gefunden, () {
            expect(s.mover.cell, von, reason: wo);
            expect(gekichert, 0);
            bild(s, dt);
            _haeltAbstand(s, wo);
          });
          expect((s.mover.cell, s.mover.isMoving), (ziel, false), reason: wo);
          expect((gekichert, s.versteck.fundMs), (1, 0));
          // Er bleibt stehen, auch wenn das Kind weiter zu ihm wischt.
          solange(() => s.versteck.fundLaeuft, () {
            s.steer(zuGrummel(p));
            bild(s, dt);
            _haeltAbstand(s, wo);
            expect(s.mover.cell, ziel);
          });
          expect(gekichert, 1);
          // Danach ist die Zelle frei.
          s.steer(zuGrummel(p));
          for (var i = 0; i < 40; i++) {
            bild(s, dt);
          }
          expect(s.mover.cell, p.versteck, reason: wo);
        }
      }
    });

    test('Tiefe 1: Vorbeilaufen und Stehen genügen nicht, erst der Wisch zu '
        'ihm', () {
      var n = 0;
      for (final MapEntry(:key, value: p) in _alle.entries) {
        if (key.$1 != 1) continue;
        n++;
        final s = versteckt(p);
        final von = anlauf(s), ziel = davor(p);
        s.steer(richtung(von, ziel));
        for (var i = 0; i < 60; i++) {
          bild(s, 0.016);
        }
        expect((s.mover.cell, s.mover.isMoving), (ziel, false), reason: '$key');
        expect(s.versteck.gefunden, isFalse);
        s.steer(zuGrummel(p));
        expect(s.versteck.gefunden, isTrue);
        expect(s.mover.isMoving, isFalse);
      }
      expect(n, greaterThanOrEqualTo(2));
    });

    test('Tiefe 1: Läuft sie schon geradeaus auf ihn zu, zählt ein weiterer '
        'Wisch in seine Richtung, der erste nicht', () {
      var n = 0;
      for (final level in [4, 7, 10, 13, 16]) {
        for (final p in plaeneMitVersteck(level)) {
          final ziel = davor(p), zu = zuGrummel(p);
          if (tiefe(p) != 1 || !p.maze.isOpen(ziel, zu.opposite)) continue;
          final von = p.maze.neighbor(ziel, zu.opposite);
          if (p.crystals.contains(von)) continue;
          n++;
          for (final nochmal in [false, true]) {
            final s = versteckt(p);
            stelle(s, von);
            s.steer(zu);
            bild(s, 0.016);
            if (nochmal) s.steer(zu);
            for (var i = 0; i < 60; i++) {
              bild(s, 0.016);
            }
            expect(s.mover.cell, ziel);
            expect(s.versteck.gefunden, nochmal);
          }
        }
      }
      expect(n, greaterThan(3));
    });

    test('Tiefe 1: Der Abzweig verhält sich wie vorher, mit jedem '
        'vorgemerkten Wisch', () {
      var faelle = 0, drei = 0;
      for (final level in [4, 7, 10, 13, 16]) {
        for (final p in plaeneMitVersteck(level, seeds: 40)) {
          if (tiefe(p) != 1) continue;
          final m = p.maze, ziel = davor(p);
          if (ausgaenge(m, ziel).length == 3) drei++;
          for (final her in ausgaenge(m, ziel)) {
            final von = m.neighbor(ziel, her);
            if (von == p.versteck || p.crystals.contains(von)) continue;
            for (final wisch in [null, ...Direction.values]) {
              if (wisch == zuGrummel(p)) continue;
              // Einmal mit Grummel, einmal ist er schon wieder fort.
              final mit = versteckt(p), ohne = versteckt(p)..versteck.beende();
              for (final s in [mit, ohne]) {
                stelle(s, von);
                s.steer(her.opposite);
                if (!s.mover.isMoving) continue;
                bild(s, 0.016);
                if (wisch != null) s.steer(wisch);
              }
              for (var i = 0; i < 60; i++) {
                expect(
                  (mit.mover.x, mit.mover.y, mit.mover.moving),
                  (ohne.mover.x, ohne.mover.y, ohne.mover.moving),
                  reason: 'Level $level, Seed ${p.seed}, $her, $wisch, Bild $i',
                );
                bild(mit, 0.016);
                bild(ohne, 0.016);
              }
              expect(mit.versteck.gefunden, isFalse);
              faelle++;
            }
          }
        }
      }
      expect(drei, greaterThan(5));
      expect(faelle, greaterThan(100));
    });

    test('Abzweig gleich über dem Tor: auch bei großen Schritten und noch '
        'beim Abtauchen', () {
      var n = 0;
      for (final level in _alleLevel) {
        for (final p in plaeneMitVersteck(level, seeds: 90)) {
          if (davor(p) != p.maze.torOben) continue;
          n++;
          for (final dt in [0.016, 0.05, 0.07, 0.1]) {
            // Jeder Versatz: Das Bild kann überall im Tor enden.
            for (var vor = 0.0; vor < 0.1; vor += 0.02) {
              final s = LevelSession(p)..grummelImBild = () => true;
              kommVorsTor(s, anzahl: 0);
              insTor(s);
              bild(s, vor);
              s.steer(zuGrummel(p));
              for (var i = 0; i < 30 && !s.versteck.gefunden; i++) {
                bild(s, dt);
                _haeltAbstand(s, 'Seed ${p.seed}, dt $dt, $vor');
              }
              expect(s.versteck.gefunden, isTrue);
              expect(s.versteck.tauchtAb, isFalse);
              expect(s.mover.cell, davor(p));
            }
          }
          if (n >= 6) return;
        }
      }
      fail('nur $n Pläne');
    });

    test(
      'Die Figur überdeckt Grummel, Licht und Wölkchen in keinem Bild',
      () async {
        final plaene = {
          for (final level in [4, 7, 13])
            for (final MapEntry(:key, :value) in fundPlaene([level]).entries)
              (level, key): value,
        };
        expect({for (final k in plaene.keys) k.$2.$1}, {1, 2, 3});
        for (final MapEntry(:key, value: p) in plaene.entries) {
          final s = versteckt(p);
          final b = _Buehne(s);
          var bilder = 0;
          Future<void> pruefe() async {
            final g = await b.amVersteck(), f = await b.dieFigur();
            for (final (x, y) in f.orte) {
              if (f.farbe(x, y) == null) continue;
              expect(
                g.farbe(x, y),
                isNull,
                reason: '$key ${s.versteck.fundMs}',
              );
            }
            expect(g.orte.any((o) => g.farbe(o.$1, o.$2) != null), isTrue);
            bilder++;
          }

          final von = anlauf(s);
          s
            ..steer(richtung(von, davor(p)))
            ..steer(zuGrummel(p));
          bool laeuft() => !s.versteck.gefunden || s.versteck.fundLaeuft;
          for (var i = 0; i < hoechstBilder && laeuft(); i++) {
            await pruefe();
            bild(s, 0.05);
            b.weiter(0.05);
          }
          expect(laeuft(), isFalse, reason: '$key: kein Ende');
          expect(bilder, greaterThan(35));
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test('Auch mit jedem Item, das er trägt, bleibt die Figur frei', () async {
      final zuNah = <String>{};
      for (final level in [4, 7, 13, 15]) {
        for (final MapEntry(:key, value: p) in fundPlaene([level]).entries) {
          final s = versteckt(p);
          finde(s);
          final alle = [
            for (final slot in ItemSlot.values) ...itemsImSlot(slot),
          ];
          for (final i in alle) {
            final b = _Buehne(s, items: {i.slot: i.id});
            final f = await b.dieFigur();
            for (final ms in [275.0, 600.0]) {
              s.versteck.weiter(ms - s.versteck.fundMs);
              final g = await b.amVersteck();
              if (f.orte.any(
                (o) =>
                    f.farbe(o.$1, o.$2) != null && g.farbe(o.$1, o.$2) != null,
              )) {
                zuNah.add('Level $level, $key, ${i.id}');
              }
            }
          }
        }
      }
      expect(zuNah, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('Rätsel 2 und Tür sind trotz Sperre erreichbar, 16 Level × 100 '
        'Seeds', () {
      var mitVersteck = 0;
      for (var level = 1; level <= 16; level++) {
        for (var seed = 1; seed <= 100; seed++) {
          final p = LevelPlan.generate(level: level, seed: seed);
          final s = LevelSession(p);
          if (p.maze.torOben != null) {
            loeseRaetsel1(s);
            solange(() => !s.torOffen, () => s.update(0.1));
            stelle(s, p.maze.torUnten!);
            insTor(s);
          } else {
            laufeZu(s, p.crystals.first, dt: 0.05);
          }
          if (p.versteck != null) {
            mitVersteck++;
            solange(() => !s.versteck.aktiv, () => bild(s, 0.05));
          }
          for (final ziel in [p.crystals.last, p.maze.exit]) {
            if (ziel == p.crystals.last && p.versteck != null) {
              // Bis zum Rätsel sitzt er da, danach ist die Zelle frei.
              expect(s.versteck.aktiv, isTrue);
              expect(
                p.maze.shortestPath(s.mover.cell, ziel),
                isNot(contains(p.versteck)),
              );
            }
            laufeZu(s, ziel, dt: 0.05);
            expect(s.mover.cell, ziel, reason: 'Level $level, Seed $seed');
          }
          expect(s.status, LevelStatus.won);
          expect(s.versteck.aktiv, isFalse);
        }
      }
      expect(mitVersteck, greaterThan(800));
    });
  });

  group('LA-55, LA-44: Ablauf', () {
    test('500 ms Licht, 1700 ms zurück an der Kante; der Nebel weicht genau '
        'einmal um ½ Reihe', () {
      for (final dt in [0.016, 0.033, 0.1]) {
        final s = versteckt(plaeneMitVersteck(4).first);
        final licht = <double>[];
        s.onVersteckLicht = () => licht.add(s.versteck.fundMs);
        finde(s);
        nebelAuf(s, 2);
        var uhr = 0.0, gewichen = 0;
        solange(() => s.versteck.fundLaeuft, () {
          expect(s.versteck.wegVonDerKante, isTrue);
          final vorher = s.fog.edge;
          s.update(dt);
          uhr += dt * 1000;
          final schub = vorher + dt / s.fog.reihenzeit - s.fog.edge;
          if (schub.abs() > 1e-6) {
            gewichen++;
            expect(schub, closeTo(0.5, 1e-6));
            expect(uhr, inInclusiveRange(500 - 1e-6, 500 + dt * 1000));
          }
        });
        expect(uhr, inInclusiveRange(1700 - 1e-6, 1700 + dt * 1000));
        expect(gewichen, 1);
        expect(licht, hasLength(1));
        expect(licht.single, inInclusiveRange(500 - 1e-6, 500 + dt * 1000));
        for (var i = 0; i < 100; i++) {
          final vorher = s.fog.edge;
          s.update(0.016);
          expect(s.fog.edge, greaterThan(vorher), reason: 'nur einmal');
        }
      }
    });

    test('Zeitplan der Bilder (Design-Spec 1.9)', () {
      FundAnsicht bei(double ms, [int kleiner = 1]) =>
          FundAnsicht.bei(ms, kleiner: kleiner, ruhig: false);
      expect(bei(0).hub, 0);
      expect((bei(199).hub, bei(199).lacht), (2, false));
      expect(
        [
          for (final ms in [200.0, 275.0, 349.0]) bei(ms).hub,
        ],
        [2, 4, 2],
      );
      expect(
        [
          for (final ms in [350.0, 425.0, 499.0]) bei(ms).hub,
        ],
        [2, 4, 2],
      );
      for (var ms = 0.0; ms < 1700; ms += 10) {
        final a = bei(ms);
        expect(a.lacht, ms >= 200 && ms < 500);
        expect(a.hub, inInclusiveRange(0, 4));
        expect(a.funkelt, ms >= 500 && ms < 1100);
        expect(a.licht, ms < 500 || ms >= 1100 ? 0 : (ms < 800 ? 2 : 1));
        expect(a.wolke == null, ms < 1100);
      }
      expect(
        [bei(799).schritte, bei(800).schritte, bei(1099).schritte],
        [
          0, 1, 1, //
        ],
      );
      expect([bei(500, 2).schritte, bei(1099, 2).schritte], [0, 2]);
      expect(bei(1099, 0).schritte, 0);
      expect(
        [
          for (final ms in [1100.0, 1149.0, 1150.0, 1699.0]) bei(ms).wolke,
        ],
        [0, 0, 1, 11],
      );
      expect(
        [
          for (final ms in [1299.0, 1300.0, 1499.0, 1500.0]) bei(ms).dichte,
        ],
        [16, 8, 8, 4],
      );
    });

    test('Er kommt ganz hervor: Bauch und Saum vor der Wand, Lach-Augen beim '
        'Hüpfen, dann ein Wölkchen', () async {
      final s = versteckt(plaeneMitVersteck(4).first);
      final b = _Buehne(s);
      final unten = unterkante(b.layout, s.plan.versteck!);
      finde(s);
      final iris = hex('#ffd25e'), weiss = hex('#fbf7ee');
      Future<Pixel> bei(double ms) async {
        s.versteck.weiter(ms - s.versteck.fundMs);
        return b.amVersteck();
      }

      final start = await bei(0), ganz = await bei(200);
      expect(_oben(ganz, grummelKoerper), _oben(start, grummelKoerper) - 2);
      expect(
        ganz.orte
            .where((o) => ganz.farbe(o.$1, o.$2) != null)
            .every((o) => o.$2 < unten),
        isTrue,
        reason: 'steht ganz über der unteren Wand',
      );
      expect(start.mit(iris), isNotEmpty);
      final lacht = await bei(350);
      expect(lacht.mit(iris), isEmpty);
      expect(lacht.mit(weiss), isEmpty);
      final hell = await bei(700), halb = await bei(900);
      expect(hell.mit(weiss), isNotEmpty, reason: 'wieder Kulleraugen');
      expect(
        hell.mit(hex('#fff6c2')).length,
        greaterThan(halb.mit(hex('#fff6c2')).length),
      );
      expect(halb.mit(hex('#fff6c2')), isNotEmpty);

      final wolke = await bei(1100);
      expect(wolke.mit(grummelKoerper), isEmpty);
      final umriss = hex(nebelUmrissHex);
      final n = [
        for (final ms in [1100.0, 1290.0, 1400.0, 1600.0])
          (await bei(ms)).mit(umriss).length,
      ];
      expect(n[0], n[1]);
      expect(n[2], inExclusiveRange(n[3], n[1]));
      expect(n[3], greaterThan(0));
      final tief = await bei(1690);
      expect(_oben(tief, umriss) - _oben(wolke, umriss), closeTo(11, 1));
      final phase = b.nebel.phaseAn(b.mitte.dx.round(), b.mitte.dy.round());
      expect(wolke.mit(phase.kante), isNotEmpty);
      expect(wolke.mit(hex('#2b2420')), hasLength(2), reason: 'zwei Augen');
      await bei(1700);
      expect(s.versteck.aktiv, isFalse);
      final leer = await b.amVersteck();
      expect(leer.orte.every((o) => leer.farbe(o.$1, o.$2) == null), isTrue);
    });
  });

  group('LA-46: Größe nach dem Finden', () {
    test('Radius je Level nach der Tabelle, nie unter 6; auch nach Rätsel 2 '
        'und am Ausgang', () {
      for (final (level, vorher, nachher) in [
        (4, 9, 8), (5, 9, 7), (6, 9, 7), (7, 8, 7), (8, 8, 7), (9, 8, 7), //
        (10, 8, 7), (11, 7, 6), (12, 7, 6), (13, 7, 6), (14, 7, 6), //
        (15, 6, 6), (16, 6, 6),
      ]) {
        final stufe = stufeFuerLevel(level);
        final s = versteckt(plaeneMitVersteck(level).first);
        int r() => spriteRadius(s.grummelGroesse(stufe));
        expect(r(), vorher, reason: 'Level $level');
        finde(s);
        expect(r(), vorher);
        solange(() => s.versteck.fundLaeuft, () => bild(s, 0.016));
        expect(r(), nachher, reason: 'Level $level');
        expect(
          s.grummelGroesse(stufe),
          closeTo(groesseImLevel(stufe, 1) * 0.85, 1e-9),
        );
        s.solved.add(s.plan.crystals.last);
        expect(
          s.grummelGroesse(stufe),
          closeTo(groesseImLevel(stufe, 2) * 0.85, 1e-9),
        );
        expect(r(), greaterThanOrEqualTo(6));
        s.status = LevelStatus.won;
        expect(
          s.grummelGroesse(stufe),
          closeTo(groesseAmAusgang(stufe) * 0.85, 1e-9),
        );
        expect(r(), greaterThanOrEqualTo(6));
        // Ein neuer Durchgang beginnt wieder mit s(e).
        expect(LevelSession(s.plan).grummelGroesse(stufe), startGroesse(stufe));
      }
    });

    test('An der Kante erscheint er fertig geschrumpft, ohne Funkeln; nicht '
        'gefunden bleibt er groß', () async {
      for (final ruhig in [false, true]) {
        final s = versteckt(plaeneMitVersteck(5).first, ruhig: ruhig);
        animationenAusOverride = ruhig;
        final b = _Buehne(s);
        // Er verschwindet von der Kante, dann findet ihn das Kind.
        bild(s, 0.016);
        b.weiter(0.016);
        finde(s, jeBild: () => b.weiter(0.016));
        solange(() => s.versteck.fundLaeuft, () {
          bild(s, 0.016);
          b.weiter(0.016);
        });
        nebelAuf(s, 3);
        final soll = await _kopfHoehe(7);
        expect(soll, lessThan(await _kopfHoehe(8)));
        for (var i = 0; i < 60; i++) {
          final p = await b.anDerKante();
          final kopf = b.nebel.fogTop.round() + 1 - _oben(p, grummelKoerper);
          expect(kopf, soll, reason: 'ruhig $ruhig, $i');
          b.weiter(0.016);
        }
      }
      final s = versteckt(plaeneMitVersteck(5).first)..versteck.beende();
      expect(spriteRadius(s.grummelGroesse(2)), 9);
    });
  });

  test('LA-51: „Animationen entfernen“: 500 ms ein stilles Bild, dann sofort '
      'an der Kante; Ton und Nebel bleiben', () async {
    animationenAusOverride = true;
    final s = versteckt(plaeneMitVersteck(4).first, ruhig: true);
    final b = _Buehne(s);
    var gefunden = 0, licht = 0;
    s
      ..onGrummelGefunden = (() => gefunden++)
      ..onVersteckLicht = (() => licht++);
    finde(s);
    expect(gefunden, 1);
    nebelAuf(s, 2);
    List<int>? erstes;
    var ms = 0;
    for (var i = 0; i < hoechstBilder && s.versteck.fundLaeuft; i++) {
      final p = await b.amVersteck();
      expect(p.mit(hex('#fbf7ee')), isNotEmpty, reason: 'Kulleraugen');
      expect(p.mit(hex('#fff6c2')), isEmpty, reason: 'kein Licht');
      final jetzt = p.daten.buffer.asUint8List().toList();
      expect(jetzt, erstes ??= jetzt, reason: '$ms ms');
      s.update(0.016);
      ms += 16;
    }
    expect(s.versteck.fundLaeuft, isFalse, reason: 'kein Ende');
    expect(ms, inInclusiveRange(500, 516));
    expect(licht, 1);
    expect(s.fog.edge, closeTo(1.5, 0.05));
    expect(s.versteck.geschrumpft, isTrue);
    expect(s.versteck.wegVonDerKante, isFalse);
  });

  group('Mitten in den Phasen', () {
    /// Gefunden vor [ms] Millisekunden, der Nebel auf Reihe 2.
    LevelSession gefunden(double ms) {
      final s = versteckt(plaeneMitVersteck(4).first);
      finde(s);
      nebelAuf(s, 2);
      solange(() => s.versteck.fundMs < ms, () => s.update(0.016));
      return s;
    }

    /// Die Zelle ist frei: Die Figur läuft hinein.
    void zelleIstFrei(LevelSession s) {
      stelle(s, davor(s.plan));
      s.steer(zuGrummel(s.plan));
      expect(s.mover.isMoving, isTrue);
    }

    test('Rätsel 2: Er sitzt sofort kleiner an der Kante, der Nebel ist genau '
        'einmal gewichen', () {
      for (final ms in [100.0, 480.0, 700.0, 1300.0]) {
        final s = gefunden(ms);
        final m = s.plan.maze, k = s.plan.crystals.last;
        var licht = 0;
        s.onVersteckLicht = () => licht++;
        final n = m.neighbor(k, ausgaenge(m, k).first);
        stelle(s, n);
        s.steer(richtung(n, k));
        s.mover.progress = 0.99;
        s.update(0.016);
        expect(s.activePuzzle, k);
        expect(s.versteck.aktiv, isFalse);
        expect(s.versteck.geschrumpft, isTrue);
        expect(s.fog.edge, closeTo(1.6, 0.11), reason: '$ms ms');
        for (var i = 0; i < 60; i++) {
          s.update(0.016);
        }
        expect(s.fog.edge, inInclusiveRange(1.5, 1.8), reason: '$ms ms');
        s.solvePuzzle();
        nebelAuf(s, 2);
        for (var i = 0; i < 130; i++) {
          s.update(0.016);
        }
        expect(s.fog.edge, greaterThan(2), reason: 'kein zweites Mal');
        expect(licht, 0, reason: 'kein Ton im Rätsel');
        zelleIstFrei(s);
      }
    });

    test('Pause und Atemkarte halten alles an, danach geht es weiter', () {
      for (final ms in [100.0, 700.0, 1300.0]) {
        final s = gefunden(ms);
        final fund = s.versteck.fundMs, kante = s.fog.edge;
        s.paused = true;
        for (var i = 0; i < 200; i++) {
          s.update(0.016);
        }
        expect((s.versteck.fundMs, s.fog.edge), (fund, kante));
        s.paused = false;
        solange(() => s.versteck.fundLaeuft, () => s.update(0.016));
        expect(s.fog.edge, closeTo(1.6, 0.11));
        zelleIstFrei(s);
      }
    });

    test('Ein Wisch in der Pause findet ihn nicht', () {
      final p = _alle.entries.firstWhere((e) => e.key.$1 == 1).value;
      final s = versteckt(p);
      stelle(s, davor(p));
      s
        ..paused = true
        ..steer(zuGrummel(p));
      expect(s.versteck.gefunden, isFalse);
      s
        ..paused = false
        ..steer(zuGrummel(p));
      expect(s.versteck.gefunden, isTrue);
    });

    test('Steigender Nebel: Die Phasen laufen zu Ende, er weicht einmal', () {
      for (final ms in [100.0, 700.0]) {
        final s = gefunden(ms);
        stelle(s, s.plan.maze.exit);
        nebelAuf(s, s.plan.versteck!.y + 0.01);
        expect(s.unterNebel(s.plan.versteck!), isTrue);
        var gewichen = 0;
        solange(() => s.versteck.fundLaeuft, () {
          final vorher = s.fog.edge;
          s.update(0.016);
          if (s.fog.edge < vorher) gewichen++;
        });
        expect(gewichen, ms < 500 ? 1 : 0);
        expect(s.versteck.fundMs, inInclusiveRange(1700, 1716));
        expect(s.status, LevelStatus.playing);
        nebelAuf(s, 0);
        zelleIstFrei(s);
      }
    });

    test('„Eingeholt“ mitten in den Phasen: Im neuen Durchgang versteckt er '
        'sich wieder', () {
      final s = gefunden(200);
      nebelAuf(s, s.mover.y + 0.01);
      s.update(0.016);
      expect(s.status, LevelStatus.caught);
      final neu = versteckt(s.plan);
      expect((neu.versteck.gefunden, neu.versteck.geschrumpft), (false, false));
      expect(neu.versteck.lugt, isTrue);
    });

    test('„Animationen entfernen“ mitten in den Phasen: Er sitzt sofort an '
        'der Kante', () {
      final s = gefunden(700)
        ..animationenAus = true
        ..update(0.016);
      expect(s.versteck.aktiv, isFalse);
      expect(s.fog.edge, closeTo(1.6, 0.11));
      zelleIstFrei(s);
    });
  });

  test('Nie zwei Grummel: jedes Bild vom Lugen bis zurück an der Kante, mit '
      'und ohne Abbruch', () async {
    final p = plaeneMitVersteck(4).first;
    for (final abbruch in [null, 300.0, 900.0]) {
      final s = versteckt(p);
      final b = _Buehne(s);
      Future<void> pruefe() async {
        final kante = (await b.anDerKante()).mit(grummelKoerper).length;
        final v = await b.amVersteck();
        final dort = v.mit(grummelKoerper).length;
        final wo = 'Abbruch $abbruch, ${s.versteck.fundMs} ms';
        expect(kante > 0 && dort > 0, isFalse, reason: wo);
        final wolke =
            s.versteck.fundLaeuft && s.versteck.fundMs >= VersteckStand.wolkeMs;
        expect(kante > 0, !s.versteck.aktiv, reason: wo);
        expect(dort > 0, s.versteck.aktiv && !wolke, reason: wo);
      }

      final von = anlauf(s);
      s
        ..steer(richtung(von, davor(p)))
        ..steer(zuGrummel(p));
      for (var i = 0; i < 150; i++) {
        nebelAuf(s, 1);
        b.weiter(0.016);
        await pruefe();
        s.update(0.016);
        if (abbruch != null && s.versteck.fundMs >= abbruch) {
          s.versteck.beende();
        }
      }
      expect(s.versteck.aktiv, isFalse);
    }
  });
}
