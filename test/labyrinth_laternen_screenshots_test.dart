@Tags(['screenshot'])
library;

// Bilder der Wege-Laterne (UX-Spec 11.3, Design-Spec 1.6). Ausgabe nach
// `build/screenshots/la-b2-*.png`, je Zustand ein Ausschnitt um die Kreuzung
// und das ganze Handy-Bild.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/laternen.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';
import 'helpers/spiel_bild.dart';

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  for (final (level, tag) in [(2, 'wiese'), (13, 'suesswald')]) {
    testWidgets('Laterne aus, an, im Halt, glimmt: $tag', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: DreamfallApp(
            seed: 3,
            startLevel: level,
            setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
          ),
        ),
      );
      await _frames(tester, 30);
      final g = tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
      final s = g.session, l = s.laternen.first;
      final k = l.laterne.kreuzung;
      final ort = laternenOrt(g.layout, l.laterne);
      final mitte = g.layout.cellCenter(k.x.toDouble(), k.y.toDouble());
      final ausschnitt = Rect.fromCenter(
        center: mitte,
        width: 112,
        height: 112,
      );

      Future<SpielBild> bild() => SpielBild.von(tester, g, key);

      /// Glas (Zeile 5 des Sprites, linke Spalte) und Flammenkern oder Docht.
      Color glas(SpielBild b) => b.farbe(ort.dx + 2, ort.dy + 5);
      Color docht(SpielBild b) => b.farbe(ort.dx + 3, ort.dy + 6);
      int licht(SpielBild b) => [
        for (var y = -7; y <= 7; y++)
          for (var x = -7; x <= 7; x++)
            if (b.farbe(mitte.dx + x, mitte.dy + y) == hex('#fff6c2')) 1,
      ].length;

      /// Oberkante des Nebels in der Spalte der Kreuzung (sein Umriss).
      int nebelkante(SpielBild b) {
        for (var y = -20; y < 60; y++) {
          if (b.farbe(mitte.dx, mitte.dy + y) == hex('#4a2f1b')) return y;
        }
        fail('keine Nebelkante im Bild');
      }

      final zucker = tag == 'suesswald';
      final dunkel = hex(zucker ? '#2b1c12' : '#8f857a');
      final gold = hex('#ffd25e');

      // Aus: Die Figur steht ein Feld neben der Kreuzung.
      final (von, richtung) = zugang(s, l);
      stelle(s, von);
      await _frames(tester, 100);
      final aus = await bild();
      expect(glas(aus), dunkel);
      expect(docht(aus), dunkel);
      await aus.speichere(tester, 'la-b2-laterne-aus-$tag', ausschnitt);

      // An: Die Figur steht auf der Kreuzung.
      g.steer(richtung);
      while (l.zustand == LaternenZustand.aus) {
        await _frames(tester, 1);
      }
      stelle(s, k);
      await _frames(tester, 40);
      expect(l.zustand, LaternenZustand.brennt);
      final an = await bild();
      expect(glas(an), gold);
      expect(docht(an), hex('#ffffff'));
      await an.speichere(tester, 'la-b2-laterne-an-$tag', ausschnitt);
      if (zucker) return;

      // Im Halt: Das Kind ist zwei Felder weiter oben, der Nebel steht.
      final weg = s.plan.maze.shortestPath(k, s.plan.maze.exit);
      stelle(s, weg.firstWhere((c) => c.y >= k.y + 2));
      nebelAuf(s, k.y - 0.7);
      await _frames(tester, 60);
      while (!l.haeltNebel) {
        await _frames(tester, 1);
      }
      await _frames(tester, 20);
      expect(l.zustand, LaternenZustand.haelt);
      final halt = await bild();
      expect(glas(halt), gold);
      expect(licht(halt), greaterThan(60), reason: 'Lichtkreis zu sehen');
      final hub = LaternenAnsicht.von(l, ruhig: false).funkeHub!;
      expect(
        halt.farbe(ort.dx + 3, ort.dy - 2 - hub),
        hex('#fff6c2'),
        reason: 'Funkel-Kreuz über dem Knauf',
      );
      final kante = nebelkante(halt);
      expect(kante, inInclusiveRange(24 - 7, 24 + 5));
      await halt.speichere(tester, 'la-b2-laterne-haelt-$tag', ausschnitt);
      for (var i = 0; i < 5; i++) {
        await _frames(tester, 20);
        expect(nebelkante(await bild()), kante, reason: 'die Kante steht');
      }

      // Glimmt: gleich nach dem Halt, die Laterne ist noch zu sehen.
      while (l.haeltNebel) {
        await _frames(tester, 1, 50);
      }
      await _frames(tester, 20);
      expect(l.zustand, LaternenZustand.glimmt);
      final glimmt = await bild();
      expect(glas(glimmt), dunkel);
      expect(
        glimmt.farbe(ort.dx + 3, ort.dy + 7),
        hex('#ff9a5c'),
        reason: 'Glutpunkt',
      );
      // Einzelne Pixel derselben Farbe gehören zu Spur und Glühwürmchen.
      expect(licht(glimmt), lessThan(8), reason: 'kein Lichtkreis');
      await glimmt.speichere(tester, 'la-b2-laterne-glimmt-$tag', ausschnitt);
    });
  }
}
