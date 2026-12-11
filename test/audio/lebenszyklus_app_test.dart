import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ton nach App-Wechsel (Home / App-Umschalter): Musik, Effekte und Sprache
/// werden beim Zurückkehren neu aufgebaut.
void main() {
  late SilentAudio audio;
  late StilleStimme stimme;
  setUp(() {
    audio = SilentAudio();
    stimme = StilleStimme();
    Sfx.out = audio;
    Sprache.out = stimme;
  });
  tearDown(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
  });

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const DreamfallApp(
        seed: 4,
        setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  void zustaende(WidgetTester tester, List<AppLifecycleState> liste) {
    for (final z in liste) {
      tester.binding.handleAppLifecycleStateChanged(z);
    }
  }

  testWidgets('paused → resumed: Effekte/Musik und Stimme werden neu aufgebaut', (
    tester,
  ) async {
    await start(tester);
    zustaende(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    expect(audio.nachHintergrundAufrufe, 0, reason: 'erst bei der Rückkehr');
    zustaende(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump();
    expect(audio.nachHintergrundAufrufe, 1, reason: 'Effekte/Musik');
    expect(stimme.neuAufgebaut, 1, reason: 'Sprache');
  });

  testWidgets('nur inactive → resumed (Benachrichtigungsleiste): kein Neuaufbau', (
    tester,
  ) async {
    await start(tester);
    zustaende(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    expect(audio.nachHintergrundAufrufe, 0);
    expect(stimme.neuAufgebaut, 0);
  });

  testWidgets('zweimal Hintergrund: zweimal Neuaufbau', (tester) async {
    await start(tester);
    for (var i = 0; i < 2; i++) {
      zustaende(tester, [AppLifecycleState.paused, AppLifecycleState.resumed]);
      await tester.pump();
    }
    expect(audio.nachHintergrundAufrufe, 2);
    expect(stimme.neuAufgebaut, 2);
  });
}
