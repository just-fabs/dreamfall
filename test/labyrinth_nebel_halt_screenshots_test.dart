@Tags(['screenshot'])
library;

// Bilder des Halts an einer Laterne (UX-Spec 11.3: LA-33 bis LA-35,
// Design-Spec 1.6). Ausgabe nach `build/screenshots/la-b3-*.png`, je Bild ein
// Ausschnitt um die Kreuzung und das ganze Handy-Bild.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/laternen.dart';
import 'package:dreamfall/game/nebel_form.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';
import 'helpers/spiel_bild.dart';

final _umriss = hex(nebelUmrissHex);
final _licht = hex('#fff6c2');
final _gold = hex('#ffd25e');

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

/// Ein laufendes Level mit einer Laterne kurz vor dem Halt.
class _Szene {
  _Szene(this.tester, this.key, this.g, this.l);

  final WidgetTester tester;
  final GlobalKey key;
  final DreamfallGame g;
  final LaternenStand l;

  Cell get kreuzung => l.laterne.kreuzung;
  Offset get mitte =>
      g.layout.cellCenter(kreuzung.x.toDouble(), kreuzung.y.toDouble());
  int get cx => mitte.dx.round();
  int get linie => mitte.dy.round() + 24;
  Offset get ort => laternenOrt(g.layout, l.laterne);
  FogComponent get nebel => g.world.children.whereType<FogComponent>().single;

  Rect get ausschnitt =>
      Rect.fromCenter(center: mitte, width: 112, height: 112);

  /// Der Bildausschnitt des freigegebenen Mockups: 120 × 254 px, die
  /// Kreuzung in Spalte 60, die Haltelinie in Zeile 127.
  Rect get wieMockup => Rect.fromLTWH(cx - 60, linie - 127, 120, 254);

  Future<SpielBild> bild() => SpielBild.von(tester, g, key);

  /// Spielt den Halt an, bis [ms] davon vergangen sind.
  Future<void> imHalt(double ms) async {
    // Grummel läuft erst in Ruhe an seinen Platz neben dem Kind.
    g.session.paused = true;
    await _frames(tester, 60, 100);
    g.session.paused = false;
    nebelAuf(g.session, kreuzung.y - 0.7);
    while (!l.haeltNebel || l.haltMs < ms) {
      await _frames(tester, 1);
    }
  }

  /// Deckt Grummel diese Spalte zu? Er sitzt 30 px neben dem Kind.
  bool grummelBei(int x) {
    final px = g.layout.cellCenter(g.session.mover.x, 0).dx;
    final gx = px + (px < g.layout.width / 2 ? 30 : -30);
    return (x - gx).abs() <= 22;
  }

  /// Kante, Delle, Stau und Glocke sind im Bild.
  void pruefeHalt(SpielBild b) {
    // In der Glocke: helle Linie direkt auf dem dunklen Umriss.
    var spalten = 0, umriss = 0;
    for (var u = -22; u <= 22; u++) {
      final top = linie + nebelVersatz(u);
      if (!grummelBei(cx + u)) {
        expect(b.farbe(cx + u, top - 1), _umriss, reason: 'Umriss bei $u');
        umriss++;
      }
      if (b.farbe(cx + u, top - 2) == _licht &&
          b.farbe(cx + u, top - 3) == _licht) {
        spalten++;
      }
    }
    // Die Linie liegt auch über Grummel.
    expect(spalten, 45);
    expect(umriss, greaterThan(25));
    var gold = 0;
    for (var u = -10; u <= 10; u++) {
      for (var y = linie - 14; y < linie - 4; y++) {
        if (b.farbe(cx + u, y) == _gold) gold++;
      }
    }
    expect(gold, greaterThan(25), reason: 'Fläche der Glocke');
    // Neben der Delle staut er sich auf mindestens einer Seite sichtbar
    // (auf der anderen kann Grummel sitzen).
    bool stau(int seite) => [
      for (var u = 33; u <= 36; u++)
        b.farbe(cx + seite * u, linie + nebelVersatz(u) - 1) == _umriss,
    ].every((x) => x);
    expect(stau(1) || stau(-1), isTrue);
  }
}

