import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App startet, zeichnet Level und HUD ohne Fehler', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const DreamfallApp(
        setup: PlayerSetup(name: 'Finn', albtraumName: 'Grummel'),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);

    // Wischen nach oben darf nichts kaputt machen.
    await tester.drag(find.byType(Scaffold), const Offset(0, -80));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
  });
}
