import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/eltern_sperre.dart';
import 'package:dreamfall/ui/profile/eltern_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Review R2b-02 / R2b-03 (Testrunde 2: B10): Die Eltern-Sperre überlebt
/// den Bildschirm samt Restzeit, zeigt aber bei jedem Öffnen eine neue
/// Aufgabe. Die Uhr ist per [ElternSperreScreen.uhr] ersetzt, damit der Test
/// ohne echte 30 Sekunden auskommt.
void main() {
  late DateTime jetzt;
  late int geloest;

  setUp(() {
    Sfx.out = SilentAudio();
    ElternSperreScreen.sperreZuruecksetzen();
    jetzt = DateTime(2026, 11, 9, 12);
    ElternSperreScreen.uhr = () => jetzt;
    geloest = 0;
  });
  tearDown(ElternSperreScreen.sperreZuruecksetzen);

  Widget bildschirm() => MaterialApp(
    home: ElternSperreScreen(
      key: UniqueKey(),
      onGeloest: () => geloest++,
      onAbbrechen: () {},
    ),
  );

  Future<void> oeffne(WidgetTester tester) async {
    await tester.pumpWidget(bildschirm());
    await frames(tester, 5);
  }

  Future<void> schliesse(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 2);
  }

  Future<void> dreiFehler(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await falscheSperreAntwort(tester);
    }
  }

  testWidgets(
    'R2b-02: 3 Fehler → Abbrechen → Neuöffnen: Countdown läuft weiter und gibt frei',
    (tester) async {
      setView(tester);
      await oeffne(tester);
      await dreiFehler(tester);
      expect(find.text('Bitte kurz warten: 30'), findsOneWidget);

      // „Abbrechen“: Bildschirm weg, 10 s vergehen.
      await schliesse(tester);
      jetzt = jetzt.add(const Duration(seconds: 10));

      await oeffne(tester);
      expect(
        find.text('Bitte kurz warten: 20'),
        findsOneWidget,
        reason: 'Restzeit kommt aus dem gespeicherten Sperrende',
      );

      // Die Zahl steht nicht, sie zählt (Timer wurde neu gestartet).
      jetzt = jetzt.add(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Bitte kurz warten: 15'), findsOneWidget);

      // Nach Ablauf sind die Antworten wieder frei und lösen die Sperre.
      jetzt = jetzt.add(const Duration(seconds: 20));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Bitte kurz warten'), findsNothing);
      await loeseSperre(tester);
      expect(geloest, 1);
    },
  );

  testWidgets('R2b-02: Wer erst nach Ablauf wieder öffnet, ist sofort frei', (
    tester,
  ) async {
    setView(tester);
    await oeffne(tester);
    await dreiFehler(tester);
    await schliesse(tester);

    jetzt = jetzt.add(const Duration(seconds: 31));
    await oeffne(tester);
    expect(find.textContaining('Bitte kurz warten'), findsNothing);
    await loeseSperre(tester);
    expect(geloest, 1);
  });

  testWidgets('R2b-03: bei jedem Öffnen neue Aufgabe, Sperre bleibt erhalten', (
    tester,
  ) async {
    setView(tester);
    final sperre = ElternSperre(rng: Random(1), jetzt: () => jetzt);
    ElternSperreScreen.geteilt = sperre;
    final erste = sperre.aufgabe;

    await oeffne(tester);
    expect(
      identical(sperre.aufgabe, erste),
      isFalse,
      reason: 'beim Öffnen wird eine neue Aufgabe gezogen',
    );
    await loeseSperre(tester);
    expect(geloest, 1);

    // Nach der richtigen Lösung: wieder neue Aufgabe beim nächsten Öffnen.
    final nachLoesung = sperre.aufgabe;
    await schliesse(tester);
    await oeffne(tester);
    expect(identical(sperre.aufgabe, nachLoesung), isFalse);
    expect(identical(ElternSperreScreen.geteilt, sperre), isTrue);

    // Eine laufende Sperre bleibt trotz neuer Aufgabe bestehen.
    await dreiFehler(tester);
    expect(sperre.gesperrt, isTrue);
    await schliesse(tester);
    await oeffne(tester);
    expect(sperre.gesperrt, isTrue);
    expect(find.text('Bitte kurz warten: 30'), findsOneWidget);
    await schliesse(tester);
  });
}