Future<_Szene> _starte(
  WidgetTester tester, {
  int level = 2,
  int seed = 3,
  bool figurOben = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: DreamfallApp(
        key: UniqueKey(),
        seed: seed,
        startLevel: level,
        setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
      ),
    ),
  );
  await _frames(tester, 30);
  final g = tester
      .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
      .game!;
  final s = g.session..started = true;
  final l = s.laternen.first;
  zuendeAn(s, l);
  if (figurOben) {
    // Das Kind ist schon zwei Reihen weiter oben, in Sicht der Kreuzung und
    // so, dass Grummel möglichst weit weg von ihr sitzt.
    final k = l.laterne.kreuzung, layout = g.layout;
    double x(int c) => layout.cellCenter(c.toDouble(), 0).dx;
    double abstand(int c) =>
        (x(c) + (x(c) < layout.width / 2 ? 30 : -30) - x(k.x)).abs();
    final spalten = [
      for (var c = 0; c < s.plan.maze.width; c++)
        if ((c - k.x).abs() <= 1) c,
    ]..sort((a, b) => abstand(b).compareTo(abstand(a)));
    stelle(s, Cell(spalten.first, k.y + 2));
  }
  return _Szene(tester, key, g, l);
}

void main() {
  setUp(() => Sfx.out = SilentAudio());
  tearDown(() => animationenAusOverride = null);

  for (final (level, tag) in [
    (2, 'wiese'),
    (5, 'spielzimmer'),
    (9, 'unterwasser'),
    (13, 'suesswald'),
  ]) {
    testWidgets('LA-35: Halt in der Welt $tag', (tester) async {
      final z = await _starte(tester, level: level);
      expect(z.g.dreamWorld.name, {'wiese': 'wolkenwiese'}[tag] ?? tag);
      await z.imHalt(700);
      expect(z.l.zustand, LaternenZustand.haelt);
      final b = await z.bild();
      z.pruefeHalt(b);
      await b.speichere(tester, 'la-b3-haelt-$tag', z.ausschnitt);
      if (tag == 'wiese') {
        await b.speichere(tester, 'la-b3-haelt-wie-mockup', z.wieMockup);
      }
    });
  }

  testWidgets('LA-32: die letzten 300 ms: Licht weg, der Nebel steht', (
    tester,
  ) async {
    final z = await _starte(tester);
    await z.imHalt(300);
    final stand = z.g.session.fog.elapsed;
    while (z.l.haltRest > 0.15) {
      await _frames(tester, 1);
    }
    expect(z.l.haeltNebel, isTrue);
    expect(z.g.session.fog.elapsed, stand);
    final b = await z.bild();
    var hell = 0;
    for (var u = -10; u <= 10; u++) {
      for (var y = z.linie - 40; y < z.linie - 8; y++) {
        if ([_gold, _licht].contains(b.farbe(z.cx + u, y))) hell++;
      }
    }
    // Einzelne Pixel derselben Farbe gehören zu Spur und Glühwürmchen.
    expect(hell, lessThan(12), reason: 'kein Lichtkreis, keine Glocke');
    expect(b.farbe(z.ort.dx + 3, z.ort.dy + 7), hex('#ff9a5c'));
    await b.speichere(tester, 'la-b3-letzte-300ms-wiese', z.ausschnitt);
  });

  testWidgets('LA-33: „Animationen entfernen“: gleich im ersten Bild ganz', (
    tester,
  ) async {
    animationenAusOverride = true;
    final z = await _starte(tester);
    await z.imHalt(0);
    expect(z.l.haltMs, lessThan(17));
    final b = await z.bild();
    z.pruefeHalt(b);
    await b.speichere(tester, 'la-b3-ruhig-wiese', z.ausschnitt);
  });

  testWidgets('LA-34: die Figur im Stau ist über der Haltelinie ganz zu sehen', (
    tester,
  ) async {
    // Ein senkrechter Gang direkt neben der Kreuzung.
    late _Szene z;
    Cell? oben;
    for (var seed = 1; oben == null; seed++) {
      expect(seed, lessThan(40), reason: 'kein passendes Labyrinth');
      z = await _starte(tester, seed: seed, figurOben: false);
      final plan = z.g.session.plan, m = plan.maze;
      for (final seite in [Direction.left, Direction.right]) {
        final n = Cell(z.kreuzung.x + seite.dx, z.kreuzung.y);
        if (n.x < 0 || n.x >= m.width || !m.isOpen(n, Direction.down)) continue;
        if (plan.crystals.contains(n) || n == m.torOben) continue;
        oben = n;
      }
    }
    final s = z.g.session;
    await z.imHalt(200);
    // Die Welt steht, die Figur steht 5 px über der Haltelinie im Gang.
    s.paused = true;
    s.mover
      ..cell = oben
      ..moving = Direction.down
      ..queued = null
      ..progress = 19 / 32;
    z.g.world.children
        .whereType<FirefliesComponent>()
        .single
        .removeFromParent();
    await _frames(tester, 300);
    expect(s.fog.covers(s.mover.y), isFalse);
    expect(z.l.zustand, LaternenZustand.haelt);

    final b = await z.bild();
    final figur = z.g.world.children.whereType<PlayerComponent>().single;
    final fx = figur.position.x.round(), fy = figur.position.y.round();
    expect(fy + 5, z.linie);

    // Links und rechts von ihr steht der Stau höher als ihre Mitte. Dort kann
    // auch Grummel sitzen, ebenfalls hinter ihr.
    final phasen = {
      // Körper, Bauch, Schatten, Umriss, Wangen, Mund.
      for (final f in [
        '#6b7599', '#9aa4c4', '#4f5878', '#2b2420', '#ff9f9f', '#5b2a3a', //
      ])
        hex(f),
      for (final p in nebelPhasen) ...[p.kante, p.fuellung, p.wirbel],
    };
    var nebelDaneben = 0;
    for (final x in [fx - 10, fx + 10]) {
      if (nebelVersatz(x - z.cx) > -6) continue;
      for (var y = z.linie - 4; y < z.linie; y++) {
        expect(phasen, contains(b.farbe(x, y)), reason: 'Stau bei $x, $y');
        nebelDaneben++;
      }
    }
    expect(nebelDaneben, greaterThan(0));

    /// Sprite-Pixel über der Haltelinie: (alle, davon falsch, im Stau).
    (int, int, int) pixel(bool flip, int bob) {
      final sp = figur.sprite;
      var alle = 0, falsch = 0, imStau = 0;
      for (var r = 0; r < sp.rows.length; r++) {
        for (var c = 0; c < sp.rows[r].length; c++) {
          final soll = sp.pal[sp.rows[r][c]];
          final y = fy - 9 - bob + r;
          if (soll == null || y >= z.linie) continue;
          final x = fx - 8 + (flip ? sp.width - 1 - c : c);
          alle++;
          if (y >= z.linie + nebelVersatz(x - z.cx) - 1) imStau++;
          if (b.farbe(x, y) != soll) falsch++;
        }
      }
      return (alle, falsch, imStau);
    }

    final lagen = [
      for (final flip in [false, true])
        for (final bob in [0, 1]) pixel(flip, bob),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final (alle, falsch, imStau) = lagen.first;
    // ignore: avoid_print
    print(
      'LA-34: $alle Pixel über der Haltelinie, $imStau im Stau, $falsch verdeckt',
    );
    expect(falsch, 0);
    expect(imStau, greaterThan(30));
    await b.speichere(tester, 'la-b3-figur-im-stau', z.ausschnitt);
  });
}
