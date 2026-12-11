import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/game/world.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('L2-12: placeDecor liefert in keiner Welt mehr „star“', () {
    final typen = <String>{};
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 30; s++) {
        final plan = LevelPlan.generate(level: level, seed: s * 7919 + 13);
        final l = WorldLayout(plan.maze);
        final decor = placeDecor(l, plan, DreamWorld.forLevel(level));
        for (final d in decor) {
          typen.add(d.type);
          expect(d.type, isNot('star'), reason: 'Level $level, Seed $s');
        }
      }
    }
    // Wiese → flowers, Spielzimmer → blocks sind da.
    expect(typen, containsAll(['flowers', 'blocks']));
  });

  test('Deko weicht den Sternchen aus (Sternchen zuerst)', () {
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 30; s++) {
        final plan = LevelPlan.generate(level: level, seed: s * 7919 + 13);
        final l = WorldLayout(plan.maze);
        final decor = placeDecor(l, plan, DreamWorld.forLevel(level));
        final belegt = {for (final d in decor) (d.r, d.c)};
        for (final c in plan.sternchen) {
          expect(
            belegt.contains(l.cellTile(c)),
            isFalse,
            reason: 'Level $level, Seed $s, Sternchen $c',
          );
        }
      }
    }
  });
}
