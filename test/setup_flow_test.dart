import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Optionaler Screenshot-Ordner: `--dart-define=SHOTS=/pfad`.
const _shots = String.fromEnvironment('SHOTS');

void main() {
  // Seit Feature A startet die App mit der Profilauswahl (Willkommen), die
  // Auswahl-Screens kommen nach Eltern-Sperre und -Einrichtung. Der Test
  // geht deshalb den ganzen Weg bis Level 1.
  testWidgets(
    'Auswahl: Willkommen → Eltern → Figur → Begleiter → Intro → Albtraum → Spiel',
    (tester) async {
      setView(tester);

      Future<void> shot(String name) async {
        if (_shots.isEmpty) return;
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('$_shots/$name.png'),
        );
      }

      final repo = InMemoryProfilRepository();
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await frames(tester, 20);

      // Willkommen → Sperre → Alter → Gruselstufe → Übergabe
      await tapText(tester, 'Einrichten');
      await loeseSperre(tester);
      await tapText(tester, '6');
      await tapText(tester, 'Weiter');
      await tapText(tester, 'Weiter');
      await tapText(tester, 'Los!');

      // Schritt 1: ohne Namen kein Weiter.
      expect(find.text('Wer bist du?'), findsOneWidget);
      await tapText(tester, 'Weiter');
      expect(find.text('Wer bist du?'), findsOneWidget);

      await tapText(tester, 'Mädchen');
      await tester.enterText(find.byType(TextField), 'mira123');
      await frames(tester, 10);
      await shot('setup1');
      await tapText(tester, 'Weiter');

      // Schritt 2
      expect(find.text('Wer kommt mit?'), findsOneWidget);
      await tapText(tester, 'Bäri');
      await shot('setup2');
      await tapText(tester, 'Weiter');

      // Intro: drei Bilder, Name wird genannt
      expect(find.textContaining('Gute Nacht, Mira!'), findsOneWidget);
      expect(find.textContaining('Bäri kuschelt'), findsOneWidget);
      await frames(tester, 30);
      await shot('intro1');
      await tapText(tester, 'Weiter');
      await frames(tester, 30);
      await shot('intro2');
      await tapText(tester, 'Weiter');
      await frames(tester, 120);
      await shot('intro3');
      await tapText(tester, 'Weiter');

      // Albtraum taufen: Feld startet leer (F1)
      expect(find.text('Dein Monsterchen'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, isEmpty);
      await tapText(tester, "Los geht's");
      expect(find.text('Dein Monsterchen'), findsOneWidget);

      await tapText(tester, 'Wusel');
      expect(field.controller!.text, 'Wusel');
      await shot('setup3');
      await tapText(tester, "Los geht's");
      await frames(tester, 30);

      expect(find.text('Level 1'), findsOneWidget);
      final p = gespeicherteProfile(repo).single;
      expect(p.name, 'Mira');
      expect(p.begleiter.name, 'baeri');
      expect(p.albtraumName, 'Wusel');
      expect(tester.takeException(), isNull);
    },
  );
}
