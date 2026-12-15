import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Endstand von „Minispiele 2“, Teil 1 (D28 Nachtrag 4, Regel 1): Jedes
/// Spiel des Topfs lässt sich für Alter 4 bis 9 und Rang 0 bis 6 erzeugen und
/// anzeigen; Spiegelbild und Sternbild stehen in keinem Plan.

const _draussen = [MinigameType.spiegel, MinigameType.sternbild];

void main() {
  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });

  group('Topf (Regel 1)', () {
    test('Topf nach Teil 1: 12, 13 oder 14 Spiele je Alter, davon genau zwei '
        'neue; spiegel und sternbild nie', () {
      for (var alter = 4; alter <= 9; alter++) {
        final topf = minigamesFuerAlter(alter);
        expect(topf.length, anyOf(12, 13, 14), reason: 'Alter $alter');
        expect(topf.where(neueMinigames.contains).toSet(), {
          MinigameType.schatten,
          MinigameType.wasPasstNicht,
        });
        for (final t in _draussen) {
          expect(topf, isNot(contains(t)), reason: '${t.name} Alter $alter');
        }
        // Wortraten ab 7, Lichter aus ab 8 (MG2-5-06).
        expect(topf.contains(MinigameType.wortraten), alter >= 7);
        expect(topf.contains(MinigameType.lichterAus), alter >= 8);
      }
    });

    test('jedes Spiel des Topfs lässt sich für Alter 4–9 und Rang 0–6 '
        'erzeugen (auch mit dem Startrang des Alters), 3 Seeds', () {
      var n = 0;
      for (var alter = 4; alter <= 9; alter++) {
        for (final t in minigamesFuerAlter(alter)) {
          for (var rang = 0; rang <= 6; rang++) {
            for (var seed = 0; seed < 3; seed++) {
              final p = createPuzzle(t, rang, Random(alter * 100 + seed));
              expect(p.type, t, reason: '${t.name} R$rang');
              expect(p.solved, isFalse);
              n++;
            }
          }
          final start = startRang(t, alter);
          expect(createPuzzle(t, start, Random(alter)).type, t);
        }
      }
      expect(n, greaterThan(1000));
    });

    test('Gegenversuch: Sternbild wirft „noch nicht gebaut“; Spiegelbild hat '
        'seit Teil 2, Schritt 1 Logik, aber noch keine Oberfläche; beide '
        'stehen nicht im Topf', () {
      for (final t in _draussen) {
        if (t == MinigameType.spiegel) {
          expect(createPuzzle(t, 0, Random(1)).type, t);
        } else {
          expect(
            () => createPuzzle(t, 0, Random(1)),
            throwsA(isA<UnimplementedError>()),
            reason: t.name,
          );
        }
        expect(topfMinigames, isNot(contains(t)));
      }
    });
  });

  group('anzeigen', () {
    // Die Ansicht hängt nicht vom Alter ab (der Rang kommt aus dem Alter):
    // jedes Spiel des Topfs in jedem Rang einmal, mit Erklärung und nach
    // „Los!“.
    final spiele = {
      for (var alter = 4; alter <= 9; alter++) ...minigamesFuerAlter(alter),
    }.toList();

    testWidgets('alle ${spiele.length} Spiele des Topfs × Rang 0–6: Erklärung '
        'und Spielfeld erscheinen ohne Fehler', (tester) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var angezeigt = 0;
      for (final t in spiele) {
        for (var rang = 0; rang <= 6; rang++) {
          final p = createPuzzle(t, rang, Random(rang + 3));
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: minigameViewFor(
                  p,
                  scale: 2,
                  onSolved: () {},
                  onFailed: () {},
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 700));
          expect(
            find.byKey(const ValueKey('minigame-los')),
            findsOneWidget,
            reason: '${t.name} R$rang: Erklärung',
          );
          await dismissIntro(tester);
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byKey(const ValueKey('pergament')), findsOneWidget);
          expect(find.text(t.label), findsWidgets,
              reason: '${t.name} R$rang: Banderole');
          expect(tester.takeException(), isNull, reason: '${t.name} R$rang');
          angezeigt++;
        }
      }
      expect(angezeigt, spiele.length * 7);
      await tester.pumpWidget(const SizedBox());
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  group('Pläne (Regel 1: kein Spiel außerhalb des Topfs im Plan)', () {
    test('spiegel und sternbild stehen in keinem Plan: Alter 4–9 × 16 Level '
        '× 200 mischSeed × Durchlauf 0–3 × neueSpieleAb leer, 1, 5, 13, 16',
        () {
      for (var alter = 4; alter <= 9; alter++) {
        final topf = minigamesFuerAlter(alter);
        for (var i = 0; i < 200; i++) {
          for (final d in const [0, 1, 2, 3]) {
            for (final ab in const <int?>[null, 1, 5, 13, 16]) {
              for (var level = 1; level <= 16; level++) {
                final t = LevelPlan.typesForLevel(
                  level,
                  2,
                  alter: alter,
                  mischSeed: i * 7919 + 13,
                  durchlauf: d,
                  neueSpieleAb: ab,
                );
                for (final x in t) {
                  expect(_draussen, isNot(contains(x)),
                      reason: 'alter=$alter seed=$i d=$d ab=$ab L$level');
                  expect(topf, contains(x));
                }
              }
            }
          }
        }
      }
    });

    test('spiegel und sternbild stehen in keinem fertigen Level-Plan '
        '(LevelPlan.generate, Level 1–16, Alter 4–9)', () {
      for (var alter = 4; alter <= 9; alter++) {
        for (var level = 1; level <= 16; level++) {
          final plan = LevelPlan.generate(
            level: level,
            seed: level * 31 + alter,
            alter: alter,
            mischSeed: alter * 1000 + level,
            neueSpieleAb: 1,
          );
          for (final x in plan.puzzleTypes) {
            expect(_draussen, isNot(contains(x)),
                reason: 'Alter $alter Level $level');
            expect(minigamesFuerAlter(alter), contains(x));
          }
        }
      }
    });

    test('Gegenversuch: ein Spiel im Topf käme im Plan vor', () {
      // schatten und wasPasstNicht stehen im Topf und kommen in jeder Reise
      // dran. Fände der Test oben nichts, wäre er leer.
      for (var alter = 4; alter <= 9; alter++) {
        final gesehen = {
          for (var level = 1; level <= 16; level++)
            ...LevelPlan.typesForLevel(level, 2, alter: alter, mischSeed: 5),
        };
        expect(gesehen, contains(MinigameType.wasPasstNicht));
        expect(gesehen, contains(MinigameType.schatten));
      }
    });
  });
}
