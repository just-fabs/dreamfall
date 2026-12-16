import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/breathing_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// `BreathingCard`: Zeiger-Ereignisse, die nach dem Abbau der Karte noch
/// ankommen, rufen kein `setState` mehr auf (Review Teil 1, Hinweis zu
/// `breathing_card.dart` um Zeile 171).
void main() {
  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });

  Future<Listener> zeigeKarte(WidgetTester tester) async {
    tester.view.physicalSize = const Size(540, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreathingCard(
            scale: 3,
            buddy: Begleiter.values.first,
            onDone: () {},
            start: const [],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return tester.widget<Listener>(find.byKey(const ValueKey('atem-flaeche')));
  }

  testWidgets('Zeiger hoch, runter und abgebrochen nach dem Abbau: kein '
      'Fehler', (tester) async {
    final l = await zeigeKarte(tester);
    await tester.pumpWidget(const SizedBox());
    // Die Karte ist abgebaut; ihr Listener meldet noch einmal.
    l.onPointerDown!(const PointerDownEvent());
    l.onPointerUp!(const PointerUpEvent());
    l.onPointerCancel!(const PointerCancelEvent());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Solange die Karte steht, reagiert sie wie vorher (Drücken '
      'startet das Einatmen)', (tester) async {
    final audio = SilentAudio();
    Sfx.out = audio;
    await zeigeKarte(tester);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('atem-flaeche'))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.played, contains(Sound.inhale));
    await g.up();
    await tester.pump(const Duration(milliseconds: 100));
  });
}
