import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sprachausgabe (ux-spec 6): richtige Zeile zur richtigen Zeit, Stumm
/// schaltet auch die Sprache aus, ein neuer Satz bricht den alten ab.
void main() {
  late StilleStimme stimme;

  setUp(() {
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.einstellungen(const Einstellungen());
  });

  test('Minigame-IDs folgen der Spec (lang je Stufe, kurz ab dem 3. Mal)', () {
    expect(Sprache.minigameId(MinigameType.rechnen, 0), VoiceLine.mgRechnenS0);
    expect(Sprache.minigameId(MinigameType.rechnen, 2), VoiceLine.mgRechnenS2);
    expect(
      Sprache.minigameId(MinigameType.wortraten, 1, kurz: true),
      VoiceLine.mgWortratenKurz,
    );
    // Jede ID hat einen Anzeigetext und eine Datei (sonst wäre der Clip stumm).
    for (final t in MinigameType.values) {
      for (var s = 0; s < 3; s++) {
        final id = Sprache.minigameId(t, s);
        expect(voiceLineText.containsKey(id), isTrue, reason: id);
        expect(voiceFileAlias[id] ?? id, isNotEmpty);
      }
    }
  });

  test('Stumm schaltet die Sprache mit aus', () {
    Sprache.einstellungen(const Einstellungen(stumm: true));
    Sprache.sage(VoiceLine.lob1);
    expect(stimme.gesagt, isEmpty);

    Sprache.einstellungen(const Einstellungen(lautstaerkeSprache: 0));
    Sprache.sage(VoiceLine.lob1);
    expect(stimme.gesagt, isEmpty);

    Sprache.einstellungen(const Einstellungen());
    Sprache.sage(VoiceLine.lob1);
    expect(stimme.gesagt, [VoiceLine.lob1]);
  });

  testWidgets('Erklärung wird beim Öffnen vorgelesen und „Los!“ stoppt sie', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const DreamfallApp(
        seed: 1,
        startLevel: 1,
        setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Bis zum ersten Kristall laufen lassen, dann öffnet das Minigame.
    final game = tester
        .widget<GameWidget<DreamfallGame>>(
          find.byType(GameWidget<DreamfallGame>),
        )
        .game!;
    for (var i = 0; i < 4000 && game.currentPuzzle == null; i++) {
      final s = game.session;
      if (!s.mover.isMoving) {
        final path = s.plan.maze.shortestPath(
          s.mover.cell,
          s.plan.crystals.first,
        );
        if (path.length > 1) {
          game.steer(Maze.directionTo(path[0], path[1]));
        }
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.currentPuzzle, isNotNull, reason: 'Minigame öffnet sich');
    // Auto-Abspielen: 500 ms nach dem Öffnen (ux-spec 6.2).
    await tester.pump(const Duration(milliseconds: 600));

    final id = Sprache.minigameId(
      game.currentPuzzle!.type,
      erklaerungStufe(game.currentPuzzle!.rang),
    );
    expect(stimme.gesagt, contains(id), reason: 'Erklärung wird gesprochen');

    final vorher = stimme.stopps;
    await tester.tap(find.byKey(const ValueKey('minigame-los')));
    await tester.pump();
    expect(
      stimme.stopps,
      greaterThan(vorher),
      reason: '„Los!“ stoppt den Satz',
    );
  });
}
