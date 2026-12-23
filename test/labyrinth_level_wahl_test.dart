import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_wahl.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/maze_lagen.dart' show messSeed;
import 'helpers/profile_rig.dart' as rig;

/// Wahl des Level-Seeds: Ein neues Level zieht neu, bis Schäfchen, Laternen
/// und Versteck Platz haben.

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

(int, String) _bild(LevelPlan p) => (
  p.seed,
  '${p.route} ${p.crystals} ${p.sternchen} ${p.schaefchen} ${p.versteck} '
      '${p.laternen}',
);

/// Echte Pläne aus Level 4, sortiert nach der Zahl fehlender Dinge.
final Map<int, List<LevelPlan>> _nachFehlend = () {
  final m = <int, List<LevelPlan>>{};
  for (var s = 0; s < 200; s++) {
    final p = LevelPlan.generate(level: 4, seed: messSeed(s));
    (m[p.fehlendeDinge] ??= []).add(p);
  }
  return m;
}();

/// Erster Seed, dessen Level 4 nicht alle Dinge unterbringt.
final int _seedMitNeuerWahl = () {
  for (var s = 1; ; s++) {
    final p = LevelPlan.generate(level: 4, seed: Random(s).nextInt(1 << 31));
    if (p.fehlendeDinge > 0) return s;
  }
}();

