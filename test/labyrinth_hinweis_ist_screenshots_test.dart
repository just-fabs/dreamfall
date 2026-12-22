@Tags(['screenshot'])
library;

// Ist-Stand der Level-Hinweise vor Teil 11 (UX-Spec 11.7): Sie werden nur
// gesprochen, im Bild steht kein Text. Ausgabe nach
// `build/screenshots/la-ist-*.png`.
//
// `flutter test --tags screenshot test/labyrinth_hinweis_ist_screenshots_test.dart`

import 'dart:io';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _kid = PlayerSetup(name: 'Mira', albtraumName: 'Grummel');

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  late StilleStimme stimme;

  setUpAll(() async {
    final bytes = File('assets/fonts/PressStart2P-Regular.ttf')
        .readAsBytesSync();
    await (FontLoader('PressStart2P')
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  });

  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.zuruecksetzen();
    Sprache.out = stimme = StilleStimme();
  });

  for (final (id, name) in [
    (VoiceLine.levelTorZu, 'tor-zu'),
    (VoiceLine.levelTorAuf, 'tor-auf'),
  ]) {
    testWidgets('$id wird gesprochen, im Bild steht kein Text', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: DreamfallApp(seed: 3, startLevel: 5, setup: _kid),
        ),
      );
      await _frames(tester, 30);
      final g = tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
      g.session.mover
        ..cell = g.session.plan.torUnten
        ..moving = null;
      g.session.started = true;
      await _frames(tester, 40);
      if (id == VoiceLine.levelTorAuf) {
        g.session.activePuzzle = g.session.plan.crystals.first;
        g.session.solvePuzzle();
        await _frames(tester, 130);
      } else {
        g.steer(Direction.up);
        await _frames(tester, 4);
      }
      expect(stimme.gesagt, contains(id));
      stimme.spricht = true;
      await _frames(tester, 4);

      // Keine Zeile des Satzes steht im Widget-Baum.
      for (final zeile in voiceLineText[id]!.split('\n')) {
        expect(find.textContaining(zeile, findRichText: true), findsNothing);
      }
      await tester.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 3);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory('build/screenshots').createSync(recursive: true);
        File('build/screenshots/la-ist-hinweis-$name.png')
            .writeAsBytesSync(data!.buffer.asUint8List());
      });
    });
  }
}
