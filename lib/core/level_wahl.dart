import 'dart:math';

import 'package:dreamfall/core/level_plan.dart';

/// So viele Level-Seeds probiert [waehleLevelPlan] höchstens.
const maxLevelVersuche = 8;

const _salzWahl = 0x2c1b3c6d;

/// Plan für ein neues Level: der erste, in dem alle Dinge der Aufgaben im
/// Labyrinth Platz haben. Klappt das in [maxLevelVersuche] Versuchen nicht,
/// gilt der Versuch mit den wenigsten fehlenden Dingen, bei Gleichstand der
/// frühere. Die Folge der Seeds hängt nur von [ersterSeed] ab, der auch der
/// erste Versuch ist. Der gewählte Seed steht in [LevelPlan.seed].
LevelPlan waehleLevelPlan({
  required int ersterSeed,
  required LevelPlan Function(int seed) erzeuge,
}) {
  var bester = erzeuge(ersterSeed);
  final rng = Random(ersterSeed ^ _salzWahl);
  for (var v = 1; v < maxLevelVersuche && bester.fehlendeDinge > 0; v++) {
    final plan = erzeuge(rng.nextInt(1 << 31));
    if (plan.fehlendeDinge < bester.fehlendeDinge) bester = plan;
  }
  return bester;
}
