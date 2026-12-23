@Tags(['screenshot'])
library;

// Bilder vom Finden (UX-Spec 11.4, Design-Spec 1.7 und 1.9). Ausgabe nach
// `build/screenshots/la-b8-*.png`, je ein Ausschnitt und das ganze
// Handy-Bild.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/versteck_fund.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';
import 'helpers/versteck.dart';
import 'helpers/versteck_fund.dart';

class _Szene {
  _Szene(this.tester, this.g, this.key);

  final WidgetTester tester;
  final DreamfallGame g;
  final GlobalKey key;

  Rect get ausschnitt {
    final v = g.session.plan.versteck!, d = davor(g.session.plan);
    Offset m(Cell c) => g.layout.cellCenter(c.x + 0.0, c.y + 0.0);
    return Rect.fromCenter(
      center: Offset.lerp(m(v), m(d), 0.5)!,
      width: 112,
      height: 96,
    );
  }

  Future<void> frames(int n, [int ms = 16]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  /// Läuft drei Felder weit zu Grummel, bis er gefunden ist.
  Future<void> finde() async {
    final s = g.session, m = s.plan.maze, v = s.plan.versteck!;
    loeseRaetsel1(s);
    solange(() => !s.torOffen, () => s.update(0.016));
    s
      ..started = true
      ..versteck.beginne(abtauchen: false);
    nebelAuf(s, v.y - 5.0);
    final weg = m.shortestPath(v, m.torOben!);
    stelle(s, weg[3]);
    s.paused = true;
    await frames(60, 100);
    s.paused = false;
    for (var i = 0; i < 300 && !s.versteck.gefunden; i++) {
      if (!s.mover.isMoving) {
        s.steer(richtung(s.mover.cell, weg[weg.indexOf(s.mover.cell) - 1]));
      }
      await frames(1, 10);
    }
    expect(s.versteck.gefunden, isTrue);
  }

  /// Nimmt das Bild [ms] nach dem Finden auf und prüft per Pixel, dass
  /// Grummel und die Figur ganz darin zu sehen sind.
  Future<Pixel> bei(double ms, String name) async {
    final v = g.session.versteck;
    await solangeAsync(() => v.fundMs < ms, () => frames(1, 10));
    expect(v.fundMs, inInclusiveRange(ms, ms + 10));
    final b = await SpielBild.von(tester, g, key);
    await b.speichere(tester, name, ausschnitt);
    late Pixel grummel, figur;
    await tester.runAsync(() async {
      Future<Pixel> von(void Function(Canvas) f) => Pixel.von(ausschnitt, f);
      grummel = await von(
        g.world.children.whereType<VersteckFundComponent>().single.render,
      );
      figur = await von(
        g.world.children.whereType<PlayerComponent>().single.render,
      );
    });
    for (final (wer, p) in [('Grummel', grummel), ('Figur', figur)]) {
      final da = p.orte.where((o) => p.farbe(o.$1, o.$2) != null).toList();
      expect(da.length, greaterThan(10), reason: wer);
      // Halb durchsichtiger Schatten und ein Glühwürmchen dürfen abweichen.
      final frei = da
          .where((o) => b.farbe(o.$1, o.$2) == p.farbe(o.$1, o.$2))
          .length;
      expect(frei / da.length, greaterThan(0.85), reason: '$wer $name');
    }
    return grummel;
  }
}

/// Ein Level, in dem die Figur in Richtung [zu] auf Grummel zuläuft.
Future<_Szene> _starte(WidgetTester tester, int level, Direction zu) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  for (var seed = 1; seed < 200; seed++) {
    final key = GlobalKey();
    final g = await starteSpiel(tester, level: level, seed: seed, key: key);
    final p = g.session.plan, v = p.versteck;
    if (v == null || zuGrummel(p) != zu) continue;
    final weg = p.maze.shortestPath(v, p.maze.torOben!);
    if (weg.length < 5 || weg.take(5).any(p.crystals.contains)) continue;
    return _Szene(tester, g, key);
  }
  throw StateError('kein Seed für Level $level, $zu');
}

int _koerper(Pixel p) => p.mit(grummelKoerper).length;

/// Lage und Form des Lächelns hängen nur am Radius, nicht am Saum.
Set<(int, int)> _mund(Pixel p) => p.mit(hex('#5b2a3a')).toSet();

void main() {
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('LA-55: Level 4 bei 350, 800 und 1300 ms', (tester) async {
    final z = await _starte(tester, 4, Direction.right);
    await z.finde();
    final voll = await z.bei(350, 'la-b8-gefunden-350');
    await z.bei(425, 'la-b8-gefunden-425-huepfer');
    final klein = await z.bei(800, 'la-b8-gefunden-800');
    expect(_koerper(klein), lessThan(_koerper(voll)));
    expect(_mund(klein), isNot(_mund(voll)));
    expect(_koerper(await z.bei(1150, 'la-b8-gefunden-1150-wolke')), 0);
    expect(_koerper(await z.bei(1300, 'la-b8-gefunden-1300')), 0);
  });

  for (final (name, zu) in [
    ('links', Direction.right),
    ('rechts', Direction.left),
    ('oben', Direction.down),
  ]) {
    for (final level in [7, 13]) {
      testWidgets('W3: Die Figur kommt von $name, Level $level', (
        tester,
      ) async {
        final z = await _starte(tester, level, zu);
        await z.finde();
        await z.bei(425, 'la-b8-von-$name-level$level');
        await z.bei(700, 'la-b8-von-$name-level$level-licht');
      });
    }
  }

  testWidgets('N1: Der Blick beim Finden, Level 11 bei 100 und 600 ms', (
    tester,
  ) async {
    final z = await _starte(tester, 11, Direction.right);
    await z.finde();
    await z.bei(100, 'la-n1-finden-level11-100');
    await z.bei(600, 'la-n1-finden-level11-600');
  });

  testWidgets('LA-46: In Level 15 ist kein Schrumpfen zu sehen', (
    tester,
  ) async {
    final z = await _starte(tester, 15, Direction.right);
    await z.finde();
    final vorher = await z.bei(350, 'la-b8-level15-350');
    final nachher = await z.bei(1090, 'la-b8-level15-1090');
    expect(_mund(nachher), _mund(vorher));
    await z.bei(1300, 'la-b8-level15-1300');
  });
}
