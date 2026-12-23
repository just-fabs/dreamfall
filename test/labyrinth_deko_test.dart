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

  test('LA-17: placeDecor setzt kein „sheep“ mehr (16 Level × 100 Seeds)', () {
    final jeWelt = <DreamWorld, Set<String>>{};
    for (var level = 1; level <= 16; level++) {
      final welt = DreamWorld.forLevel(level);
      for (var s = 0; s < 100; s++) {
        final plan = LevelPlan.generate(level: level, seed: s * 7919 + 13);
        final decor = placeDecor(WorldLayout(plan.maze), plan, welt);
        (jeWelt[welt] ??= {}).addAll([for (final d in decor) d.type]);
      }
    }
    expect(jeWelt[DreamWorld.wolkenwiese], {'pond', 'mush', 'flowers'});
    expect(jeWelt[DreamWorld.spielzimmer], {'teddy', 'ball', 'blocks'});
    for (final typen in jeWelt.values) {
      expect(typen, isNot(contains('sheep')));
    }
  });

  test('LA-40: Deko weicht Schäfchen, Versteck und Laternen-Kreuzungen aus '
      '(16 Level × 100 Seeds)', () {
    for (var level = 1; level <= 16; level++) {
      for (var s = 0; s < 100; s++) {
        final plan = LevelPlan.generate(level: level, seed: s * 7919 + 13);
        final l = WorldLayout(plan.maze);
        final decor = placeDecor(l, plan, DreamWorld.forLevel(level));
        final belegt = {for (final d in decor) (d.r, d.c)};
        for (final c in [
          ...plan.schaefchen,
          ?plan.versteck,
          for (final laterne in plan.laternen) laterne.kreuzung,
        ]) {
          expect(
            belegt.contains(l.cellTile(c)),
            isFalse,
            reason: 'Level $level, Seed $s, Platz $c',
          );
        }
      }
    }
  });
}