void main() {
  test('Alles da: Der erste Seed gilt, es gibt nur einen Versuch', () {
    final voll = _nachFehlend[0]!.first;
    final seeds = <int>[];
    final p = waehleLevelPlan(
      ersterSeed: 42,
      erzeuge: (s) {
        seeds.add(s);
        return voll;
      },
    );
    expect(p, same(voll));
    expect(seeds, [42]);
  });

  test('Etwas fehlt: neu ziehen, bis alles da ist', () {
    final folge = [..._nachFehlend[1]!.take(3), _nachFehlend[0]!.first];
    var i = 0;
    final p = waehleLevelPlan(ersterSeed: 42, erzeuge: (_) => folge[i++]);
    expect(p, same(folge.last));
    expect(i, 4);
  });

  test('Nie alles da: nach 8 Versuchen der mit den wenigsten fehlenden '
      'Dingen, bei Gleichstand der frühere', () {
    // Die Pläne dürfen aus verschiedenen Leveln stammen, hier zählt nur
    // [LevelPlan.fehlendeDinge].
    final eins = _nachFehlend[1]!;
    final zwei = _mitZweiFehlenden();
    final folge = [zwei, zwei, eins[0], zwei, eins[1], eins[2], zwei, eins[3]];
    var i = 0;
    final p = waehleLevelPlan(ersterSeed: 42, erzeuge: (_) => folge[i++]);
    expect(i, 8);
    expect(p, same(eins[0]));
  });

  test('Die Folge der Seeds hängt nur vom ersten Seed ab', () {
    List<int> folge(int erster) {
      final seeds = <int>[];
      waehleLevelPlan(
        ersterSeed: erster,
        erzeuge: (s) {
          seeds.add(s);
          return _nachFehlend[1]!.first;
        },
      );
      return seeds;
    }

    expect(folge(42), folge(42));
    expect(folge(42).toSet(), hasLength(8));
    expect(folge(42).skip(1), isNot(folge(43).skip(1)));
  });

  test('16 Level × 100 Seeds: nach der Wahl fast immer alles da', () {
    // ignore: avoid_print
    void zeile(String s) => print(s);
    zeile(
      '| Level | 1. Versuch | nach der Wahl | Versuche Mittel | '
      'Versuche max | Dauer Mittel ms | Dauer max ms |',
    );
    zeile('| --- | --- | --- | --- | --- | --- | --- |');
    final schlecht = <String>[];
    for (var level = 1; level <= 16; level++) {
      var sofort = 0, voll = 0, versuche = 0, meiste = 0;
      final ms = <double>[];
      for (var s = 0; s < 100; s++) {
        var n = 0;
        final uhr = Stopwatch()..start();
        final p = waehleLevelPlan(
          ersterSeed: messSeed(s),
          erzeuge: (seed) {
            n++;
            return LevelPlan.generate(level: level, seed: seed);
          },
        );
        ms.add(uhr.elapsedMicroseconds / 1000);
        if (p.fehlendeDinge == 0) voll++;
        if (n == 1) sofort++;
        versuche += n;
        meiste = max(meiste, n);
      }
      zeile(
        '| $level | $sofort % | $voll % | ${versuche / 100} | $meiste | '
        '${(ms.reduce((a, b) => a + b) / 100).toStringAsFixed(1)} | '
        '${ms.reduce(max).toStringAsFixed(1)} |',
      );
      if (voll < 98) schlecht.add('Level $level: $voll %');
    }
    expect(schlecht, isEmpty);
  });

  for (final level in [4, 7, 13]) {
    testWidgets('Level $level im Spiel: gewählter Plan, gleicher erster Seed '
        'gibt dasselbe Level, „eingeholt“ behält alles', (tester) async {
      Sfx.out = SilentAudio();
      rig.setView(tester);
      var neuGezogen = 0;
      for (var seed = 1; seed <= 12; seed++) {
        Future<LevelPlan> starte(String wann) async {
          await tester.pumpWidget(
            DreamfallApp(
              key: ValueKey('$seed-$wann'),
              seed: seed,
              startLevel: level,
              setup: const PlayerSetup(name: 'Mira', albtraumName: 'Wusel'),
            ),
          );
          await tester.pump(const Duration(milliseconds: 100));
          return _spiel(tester).session.plan;
        }

        final plan = await starte('a');
        expect(plan.fehlendeDinge, 0, reason: 'Seed $seed');
        if (plan.seed != Random(seed).nextInt(1 << 31)) neuGezogen++;

        final game = _spiel(tester)..restartLevel();
        await tester.pump(const Duration(milliseconds: 16));
        expect(game.session.plan, isNot(same(plan)));
        expect(_bild(game.session.plan), _bild(plan), reason: 'Seed $seed');

        expect(_bild(await starte('b')), _bild(plan), reason: 'Seed $seed');
      }
      expect(neuGezogen, greaterThan(0), reason: 'Vorbedingung');
    });
  }

  testWidgets('Gleicher erster Seed gibt dasselbe Level, auch in einem neuen '
      'Spiel nach „Zum Start“', (tester) async {
    Sfx.out = SilentAudio();
    rig.setView(tester);
    // Mit diesem ersten Seed zieht Level 4 neu.
    await tester.pumpWidget(
      DreamfallApp(
        seed: _seedMitNeuerWahl,
        repository: rig.repoMit([rig.testProfil(naechstesLevel: 4)]),
      ),
    );
    await rig.frames(tester, 20);
    Future<DreamfallGame> hinein() async {
      await rig.tapText(tester, 'Mira');
      await rig.tapText(tester, 'Weiter träumen', nach: 30);
      return _spiel(tester);
    }

    final erstes = await hinein();
    final plan = erstes.session.plan;
    expect(plan.level, 4);
    expect(plan.fehlendeDinge, 0);
    expect(plan.seed, isNot(Random(_seedMitNeuerWahl).nextInt(1 << 31)));

    await tester.binding.handlePopRoute();
    await rig.frames(tester, 5);
    await rig.tapText(tester, 'Zum Start');
    final zweites = await hinein();
    expect(zweites, isNot(same(erstes)));
    expect(_bild(zweites.session.plan), _bild(plan));
  });
}

LevelPlan _mitZweiFehlenden() {
  for (var s = 0; ; s++) {
    for (final level in [3, 4, 7, 13]) {
      final p = LevelPlan.generate(level: level, seed: s);
      if (p.fehlendeDinge >= 2) return p;
    }
  }
}
