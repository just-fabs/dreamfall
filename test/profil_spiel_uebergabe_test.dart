import 'dart:convert';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// RN1-01: Die Übergabe Profil → Spiel (`mischSeed`, `durchlauf`,
/// `neueSpieleAb`) über `lib/main.dart` und `DreamfallGame` hat einen Test
/// über die echte App mit Fake-Speicher. Erwartet wird der Plan, den
/// `LevelPlan.typesForLevel` mit den Werten aus dem gespeicherten Profil
/// ergibt. Fehlt die Übergabe in `main.dart` oder im Spiel, fällt das Spiel auf
/// Standardwerte zurück und der Plan ist ein anderer.

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

List<MinigameType> _erwartet(Profil p, int level) => LevelPlan.typesForLevel(
  level,
  2,
  alter: p.alter,
  mischSeed: p.mischSeed,
  durchlauf: p.durchlauf,
  neueSpieleAb: p.neueSpieleAb,
);

/// Standardwerte (so spielt ein Spiel ohne Übergabe).
List<MinigameType> _standard(Profil p, int level) =>
    LevelPlan.typesForLevel(level, 2, alter: p.alter);

/// Profil mit eigenem `mischSeed` (der Test-Helfer setzt ihn nicht).
Profil _mitSeed(Profil p, int seed) =>
    Profil.fromJson({...p.toJson(), 'mischSeed': seed});

Future<List<MinigameType>> _insLevel(WidgetTester tester) async {
  await tapText(tester, 'Mira');
  await tapText(tester, 'Weiter träumen');
  await frames(tester, 30);
  return [..._game(tester).session.plan.puzzleTypes];
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  // Verschiedene mischSeed, damit ein Zufallstreffer mit den Standardwerten
  // den Test nicht durchrutschen lässt.
  const seeds = [4711, 123456789, 2024001];

  for (final seed in seeds) {
    final p = _mitSeed(
      testProfil(naechstesLevel: 3).copyWith(neueSpieleAb: 3),
      seed,
    );

    testWidgets(
      'a/b mischSeed $seed: Plan = typesForLevel mit den Profilwerten, '
      'ein neues Spiel auf Platz 2, nach „Zum Start“ derselbe',
      (tester) async {
        setView(tester);
        await tester.pumpWidget(
          DreamfallApp(seed: 3, repository: repoMit([p])),
        );
        await frames(tester, 20);
        final a = await _insLevel(tester);
        expect(_game(tester).level, 3);
        expect(a, _erwartet(p, 3));
        expect(a[1], isIn(neueSpieleImTopf), reason: 'Pflichtplatz 2');
        expect(a[0], isNot(isIn(neueSpieleImTopf)));
        expect(a.where(neueSpieleImTopf.contains).length, 1);

        // Zum Start und erneut starten: derselbe Plan.
        await tester.binding.handlePopRoute();
        await frames(tester, 5);
        await tapText(tester, 'Zum Start');
        final b = await _insLevel(tester);
        expect(b, a);
      },
    );
  }

  testWidgets('Die Profilwerte machen einen Unterschied (Plan ≠ Standard)', (
    tester,
  ) async {
    // Schutz für den Test selbst: Mit den Standardwerten käme ein anderer Plan.
    final unterschiede = [
      for (final seed in seeds)
        _erwartet(
              _mitSeed(
                testProfil(naechstesLevel: 3).copyWith(neueSpieleAb: 3),
                seed,
              ),
              3,
            ).toString() !=
            _standard(testProfil(naechstesLevel: 3), 3).toString(),
    ];
    expect(unterschiede, everyElement(isTrue));
  });

  testWidgets('c: altes Profil (Schema 3): gespeichertes neueSpieleAb und Plan '
      'passen zusammen', (tester) async {
    setView(tester);
    final roh = Map<String, Object?>.of(testProfil(naechstesLevel: 3).toJson())
      ..removeWhere(
        (k, _) => const {'mischSeed', 'durchlauf', 'neueSpieleAb'}.contains(k),
      );
    final repo = InMemoryProfilRepository({
      KeyValueProfilRepository.profileKey: jsonEncode({
        'schemaVersion': 3,
        'profile': [roh],
      }),
    });
    await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
    await frames(tester, 20);
    final a = await _insLevel(tester);
    final gespeichert = gespeicherteProfile(repo).single;
    expect(gespeichert.neueSpieleAb, 3, reason: 'nächstes Level festgehalten');
    expect(_game(tester).level, 3);
    expect(a, _erwartet(gespeichert, 3));
    expect(a[1], isIn(neueSpieleImTopf));
    expect(a[0], isNot(isIn(neueSpieleImTopf)));
  });

  testWidgets('d: „Nochmal träumen“: durchlauf + 1 kommt im neuen Spiel an', (
    tester,
  ) async {
    setView(tester);
    final start = _mitSeed(
      testProfil(naechstesLevel: 16).copyWith(
        abspannGesehen: true,
        grummelStufe: 8,
        hoechsteGrummelStufe: 8,
        reisen: 1,
        durchlauf: 1,
        neueSpieleAb: 5,
      ),
      4711,
    );
    final repo = repoMit([start]);
    await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
    await frames(tester, 20);
    await tapText(tester, 'Mira');
    expect(find.text('Nochmal träumen'), findsOneWidget);
    await tapKey(tester, 'hub-nochmal', nach: 30);

    final neu = gespeicherteProfile(repo).single;
    expect(neu.durchlauf, 2, reason: 'durchlauf + 1 gespeichert');
    expect(neu.mischSeed, 4711);
    expect(_game(tester).level, 1);
    final plan = [..._game(tester).session.plan.puzzleTypes];
    expect(plan, _erwartet(neu, 1));
    // Gegenprobe: mit dem alten Durchlauf käme ein anderer Plan.
    expect(plan, isNot(_erwartet(start, 1)));
  });
}
