import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/aufgaben_plaetze.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/versteck_stand.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/nebel_form.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter/widgets.dart' show GlobalKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';
import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';
import 'helpers/versteck.dart';
import 'helpers/versteck_fund.dart' show solange, solangeAsync;

/// Grummel an der Nebelkante und neben dem Licht einer Laterne, dazu die
/// Lichtglocke hinter Kette und Figur (Design-Spec 1.6).

/// Abstand Kreuzungsmitte bis Grummels Mitte (links, rechts vom Licht) in den
/// Stufen 0, 2, 3, 5 und 7, abgeschrieben aus der Design-Spec 1.6.
const _abstand = {
  9: [(36, 36), (36, 39), (38, 39), (36, 41), (41, 41)],
  8: [(36, 36), (36, 38), (37, 38), (36, 40), (40, 40)],
  7: [(34, 34), (34, 37), (36, 37), (34, 39), (39, 39)],
  6: [(34, 34), (34, 36), (35, 36), (34, 38), (38, 38)],
};
const _spalte = [0, 0, 1, 2, 2, 3, 3, 4];

int _hoeher(int abstand) => abstand <= 34
    ? 8
    : abstand <= 39
    ? 7
    : abstand <= 44
    ? 6
    : abstand <= 49
    ? 5
    : 4;

final _plaene = {
  for (final breite in [3, 4, 5])
    breite: [
      for (var level = 1; level <= 16; level++)
        LevelPlan.generate(level: level, seed: 1),
    ].firstWhere((p) => p.maze.width == breite),
};

/// Ein Level, in dem Laterne, Radius und Grummel frei wählbar sind.
class _Session extends LevelSession {
  _Session(super.plan, this.radius, Cell? kreuzung) {
    wache = LaternenWache([
      if (kreuzung != null) Laterne(kreuzung, (0, 0)),
    ], fog);
  }

  final int radius;
  late final LaternenWache wache;

  /// Ohne Grummel zeichnen, sonst dasselbe Bild.
  bool ohne = false;
  final _weg = VersteckStand(const Cell(0, 0))..beginne(abtauchen: false);

  @override
  List<LaternenStand> get laternen => wache.staende;

  @override
  double grummelGroesse(int stufe) => radius / 14;

  @override
  VersteckStand get versteck => ohne ? _weg : super.versteck;
}

class _Buehne {
  _Buehne(
    LevelPlan plan, {
    this.radius = 9,
    this.stufe = 0,
    Cell? kreuzung,
    int figur = 0,
    Map<ItemSlot, String> items = const {},
    bool ruhig = false,
  }) : s = _Session(plan, radius, kreuzung) {
    animationenAusOverride = ruhig;
    s
      ..animationenAus = ruhig
      ..started = true;
    layout = WorldLayout(plan.maze);
    figurIn(figur);
    // Wie die Kamera bei 360 dp Breite: 180 px, nie seitlich über die Karte.
    final px = layout.cellCenter(figur + 0.0, 0).dx;
    final mitte = layout.width <= 180
        ? layout.width / 2
        : px.clamp(90.0, layout.width - 90.0);
    sicht = Rect.fromLTRB(mitte - 90, 0, mitte + 90, layout.height + 200);
    fog = FogComponent(s, layout, () => sicht, stufe: stufe, items: items);
    if (kreuzung != null) {
      cx = layout.cellCenter(kreuzung.x + 0.0, 0).dx.round();
      s.wache.anzuenden(kreuzung.x + 0.0, kreuzung.y + 0.0);
      l = s.laternen.single;
      nebelAuf(s, kreuzung.y - 0.63);
      // Grummel ist bei der Figur angekommen.
      fog.update(5);
      solange(() => !l.haeltNebel, () => schritt(0.005));
    }
  }

  final _Session s;
  final int radius, stufe;
  late final WorldLayout layout;
  late final FogComponent fog;
  late final LaternenStand l;
  late Rect sicht;
  int cx = 0;

  void figurIn(int spalte) => stelle(s, Cell(spalte, s.plan.maze.height - 1));

  void schritt(double dt) {
    s.fog.update(dt);
    s.wache.uhrenWeiter(dt * 1000);
    fog.update(dt);
  }

  int get linie => fog.fogTop.round();

