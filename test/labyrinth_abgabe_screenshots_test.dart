@Tags(['screenshot'])
library;

// Bilder der Abgabe am Tor (UX-Spec 11.2, Design-Spec 1.5 und 1.9). Ausgabe
// nach `build/screenshots/la-b6-*.png`, je ein Ausschnitt und das ganze
// Handy-Bild.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/bett_sprite.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/schaf_sprite.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/pixel/tor_sprites.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf;
import 'helpers/schaefchen.dart';
import 'helpers/spiel_bild.dart';

typedef _Pixel = Map<(int, int), Color>;

class _Szene {
  _Szene(this.tester, this.g, this.key);

  final WidgetTester tester;
  final DreamfallGame g;
  final GlobalKey key;

  LevelSession get s => g.session;
  Offset get bett => g.layout.bettOrt!;

  Future<void> frames(int n, [int ms = 16]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<SpielBild> bild() => SpielBild.von(tester, g, key);

  Rect get ausschnitt => Rect.fromCenter(
    center: bett + const Offset(20, 0),
    width: 128,
    height: 96,
  );

  /// Stellt die Kette vors Tor, der Nebel steht drei Reihen darunter. Wartet,
  /// bis die Kamera da ist.
  Future<void> vorsTor({int? anzahl}) async {
    kommVorsTor(s, anzahl: anzahl);
    if (anzahl == 0) {
      // Ohne Schäfchen misst der Begleiter an den gezeichneten Bildern.
      final m = s.plan.maze, vor = m.torUnten!;
      final weg = m.distancesFrom(vor).entries;
      final ziel = weg.firstWhere((e) => e.value == 2 && e.key.y < vor.y + 1);
      for (final c in [ziel.key, vor]) {
        while (s.mover.cell != c || s.mover.isMoving) {
          if (s.mover.cell == c) s.mover.moving = null;
          wischeNach(s, c);
          await frames(1);
        }
      }
    }
    nebelAuf(s, s.plan.maze.torUnten!.y - 2.6);
    s.paused = true;
    await frames(80, 100);
    s.paused = false;
  }

  /// Läuft durchs Tor, bis [ms] nach der Abgabe.
  Future<void> abgabe(double ms) async {
    final m = s.plan.maze;
    if (s.herde.abgaben.isEmpty) s.steer(richtung(m.torUnten!, m.torOben!));
    while (s.herde.abgaben.isEmpty || s.herde.abgaben.single.ms < ms) {
      await frames(1, 10);
    }
  }

  /// Sichtbare Pixel der beiden Schäfchen im Bett samt Rand.
  _Pixel imBett() {
    final p = <(int, int), Color>{};
    void lege(PixelSprite sprite, Offset o) {
      for (final (y, zeile) in sprite.rows.indexed) {
        for (var x = 0; x < zeile.length; x++) {
          final f = sprite.pal[zeile[x]];
          if (f != null) p[(o.dx.toInt() + x, o.dy.toInt() + y)] = f;
        }
      }
    }

    lege(bettSprite(g.dreamWorld), bett);
    final drin = [
      for (final k in s.herde.staende)
        if (k.zustand == SchafZustand.imBett) k,
    ]..sort((a, b) => b.bettPlatz! - a.bettPlatz!);
    for (final k in drin) {
      final sprite = schafSprite(
        SchafAnsicht.von(k, s.herde.schlafMs, ruhig: false).bild,
      );
      final versatz = bettVersatz(s, k);
      lege(sprite, bett + versatz + Offset(0, 10.0 - sprite.height));
    }
    if (drin.isNotEmpty) {
      lege(bettSprite(g.dreamWorld, nurRand: true), bett + const Offset(0, 5));
    }
    return p;
  }
}

double _sichtbar(SpielBild b, _Pixel p) =>
    p.entries.where((e) => b.farbe(e.key.$1, e.key.$2) == e.value).length /
    p.length;

_Pixel _sprite(PixelSprite sprite, Offset o, {bool links = false}) => {
  for (final (y, zeile) in sprite.rows.indexed)
    for (var x = 0; x < zeile.length; x++)
      (o.dx.toInt() + (links ? sprite.width - 1 - x : x), o.dy.toInt() + y):
          ?sprite.pal[zeile[x]],
};

Future<_Szene> _starte(
  WidgetTester tester,
  int level, {
  bool Function(int spalte, int letzte)? tor,
  bool wegAmBettVorbei = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  for (var seed = 1; seed < 80; seed++) {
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
    final g = tester
        .widget<GameWidget<DreamfallGame>>(
          find.byType(GameWidget<DreamfallGame>),
        )
        .game!;
    final szene = _Szene(tester, g, key);
    await szene.frames(10);
    final l = g.layout, m = g.session.plan.maze;
    // Sonst liefe die Figur nach dem Tor über das Bett und verdeckte es.
    if (wegAmBettVorbei &&
        m.isOpen(m.torOben!, l.bettRechts ? Direction.right : Direction.left)) {
      continue;
    }
    if (freieSchafe(g.session.plan, level < 7 ? 1 : 2) &&
        (tor?.call(l.torKachel!.$2, l.cols - 2) ?? true)) {
      return szene;
    }
  }
  throw StateError('kein Seed für Level $level');
}

/// Zahl der Licht-Pixel im Ring; prüft nebenbei, dass Laterne und Schäfchen
/// frei bleiben.
int _ring(_Szene z, SpielBild b) {
  final l = z.g.layout;
  final (r, c) = l.pfosten[l.bettRechts ? 1 : 0];
  final laterne = _sprite(
    PixelSprite(laterneRaster, laterneAn),
    Offset(l.tileX(c) + 5, l.tileY(r) + 1),
  );
  expect(_sichtbar(b, laterne), 1, reason: 'Laterne ganz zu sehen');
  final mitte = z.bett + const Offset(9, 1);
  var n = 0;
  for (var y = -16; y <= 16; y++) {
    for (var x = -20; x <= 20; x++) {
      final q = x * x / 400 + y * y / 256, innen = x * x / 169 + y * y / 81;
      if (q >= 1 || innen < 1) continue;
      final f = b.farbe(mitte.dx + x, mitte.dy + y);
      if (f == hex('#ffd25e') || f == hex('#fff6c2')) n++;
    }
  }
  return n;
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('LA-08, LA-09, LA-80: Abgabe bei 300, 600 und 1000 ms', (
    tester,
  ) async {
    final z = await _starte(tester, 7, tor: (c, letzte) => c > 1);
    final s = z.s;
    await z.vorsTor();

    await z.abgabe(300);
    var b = await z.bild();
    for (final k in s.herde.staende) {
      expect((k.zustand, k.abgesprungen), (SchafZustand.wirdAbgegeben, true));
    }
    final eins = s.herde.staende.firstWhere((k) => k.bettPlatz == 0);
    final (o, links) = sprungOrt(z.g.layout, s, eins);
    expect(
      _sichtbar(b, _sprite(schafSprite(SchafBild.steht), o, links: links)),
      greaterThan(0.95),
    );
    await b.speichere(tester, 'la-b6-abgabe-300', z.ausschnitt);

    await z.abgabe(600);
    b = await z.bild();
    expect(_sichtbar(b, z.imBett()), greaterThan(0.95));
    // Stern 1 ist oben, Stern 2 kommt erst bei 700 ms.
    final hub = (4 * (1 - (1 - 50 / 150) * (1 - 50 / 150))).round();
    final stern = z.bett + Offset(0, -13.0 - hub);
    expect(_sichtbar(b, _sprite(sternchenSprite, stern)), greaterThan(0.95));
    await b.speichere(tester, 'la-b6-abgabe-600', z.ausschnitt);

    await z.abgabe(800);
    b = await z.bild();
    for (final d in const [Offset(0, -17), Offset(11, -19)]) {
      expect(
        _sichtbar(b, _sprite(sternchenSprite, z.bett + d)),
        greaterThan(0.95),
      );
    }
    await b.speichere(tester, 'la-b6-abgabe-800', z.ausschnitt);
    final ohne = _ring(z, b);

    final nebel = s.fog.edge;
    await z.abgabe(1000);
    b = await z.bild();
    expect(nebel - s.fog.edge, closeTo(1, 0.1), reason: 'eine Reihe zurück');
    expect(z.g.hud.value.fluege, hasLength(2));
    expect(_sichtbar(b, z.imBett()), greaterThan(0.95));
    final voll = _ring(z, b) - ohne;
    expect(voll, greaterThan(150));
    await b.speichere(tester, 'la-b6-abgabe-1000', z.ausschnitt);

    await z.abgabe(1350);
    final halb = _ring(z, await z.bild()) - ohne;
    expect(halb, inInclusiveRange(voll * 0.4, voll * 0.75));

    await z.abgabe(1450);
    b = await z.bild();
    expect(z.g.hud.value.sterne, 2);
    await b.speichere(tester, 'la-b6-abgabe-1450', z.ausschnitt);
  });

  for (final (level, tag) in [
    (3, 'wiese'),
    (7, 'spielzimmer'),
    (9, 'unterwasser'),
    (13, 'suesswald'),
  ]) {
    testWidgets('Bett leer: $tag', (tester) async {
      final z = await _starte(tester, level, tor: (c, letzte) => c > 1);
      await z.vorsTor(anzahl: 0);
      final leer = await z.bild();
      // Ein Glühwürmchen darf davor fliegen.
      expect(_sichtbar(leer, z.imBett()), greaterThan(0.95));
      await leer.speichere(tester, 'la-b6-bett-leer-$tag', z.ausschnitt);
    });

    testWidgets('Schäfchen im Bett: $tag', (tester) async {
      final z = await _starte(
        tester,
        level,
        tor: (c, letzte) => c > 1,
        wegAmBettVorbei: true,
      );
      await z.vorsTor();
      await z.abgabe(1800);
      final b = await z.bild();
      expect(_sichtbar(b, z.imBett()), greaterThan(0.95));
      await b.speichere(tester, 'la-b6-bett-voll-$tag', z.ausschnitt);
    });
  }

  testWidgets('Rand-Tor links: Das Bett liegt rechts, die Schäfchen schauen '
      'nach rechts', (tester) async {
    final z = await _starte(tester, 7, tor: (c, letzte) => c == 1);
    expect(z.g.layout.bettRechts, isTrue);
    await z.vorsTor();
    var b = await z.bild();
    expect(_sichtbar(b, z.imBett()), greaterThan(0.95));
    await b.speichere(tester, 'la-b6-rand-tor-leer', z.ausschnitt);
    await z.abgabe(300);
    for (final k in z.s.herde.staende) {
      expect(sprungOrt(z.g.layout, z.s, k).$2, isFalse, reason: 'nach rechts');
    }
    await (await z.bild()).speichere(
      tester,
      'la-b6-rand-tor-300',
      z.ausschnitt,
    );
    await z.abgabe(1000);
    b = await z.bild();
    expect(_sichtbar(b, z.imBett()), greaterThan(0.95));
    expect(_ring(z, b), greaterThan(150));
    await b.speichere(tester, 'la-b6-rand-tor-1000', z.ausschnitt);
  });

  testWidgets('Tor am rechten Rand: Das Bett liegt links', (tester) async {
    final z = await _starte(tester, 7, tor: (c, letzte) => c == letzte);
    expect(z.g.layout.bettRechts, isFalse);
    await z.vorsTor();
    await z.abgabe(1800);
    final b = await z.bild();
    expect(_sichtbar(b, z.imBett()), greaterThan(0.95));
    await b.speichere(tester, 'la-b6-tor-rechts', z.ausschnitt);
  });
}
