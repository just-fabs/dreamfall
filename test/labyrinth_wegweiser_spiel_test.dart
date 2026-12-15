// Stufe 2c: Wegweiser im laufenden Spiel (UX-Spec 9.4), Kriterien L2-25,
// L2-27, L2-31, L2-33 und L2-34 am echten Spiel.

import 'dart:io';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/wegweiser.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

Future<void> _frames(WidgetTester tester, int n, [int ms = 16]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Startet Level 5 (Seed 3: Maze 3 × 16, Kristall 1 bei Zelle (2, 7), weit
/// außerhalb des Bildes, wenn die Figur am Start steht).
Future<DreamfallGame> _starte(
  WidgetTester tester, {
  double breite = 1080,
}) async {
  tester.view.physicalSize = Size(breite, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(DreamfallApp(seed: 3, startLevel: 5, setup: _kid));
  await _frames(tester, 30);
  return _spiel(tester);
}

void main() {
  late SilentAudio audio;
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    animationenAusOverride = null;
  });
  tearDown(() => animationenAusOverride = null);

  group('L2-25: Ziel im Spiel (Stufe 2)', () {
    testWidgets('Kristall 1 → Kristall 2 → Tür, Neustart wieder Kristall 1', (
      tester,
    ) async {
      final game = await _starte(tester);
      final plan = game.session.plan;
      game.session.started = true;
      await _frames(tester, 3);
      expect(game.wegweiser.ziel!.art, WegweiserArt.kristall);
      expect(game.wegweiser.ziel!.zelle, plan.crystals[0]);

      // Stufe 3 (L3-15): Rätsel 1 gelöst, Figur unten → Tor.
      game.session.solved.add(plan.crystals[0]);
      await _frames(tester, 3);
      expect(game.wegweiser.ziel!.art, WegweiserArt.tor);
      expect(game.wegweiser.ziel!.zelle, plan.torUnten);
      // Figur im oberen Raum → Kristall 2.
      game.session.mover
        ..cell = plan.torOben
        ..moving = null;
      await _frames(tester, 3);
      expect(game.wegweiser.ziel!.zelle, plan.crystals[1]);
      expect(game.wegweiser.ziel!.kristallNr, 2);

      game.session.solved.add(plan.crystals[1]);
      await _frames(tester, 3);
      expect(game.wegweiser.ziel!.art, WegweiserArt.tuer);
      expect(game.wegweiser.ziel!.zelle, plan.maze.exit);

      game.restartLevel();
      await _frames(tester, 3);
      game.session.started = true;
      await _frames(tester, 3);
      expect(game.wegweiser.ziel!.zelle, game.session.plan.crystals[0]);
    });

    testWidgets('Sternchen sind nie ein Ziel', (tester) async {
      final game = await _starte(tester);
      game.session.started = true;
      await _frames(tester, 3);
      final z = game.wegweiser.ziel!;
      expect(game.session.plan.sternchen, isNot(contains(z.zelle)));
    });
  });

  group('L2-27: aus vor dem ersten Wisch und bei Karten', () {
    testWidgets('vor dem ersten Wisch bleibt er aus, danach geht er an', (
      tester,
    ) async {
      final game = await _starte(tester);
      await _frames(tester, 100); // 1,6 s, Figur steht
      expect(game.session.started, isFalse);
      expect(game.wegweiser.an, isFalse);
      expect(game.wegweiser.stufe, 0);

      game.session.started = true;
      await _frames(tester, 85);
      expect(game.wegweiser.an, isTrue);
      expect(game.wegweiser.stufe, 2);
    });

    Future<DreamfallGame> an(WidgetTester tester) async {
      final game = await _starte(tester);
      game.session.started = true;
      await _frames(tester, 85);
      expect(game.wegweiser.stufe, 2, reason: 'Ausgangslage: Wegweiser an');
      return game;
    }

    testWidgets('Minigame offen → aus; nach dem Schließen 1000 ms Wartezeit', (
      tester,
    ) async {
      final game = await an(tester);
      game.puzzleOeffnen(MinigameType.values.first);
      await _frames(tester, 20);
      expect(game.wegweiser.stufe, 0);
      expect(game.wegweiser.an, isFalse);
      await _frames(tester, 100);
      expect(game.wegweiser.stufe, 0, reason: 'bleibt aus, solange offen');
    });

    testWidgets('Atemkarte → aus', (tester) async {
      final game = await an(tester);
      game.startBreathPause();
      await _frames(tester, 20);
      expect(game.wegweiser.stufe, 0);
      game.endBreathPause();
      await _frames(tester, 3);
      expect(game.wegweiser.stufe, 0, reason: 'wartet wieder 1000 ms');
    });

    testWidgets('Pause-Karte → aus', (tester) async {
      final game = await an(tester);
      game.pausieren();
      await _frames(tester, 20);
      expect(game.wegweiser.stufe, 0);
      game.weiterTraeumen();
      await _frames(tester, 100);
      expect(game.wegweiser.stufe, 2, reason: 'danach wieder an');
    });

    testWidgets('Karte „eingeholt“ → aus', (tester) async {
      final game = await an(tester);
      game.session.status = LevelStatus.caught;
      await _frames(tester, 20);
      expect(game.wegweiser.stufe, 0);
      expect(game.wegweiser.an, isFalse);
    });

    testWidgets('Erklärung läuft im Minigame-Overlay → aus', (tester) async {
      // Die Erklärung gehört zum Minigame-Overlay (`currentPuzzle`). Der
      // Zustand ist derselbe wie beim offenen Minigame.
      final game = await an(tester);
      game.puzzleOeffnen(topfMinigames.last);
      await _frames(tester, 20);
      expect(game.currentPuzzle, isNotNull);
      expect(game.wegweiser.stufe, 0);
    });
  });

  group('L2-31: kein Ton, keine Sprache, lässt Wische durch', () {
    testWidgets('Einblenden und Ausblenden spielen keinen Ton', (tester) async {
      final game = await _starte(tester);
      game.session.started = true;
      // Andere Quellen (Grummel, Figur) dürfen laufen; an den Bildern, in
      // denen sich der Wegweiser ändert, kommt kein Ton dazu.
      var wechsel = 0;
      var stufe = game.wegweiser.stufe;
      for (var i = 0; i < 120; i++) {
        final vorher = audio.played.length;
        await tester.pump(const Duration(milliseconds: 16));
        if (game.wegweiser.stufe != stufe) {
          wechsel++;
          stufe = game.wegweiser.stufe;
          expect(audio.played.length, vorher, reason: 'Stufenwechsel ohne Ton');
        }
      }
      expect(wechsel, 2, reason: '0 → 1 → 2');
    });

    test('Die Quelle des Wegweisers kennt weder Ton noch Sprache', () {
      final q = File('lib/game/wegweiser.dart').readAsStringSync();
      expect(q, isNot(contains('audio/')));
      expect(q, isNot(contains('Sfx')));
      expect(q, isNot(contains('Sprache')));
    });

    for (final hinweis in ['auf dem Wegweiser', 'daneben']) {
      testWidgets('Wisch $hinweis steuert die Figur wie sonst', (tester) async {
        final game = await _starte(tester);
        final m = game.session.plan.maze;
        // Ein Wisch nach oben geht, wenn der Start oben offen ist.
        expect(m.isOpen(m.start, Direction.up), isTrue);
        game.session.started = true;
        await _frames(tester, 85);
        expect(game.wegweiser.stufe, 2);

        // Mitte des Schilds in Logisch-Pixeln.
        final z = game.camera.viewfinder.zoom;
        final schild = game.wegweiser.ort + const Offset(7.5, 7.5);
        final auf = Offset(schild.dx * z, schild.dy * z);
        final start = hinweis == 'auf dem Wegweiser'
            ? auf
            : Offset(auf.dx - 60, auf.dy + 150);
        // Figur hält am Start; der Wisch kommt von der Hand.
        game.session.mover.moving = null;
        expect(game.session.mover.isMoving, isFalse);
        await tester.dragFrom(start, const Offset(0, -120));
        await _frames(tester, 2);
        expect(game.session.mover.isMoving, isTrue);
        expect(game.session.mover.moving, Direction.up);
      });
    }
  });

  group('L2-33: Semantik im HUD', () {
    testWidgets('„Kristall: oben“ steht im Baum, nur solange er an ist', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final game = await _starte(tester);
      expect(find.bySemanticsLabel('Kristall: oben'), findsNothing);
      game.session.started = true;
      await _frames(tester, 85);
      expect(game.hud.value.wegweiser, 'Kristall: oben');
      expect(find.bySemanticsLabel('Kristall: oben'), findsOneWidget);
      game.pausieren();
      await _frames(tester, 20);
      expect(find.bySemanticsLabel('Kristall: oben'), findsNothing);
      handle.dispose();
    });

    testWidgets('Ansage ändert sich nur, wenn Ziel oder Richtung wechseln', (
      tester,
    ) async {
      final game = await _starte(tester);
      game.session.started = true;
      final folge = <String?>[];
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final a = game.hud.value.wegweiser;
        if (folge.isEmpty || folge.last != a) folge.add(a);
      }
      // Während die Kamera gleitet und die Figur steht, bleibt es bei einem Satz.
      expect(folge, [null, 'Kristall: oben']);
    });
  });

  group('L2-34: Ebene', () {
    testWidgets('Der Wegweiser liegt auf dem Viewport, über Welt und Nebel', (
      tester,
    ) async {
      final game = await _starte(tester);
      final komponenten = game.camera.viewport.children
          .whereType<WegweiserComponent>();
      expect(komponenten.length, 1, reason: 'genau ein Wegweiser');
      // Die Welt (mit dem Nebel) zeichnet Flame vor dem Viewport. Der Nebel
      // hängt in der Welt, der Wegweiser nicht.
      expect(game.world.children.whereType<WegweiserComponent>(), isEmpty);
      // Das HUD ist ein Overlay und liegt über der Spielfläche.
      expect(game.overlays.isActive(Overlays.hud), isTrue);
    });

    testWidgets('Die Komponente nimmt weder Tipps noch Wische an', (
      tester,
    ) async {
      final game = await _starte(tester);
      final k = game.camera.viewport.children
          .whereType<WegweiserComponent>()
          .single;
      // Weder Tipp- noch Zieh-Behandlung: Flame schickt ihr keine Eingabe.
      expect(k, isNot(isA<TapCallbacks>()));
      expect(k, isNot(isA<DragCallbacks>()));
      expect(k, isNot(isA<PointerMoveCallbacks>()));
    });
  });

  group('Animationen entfernen', () {
    testWidgets('Funkeln und Stupsen ruhen im Spiel', (tester) async {
      animationenAusOverride = true;
      final game = await _starte(tester);
      game.session.started = true;
      await _frames(tester, 150);
      expect(game.wegweiser.stufe, 2);
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(game.wegweiser.kreuzPaar, 0);
        expect(game.wegweiser.pfeilVersatz, 0);
      }
    });
  });
}
