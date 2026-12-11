import 'dart:math';

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('L2-25: Ziel, Spalte „Stufe 2 (ohne Tor)“', () {
    const k1 = Cell(0, 3);
    const k2 = Cell(2, 9);
    const tuer = Cell(1, 12);

    WegweiserZiel ziel(Set<Cell> geloest) =>
        wegweiserZiel(kristalle: [k1, k2], geloest: geloest, tuer: tuer);

    test('kein Rätsel gelöst → Kristall 1', () {
      final z = ziel({});
      expect(z.art, WegweiserArt.kristall);
      expect(z.zelle, k1);
      expect(z.kristallNr, 1);
    });

    test('Rätsel 1 gelöst → Kristall 2', () {
      final z = ziel({k1});
      expect(z.art, WegweiserArt.kristall);
      expect(z.zelle, k2);
      expect(z.kristallNr, 2);
    });

    test('beide gelöst → Tür', () {
      final z = ziel({k1, k2});
      expect(z.art, WegweiserArt.tuer);
      expect(z.zelle, tuer);
      expect(z.kristallNr, isNull);
    });

    test('nur Kristall 2 gelöst → weiter Kristall 1', () {
      expect(ziel({k2}).zelle, k1);
    });

    test('gilt für echte Pläne; ein Sternchen ist nie das Ziel', () {
      for (var level = 1; level <= 16; level++) {
        final p = LevelPlan.generate(level: level, seed: level * 7919 + 13);
        final z0 = wegweiserZiel(
          kristalle: p.crystals,
          geloest: {},
          tuer: p.maze.exit,
        );
        final z1 = wegweiserZiel(
          kristalle: p.crystals,
          geloest: {p.crystals[0]},
          tuer: p.maze.exit,
        );
        final z2 = wegweiserZiel(
          kristalle: p.crystals,
          geloest: p.crystals.toSet(),
          tuer: p.maze.exit,
        );
        expect(
          [z0.zelle, z1.zelle, z2.zelle],
          [p.crystals[0], p.crystals[1], p.maze.exit],
        );
        for (final z in [z0, z1, z2]) {
          expect(p.sternchen, isNot(contains(z.zelle)));
        }
      }
    });
  });

  group('L2-25: 8 Himmelsrichtungen', () {
    Himmelsrichtung? r(double dx, double dy) =>
        wegweiserRichtung(5, 5, 5 + dx, 5 + dy);

    test('acht Hauptrichtungen (y wächst nach oben)', () {
      expect(r(0, 3), Himmelsrichtung.nord);
      expect(r(2, 2), Himmelsrichtung.nordost);
      expect(r(3, 0), Himmelsrichtung.ost);
      expect(r(2, -2), Himmelsrichtung.suedost);
      expect(r(0, -3), Himmelsrichtung.sued);
      expect(r(-2, -2), Himmelsrichtung.suedwest);
      expect(r(-3, 0), Himmelsrichtung.west);
      expect(r(-2, 2), Himmelsrichtung.nordwest);
    });

    test('rundet auf 45°', () {
      expect(r(1, 10), Himmelsrichtung.nord); // ≈ 5,7°
      expect(r(10, 1), Himmelsrichtung.ost);
      expect(r(10, 5), Himmelsrichtung.nordost); // ≈ 63° → 45° (< 67,5°)
      expect(r(10, 3), Himmelsrichtung.ost); // ≈ 73° Peilung → 90°
      expect(r(-1, -10), Himmelsrichtung.sued);
      expect(r(-10, 4), Himmelsrichtung.west); // Peilung ≈ 292° → 270°
    });

    test('jede Richtung ist eine der 8, Winkel passen', () {
      for (var grad = 0; grad < 360; grad += 5) {
        final rad = grad * pi / 180;
        final x = 100 * sin(rad);
        final y = 100 * cos(rad);
        final d = wegweiserRichtung(0, 0, x, y)!;
        var diff = (d.winkel - grad).abs() % 360;
        if (diff > 180) diff = 360 - diff;
        expect(diff, lessThanOrEqualTo(22.5 + 1e-9), reason: 'Peilung $grad');
      }
      expect(Himmelsrichtung.values.length, 8);
    });

    test('gleicher Punkt: keine Richtung', () {
      expect(wegweiserRichtung(3, 4, 3, 4), isNull);
    });

    test('Labyrinth-Zellen: Ziel oberhalb liegt im Norden', () {
      expect(wegweiserRichtung(1, 0, 1, 9), Himmelsrichtung.nord);
    });
  });
}