  /// Wohin Grummel ohne Licht geht: 30 px neben die Figur, zur Mitte hin.
  int get beiDerFigur {
    final px = layout.cellCenter(s.mover.x, 0).dx;
    return (px + (px < layout.width / 2 ? 30 : -30)).round();
  }

  Future<Pixel> bild({bool ohne = false}) {
    s.ohne = ohne;
    return Pixel.von(
      Rect.fromLTRB(
        sicht.left.floorToDouble() - 30,
        linie - 45.0,
        sicht.right.ceilToDouble() + 30,
        linie + 24.0,
      ),
      (c) {
        fog
          ..zeichneStau(c)
          ..render(c);
      },
    ).whenComplete(() => s.ohne = false);
  }

  /// Alle Pixel, die es nur wegen Grummel gibt.
  Future<List<(int, int)>> grummel() async {
    final mit = await bild(), ohne = await bild(ohne: true);
    return [
      for (final (x, y) in mit.orte)
        // Tiefer liegen Wirbel, die der Nebel vor ihm zudeckt.
        if (y <= linie + 4 && mit.farbe(x, y) != ohne.farbe(x, y)) (x, y),
    ];
  }

  /// Mitte von Grummels Körper bei Radius 9 in Stufe 0, gemessen an seiner
  /// obersten Zeile: Sie liegt 7 px über ihr.
  Future<(int, int)> mitte() async {
    final o = (await bild()).mit(grummelKoerper).toList();
    final oben = o.map((o) => o.$2).reduce(min);
    final x = [
      for (final p in o)
        if (p.$2 == oben) p.$1,
    ];
    return ((x.reduce(min) + x.reduce(max)) ~/ 2, oben + 7);
  }

  int phase(int x, int y) {
    final x01 = (x / layout.width).clamp(0.0, 1.0).toDouble();
    return animationenAus
        ? nebelPhaseStatisch(x01)
        : nebelPhaseAn(fog.zyklusT, x01, x, y);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => animationenAusOverride = null);

