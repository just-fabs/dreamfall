import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/versteck.dart';
import 'package:dreamfall/game/versteck_fund.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/versteck.dart';
import 'helpers/versteck_augen.dart';
import 'helpers/versteck_fund.dart';

/// Grummels Blick im Versteck und beim Finden (Design-Spec 1.7).

/// Prüft die Augen im gezeichneten Bild gegen [raster].
Future<void> _pruefe(LevelSession s, List<String> raster, String wo) async {
  final layout = WorldLayout(s.plan.maze), v = s.versteck;
  final stufe = stufeFuerLevel(s.plan.level);
  final r0 = spriteRadius(groesseImLevel(stufe, 1));
  final (x, lugt) = versteckOrt(layout, s.plan.versteck!, r0);
  final hub = v.gefunden
      ? FundAnsicht.bei(v.fundMs, kleiner: 0, ruhig: s.animationenAus).hub
      : 0;
  final bild = await Pixel.von(
    Rect.fromCenter(center: Offset(x + 0.0, lugt + 0.0), width: 60, height: 60),
    (c) {
      VersteckComponent(s, layout, stufe: stufe).render(c);
      VersteckFundComponent(
        s,
        layout,
        stufe: stufe,
        phaseAn: (_, _) => nebelPhasen.first,
      ).render(c);
    },
  );
  pruefeAugen(
    (dx, dy) => bild.farbe(x + dx, lugt - hub + dy),
    raster,
    stufe: stufe,
    wo: 'Level ${s.plan.level}, $wo,',
  );
}

void main() {
  for (final ruhig in [false, true]) {
    test('N1-3: Level 11 bis 14, im Versteck und beim Finden derselbe Blick, '
        '„Animationen entfernen“ $ruhig', () async {
      for (var level = 11; level <= 14; level++) {
        final s = versteckt(plaeneMitVersteck(level).first, ruhig: ruhig);
        // Ruhig, Ohren hoch, wieder ruhig.
        for (final ms in [100.0, 2300.0, 2700.0]) {
          s.versteck.weiter(ms - s.versteck.ms);
          await _pruefe(s, augenNeu, 'im Versteck $ms ms');
        }
        finde(s);
        for (final ms in [
          0.0,
          100.0,
          199.0,
          if (ruhig) 350.0,
          if (!ruhig) ...[500.0, 600.0, 799.0],
        ]) {
          s.versteck.weiter(ms - s.versteck.fundMs);
          await _pruefe(s, augenNeu, 'gefunden $ms ms');
        }
      }
    });
  }

  test('N1-3: Level 5 bis 10, auf Radius 7 geschrumpft behält er die '
      'bisherigen Augen', () async {
    for (var level = 5; level <= 10; level++) {
      final s = versteckt(plaeneMitVersteck(level).first);
      finde(s);
      for (final ms in [1000.0, 1090.0]) {
        s.versteck.weiter(ms - s.versteck.fundMs);
        await _pruefe(s, augenBisher, 'gefunden $ms ms');
      }
    }
  });

  test('N1-4: Radius 7 hat er im Versteck nur in Level 11 bis 14 mit einem '
      'gelösten Rätsel', () {
    final sieben = <(int, int)>{};
    for (var level = 1; level <= 16; level++) {
      final plan = LevelPlan.generate(level: level, seed: 1);
      final zeile = <int>[];
      for (var n = 0; n <= plan.crystals.length; n++) {
        final s = LevelSession(plan)..solved.addAll(plan.crystals.take(n));
        final r = VersteckComponent(
          s,
          WorldLayout(plan.maze),
          stufe: stufeFuerLevel(level),
        ).radius;
        zeile.add(r);
        if (r == 7) sieben.add((level, n));
      }
      debugPrint('Level $level, Radius bei 0, 1, 2 … gelösten: $zeile');
    }
    expect(sieben, {(11, 1), (12, 1), (13, 1), (14, 1)});
  });
}