  for (final breite in [3, 4, 5]) {
    test('Im Halt sitzt Grummel 2 px neben der Lichtglocke, ganz im Bild und '
        'immer auf derselben Seite: Breite $breite', () async {
      final plan = _plaene[breite]!;
      final seiten = <int>{};
      for (var k = 0; k < breite; k++) {
        for (var figur = 0; figur < breite; figur++) {
          for (final r in [6, 7, 8, 9]) {
            for (var stufe = 0; stufe <= 7; stufe++) {
              final b = _Buehne(
                plan,
                radius: r,
                stufe: stufe,
                kreuzung: Cell(k, 3),
                figur: figur,
              );
              final wo = 'Laterne $k, Figur $figur, Radius $r, Stufe $stufe';
              for (var i = 0; i < 12; i++) {
                b.schritt(0.02);
              }
              final (links, rechts) = _abstand[r]![_spalte[stufe]];
              int? seite;
              Future<void> pruefe(String wann, {bool imBild = true}) async {
                final g = await b.grummel();
                expect(g.length, greaterThan(60), reason: '$wo $wann');
                final hier =
                    g.map((o) => o.$1).reduce((a, b) => a + b) / g.length < b.cx
                    ? -1
                    : 1;
                seite ??= hier;
                expect(hier, seite, reason: '$wo $wann: Seitenwechsel');
                for (final (x, _) in g) {
                  expect(
                    (x - b.cx) * hier,
                    greaterThanOrEqualTo(nebelDelleBreite + 3),
                    reason: '$wo $wann',
                  );
                  if (imBild) {
                    expect(x, greaterThanOrEqualTo(b.sicht.left), reason: wo);
                    expect(x + 1, lessThanOrEqualTo(b.sicht.right), reason: wo);
                  }
                }
              }

              await pruefe('nach 240 ms');
              seiten.add(seite!);
              // Genau am Mindestabstand oder weiter weg bei der Figur.
              final mindest = seite! < 0 ? links : rechts;
              final weg = max(mindest, (b.beiDerFigur - b.cx) * seite!);
              final frei = (await b.grummel())
                  .map((o) => (o.$1 - b.cx).abs())
                  .reduce(min);
              // Ärmchen und Sternenstaub bewegen sich, das Püppchen kann der
              // Nebel verdecken. Sonst stimmt es genau.
              expect(
                frei - nebelDelleBreite - 3,
                stufe >= 3
                    ? inInclusiveRange(weg - mindest, weg - mindest + 5)
                    : weg - mindest,
                reason: wo,
              );
              // Die Figur läuft ans andere Ende.
              b.figurIn(figur * 2 < breite ? breite - 1 : 0);
              for (var i = 0; i < 6; i++) {
                b.schritt(0.5);
              }
              expect(b.l.zustand, LaternenZustand.haelt);
              await pruefe('3 s später', imBild: false);
            }
          }
        }
      }
      expect(seiten, {-1, 1});
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  test('Auch mit Items neben ihm und in der Hand bleiben 2 px frei', () async {
    final plan = _plaene[5]!;
    for (final slot in [ItemSlot.daneben, ItemSlot.hand]) {
      for (final item in itemsImSlot(slot)) {
        for (final r in [10, 12, 14]) {
          for (final stufe in [0, 3, 7]) {
            for (final figur in [1, 3]) {
              final b = _Buehne(
                plan,
                radius: r,
                stufe: stufe,
                kreuzung: const Cell(2, 3),
                figur: figur,
                items: {slot: item.id},
              );
              for (var i = 0; i < 12; i++) {
                b.schritt(0.02);
              }
              final frei = (await b.grummel())
                  .map((o) => (o.$1 - b.cx).abs())
                  .reduce(min);
              expect(
                frei,
                greaterThanOrEqualTo(nebelDelleBreite + 3),
                reason: '${item.id}, Radius $r, Stufe $stufe, Figur $figur',
              );
            }
          }
        }
      }
    }
  });

  test('Hin und zurück in 200 ms, gleichmäßig und gerade, auch nach einem '
      'Lichtstoß', () async {
    for (final stoss in [false, true]) {
      // Ohne Licht säße er 14 px rechts der Kreuzung, mitten in der Glocke.
      final b = _Buehne(_plaene[5]!, kreuzung: const Cell(1, 3));
      final weg = b.beiDerFigur - b.cx;
      expect(weg.abs(), lessThan(20));
      final seite = weg < 0 ? -1 : 1;
      Future<(int, int)> ort() async {
        final (x, y) = await b.mitte();
        return (x - b.cx, y - b.linie - 1);
      }

      Future<void> pruefe(double anteil, String wann) async {
        final (x, y) = await ort();
        expect(
          x,
          closeTo(weg + (seite * 36 - weg) * anteil, 1),
          reason: '$wann $anteil',
        );
        expect(y, closeTo(-7 * anteil, 1), reason: '$wann $anteil');
      }

      await solangeAsync(() => b.l.haltMs < 200, () async {
        await pruefe(b.l.haltMs / 200, 'hin');
        b.schritt(0.02);
      });
      await pruefe(1, 'da');
      if (stoss) {
        b.s.fog.pushBack(b.s.fog.reihenzeit);
        expect(b.l.haeltNebel, isFalse);
        for (var i = 1; i <= 10; i++) {
          b.schritt(0.02);
          await pruefe(1 - i / 10, 'Lichtstoß');
        }
      } else {
        await solangeAsync(() => b.l.haltRest > 0.301, () async {
          b.schritt(0.02);
          await pruefe(1, 'hält');
        });
        await solangeAsync(() => b.l.haeltNebel, () async {
          await pruefe(max(0, 1 - (0.3 - b.l.haltRest) / 0.2), 'zurück');
          b.schritt(0.02);
        });
      }
      b.schritt(0.02);
      await pruefe(0, 'danach');
    }
  });

  test('„Animationen entfernen“: sofort neben dem Licht, danach sofort wieder '
      'am alten Platz', () async {
    final b = _Buehne(_plaene[5]!, kreuzung: const Cell(1, 3), ruhig: true);
    final alt = b.beiDerFigur;
    final (x, y) = await b.mitte();
    expect((x - b.cx).abs(), 36);
    expect(y, b.linie + 1 - 7);
    await solangeAsync(() => b.l.haeltNebel, () async {
      expect(await b.mitte(), (x, y));
      b.schritt(0.1);
    });
    final (x2, y2) = await b.mitte();
    expect((x2, y2), (alt, b.linie + 1));
  });

  test('Abtauchen und „im Bild“ rechnen mit dem Platz neben dem '
      'Licht', () async {
    final plan = plaeneMitVersteck(9).first;
    final b = _Buehne(plan, kreuzung: const Cell(1, 3));
    for (var i = 0; i < 12; i++) {
      b.schritt(0.02);
    }
    final (x, y) = await b.mitte();
    expect((x - b.cx).abs(), 36);
    // Der Bildrand liegt so, dass nur der Platz auf dem Stau im Bild ist.
    final ganz = b.sicht;
    b.sicht = Rect.fromLTRB(ganz.left, 0, ganz.right, b.linie + 1 - 17 - 3);
    expect(b.fog.grummelImBild, isTrue);
    b.sicht = Rect.fromLTRB(ganz.left, 0, ganz.right, b.linie + 1 - 17 - 7);
    expect(b.fog.grummelImBild, isFalse);
    b.sicht = ganz;
    b.s.versteck
      ..beginne(abtauchen: true)
      ..weiter(200);
    expect(await b.mitte(), (x, y + 3));
  });

  for (final (level, welt) in [
    (2, 'wolkenwiese'),
    (5, 'spielzimmer'),
    (9, 'unterwasser'),
    (13, 'suesswald'),
  ]) {
    test('Vor Grummel liegt überall der Nebel, der dort hingehört, mit und '
        'ohne Halt: $welt', () async {
      final plan = LevelPlan.generate(level: level, seed: 1);
      final stufe = min(7, (level - 1) ~/ 2);
      final fuellungen = {for (final p in nebelPhasen) p.fuellung};
      final umriss = hex(nebelUmrissHex);
      for (final halt in [false, true]) {
        // Zeitpunkte, zu denen vor ihm eine Farbgrenze liegt.
        var grenzen = 0;
        for (final r in [6, 7, 9]) {
          for (var zeit = 0; zeit < 12; zeit++) {
            final figur = zeit % plan.maze.width;
            final b = _Buehne(
              plan,
              radius: r,
              stufe: stufe,
              figur: figur,
              kreuzung: halt ? Cell(figur, 3) : null,
            );
            if (!halt) nebelAuf(b.s, 3);
            var wellenT = 0.0;
            // Erst ankommen, dann die Uhr des Farbzyklus stellen.
            if (!halt) {
              b.fog.update(5);
              wellenT += 5;
            }
            for (var i = 0; i < 10; i++) {
              b.schritt(halt ? 0.02 : 0.2 * zeit);
              if (!halt) wellenT += 0.2 * zeit;
            }
            b.fog.zyklusT = zeit * 2.1;

            int welle(int x) =>
                (sin((x + wellenT * 7) / 9) * 3.5 +
                        sin((x - wellenT * 4) / 5) * 1.5)
                    .round();
            int kante(int x) =>
                b.linie + (halt ? nebelVersatz(x - b.cx) : welle(x));

            // Wo er sitzt, nach der Tabelle.
            final seite = b.beiDerFigur < b.cx ? -1 : 1;
            final (links, rechts) = _abstand[r]![_spalte[stufe]];
            final weg = max(
              seite < 0 ? links : rechts,
              (b.beiDerFigur - b.cx) * seite,
            );
            final mitte = halt ? b.cx + seite * weg : b.beiDerFigur;
            final gy = b.linie + 1 - (halt ? _hoeher(weg) : 0);
            final sy = gy + max<int>(2, r - 6);
            final bild = await b.bild();
            final wirbel = {
              if (halt)
                for (final (dx, dy) in nebelStauWirbel)
                  for (final (x, y) in [(0, 0), (1, 0), (0, 1), (1, 1)])
                    (b.cx + dx + x, b.linie + dy + y):
                        nebelPhasen[b.phase(b.cx + dx, b.linie + dy)].wirbel,
            };
            final wo = 'Radius $r, ${b.fog.zyklusT} s, Halt $halt';
            final gesehen = <int>{};
            for (var x = mitte - r - 6; x <= mitte + r + 6; x++) {
              final top = kante(x);
              final flanke = halt
                  ? max(top - 1, max(kante(x - 1), kante(x + 1)) - 2)
                  : top - 1;
              for (var y = sy; y < sy + 12; y++) {
                if (y < top - 1) continue;
                // Tiefer liegen im Halt die Wirbel und Funkel des Nebels.
                if (halt && y > b.linie + 6) continue;
                final p = nebelPhasen[b.phase(x, y)];
                gesehen.add(b.phase(x, y));
                expect(
                  bild.farbe(x, y),
                  wirbel[(x, y)] ??
                      (y <= flanke
                          ? umriss
                          : y < top + 2
                          ? p.kante
                          : p.fuellung),
                  reason: '$wo, Spalte ${x - mitte}, Zeile ${y - sy}',
                );
              }
              // Die Nebelfetzen im Saum darüber.
              for (var y = gy; y < sy; y++) {
                final f = bild.farbe(x, y);
                if (!fuellungen.contains(f)) continue;
                expect(f, nebelPhasen[b.phase(x, y)].fuellung, reason: wo);
              }
            }
            if (gesehen.length > 1) grenzen++;
          }
        }
        expect(grenzen, greaterThanOrEqualTo(3), reason: 'Halt $halt');
      }
    });
  }

  testWidgets('Unter der Lichtglocke liegt nur Rand und Fuß über Figur, '
      'Begleiter und zwei Schäfchen', (tester) async {
    Sfx.out = SilentAudio();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Future<void> frames(int n, [int ms = 16]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(Duration(milliseconds: ms));
      }
    }

    for (var seed = 1; ; seed++) {
      expect(seed, lessThan(80), reason: 'kein passendes Labyrinth');
      final plan = LevelPlan.generate(level: 7, seed: seed);
      if (!freieSchafe(plan, 2) ||
          senkrechterGang(plan, anLaterne: true) == null) {
        continue;
      }
      final key = GlobalKey();
      final g = await starteSpiel(tester, level: 7, seed: seed, key: key);
      final s = g.session;
      final unten = senkrechterGang(s.plan, anLaterne: true);
      if (!freieSchafe(s.plan, 2) || unten == null) continue;
      s.onPuzzleReached = null;
      haengeSenkrecht(s, unten);
      g.world.children
          .whereType<FirefliesComponent>()
          .single
          .removeFromParent();
      s.paused = true;
      await frames(80, 100);
      s.paused = false;
      final l = s.laternen.firstWhere(
        (l) => l.laterne.kreuzung == s.mover.cell,
      );
      nebelAuf(s, s.mover.y - 0.7);
      await solangeAsync(
        () => !l.haeltNebel || l.haltMs < 700,
        () => frames(1),
      );
      expect(s.herde.kette, hasLength(2));

      final b = await SpielBild.von(tester, g, key);
      final k = l.laterne.kreuzung;
      final m = g.layout.cellCenter(k.x + 0.0, k.y + 0.0);
      final cx = m.dx.round(), linie = m.dy.round() + 24;
      final (r, c) = l.laterne.wandkachel;
      final lx = g.layout.tileX(c).round() + 4;
      final glas =
          g.layout.tileY(r).round() - (g.layout.isFloor(r + 1, c) ? 6 : 3) + 6;

      final flaeche = Rect.fromLTRB(
        cx - 26.0,
        glas - 8.0,
        cx + 26.0,
        linie + 4.0,
      );
      late Pixel kette, figur;
      await tester.runAsync(() async {
        kette = await Pixel.von(
          flaeche,
          g.world.children.whereType<KetteComponent>().single.render,
        );
        figur = await Pixel.von(
          flaeche,
          g.world.children.whereType<PlayerComponent>().single.render,
        );
      });
      final figurSprite = g.world.children
          .whereType<PlayerComponent>()
          .single
          .sprite
          .pal
          .values
          .toSet();
      var imLicht = 0, vonFigur = 0;
      for (final (x, y) in kette.orte) {
        final vorn = figur.farbe(x, y);
        // Der Schatten der Figur ist halb durchsichtig.
        if (vorn != null && !figurSprite.contains(vorn)) continue;
        final soll = vorn ?? kette.farbe(x, y);
        if (soll == null || y < glas) continue;
        final t = pow(min(1, (y - glas) / (linie - glas)), 0.6);
        final links = (lx + (cx - 24 - lx) * t).round();
        final rechts = (lx + 7 + (cx + 24 - lx - 7) * t).round();
        if (x <= links || x >= rechts) continue;
        if (y >= linie + nebelVersatz(x - cx) - 3) continue;
        imLicht++;
        if (vorn != null) vonFigur++;
        // Der Schatten des Begleiters mischt sich mit dem Boden.
        if (soll.a < 1) continue;
        expect(b.farbe(x, y), soll, reason: '${x - cx}, ${y - linie}');
      }
      expect(vonFigur, greaterThan(60));
      expect(imLicht - vonFigur, greaterThan(100));
      return;
    }
  });
}
