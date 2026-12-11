import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Runde 4 — die Auflagen aus Review Runde 3 (R3-01…R3-06) und den
/// Befunden B16–B19 der Testrunde 3.
///
/// Jeder Test hier schlägt ohne den jeweiligen Fix fehl:
/// - R3-02/B19: Tipp in die Lücke zwischen zwei Knöpfen löste den Nachbarn
///   aus (Pause-Karte: Level weg; A5: Löschen-Dialog).
/// - R3-03: `hinweiseGesehen` wurde bei jedem Level-Betreten hochgezählt.
/// - B18: Tipp auf den Vorlese-Knopf in den ersten 500 ms sprach doppelt.
/// - B17: Der Knopf hatte keinen „spielt“-Zustand.
void main() {
  late StilleStimme stimme;

  setUp(() {
    Sfx.out = SilentAudio();
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    Sprache.einstellungen(const Einstellungen());
  });

  tearDown(() {
    Sprache.out = StilleStimme();
    Sprache.einstellungen(const Einstellungen());
    Sprache.zuruecksetzen();
    animationenAusOverride = null;
  });

  /// Kleines Handy: 360 × 640 dp bei dpr 2 → Bühnen-Skalierung s = 2.
  void kleinesHandy(WidgetTester tester) {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  Finder kinderKnopf(String label) => find.byWidgetPredicate(
    (w) => w is KinderKnopf && w.label == label,
  );

  // --------------------------------------------------------- R3-02 / B19

  group('R3-02/B19: Trefferflächen überlappen nicht mehr', () {
    /// Startet ein Level und öffnet die Pause-Karte.
    Future<void> pauseOeffnen(
      WidgetTester tester, {
      double physB = 720.0,
      double physH = 1280.0,
      double dpr = 2.0,
    }) async {
      tester.view.physicalSize = Size(physB, physH);
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        DreamfallApp(seed: 3, repository: repoMit([testProfil(name: 'Mira')])),
      );
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      await tester.binding.handlePopRoute();
      await frames(tester, 15);
      expect(find.text('Pause'), findsOneWidget);
    }

    for (final (name, physB, physH, dpr) in [
      ('s = 2 (360 × 640 dp)', 720.0, 1280.0, 2.0),
      ('s = 3 (400 × 800 dp)', 1200.0, 2400.0, 3.0),
    ]) {
      testWidgets('beide kleinen Knöpfe sind 48 dp hoch und überlappen '
          'nicht — $name', (tester) async {
        await pauseOeffnen(tester, physB: physB, physH: physH, dpr: dpr);
        final buch = tester.getRect(kinderKnopf('Mut-Buch'));
        final start = tester.getRect(kinderKnopf('Zum Start'));
        expect(buch.height, greaterThanOrEqualTo(47.9), reason: 'B19: 48 dp');
        expect(start.height, greaterThanOrEqualTo(47.9));
        expect(buch.width, greaterThanOrEqualTo(47.9));
        expect(buch.overlaps(start), isFalse, reason: 'B19: keine Überlappung');
        expect(
          start.top - buch.bottom,
          greaterThanOrEqualTo(3.9),
          reason: 'ux-spec 2.5: ≥ 4 px Abstand',
        );
      });
    }

    testWidgets('Tipp in die Lücke löst keinen der beiden Knöpfe aus', (
      tester,
    ) async {
      await pauseOeffnen(tester);
      final buch = tester.getRect(kinderKnopf('Mut-Buch'));
      final start = tester.getRect(kinderKnopf('Zum Start'));
      // Genau in die Mitte der Lücke (8 dp breit, 4 dp über „Mut-Buch“).
      await tester.tapAt(Offset(buch.center.dx, (buch.bottom + start.top) / 2));
      await frames(tester, 15);
      expect(
        find.text('Pause'),
        findsOneWidget,
        reason: 'B19: der Tipp darf weder „Zum Start“ (Level weg) noch '
            '„Mut-Buch“ (Level weg) auslösen',
      );
      expect(find.byType(MutBuchScreen), findsNothing);
    });

    testWidgets('jeder Knopf trifft an seinen Rändern noch selbst', (
      tester,
    ) async {
      await pauseOeffnen(tester);
      final buch = tester.getRect(kinderKnopf('Mut-Buch'));
      // 23 dp über/unter der Knopfmitte liegen noch in der 48-dp-Fläche
      // (Knopf ist 48 dp hoch); 25 dp liegt in der Lücke.
      expect(buch.height, closeTo(48, 0.2));
      await tester.tapAt(Offset(buch.center.dx, buch.center.dy - 23.5));
      await frames(tester, 20);
      expect(find.byType(MutBuchScreen), findsOneWidget, reason: 'Mut-Buch trifft');
    });

    testWidgets('A5: „Ändern“/„Löschen“ sind 48 dp und überlappen nicht', (
      tester,
    ) async {
      kleinesHandy(tester);
      await tester.pumpWidget(
        DreamfallApp(seed: 3, repository: repoMit([testProfil(name: 'Mira')])),
      );
      await frames(tester, 20);
      await tapKey(tester, 'zahnrad');
      await frames(tester, 10);
      await loeseSperre(tester);
      await frames(tester, 20);
      expect(find.text('Für Eltern'), findsOneWidget);

      final aendern = tester.getRect(find.byKey(const ValueKey('aendern-1')));
      final loeschen = tester.getRect(find.byKey(const ValueKey('loeschen-1')));
      for (final r in [aendern, loeschen]) {
        expect(r.width, greaterThanOrEqualTo(47.9), reason: 'R3-02: 48 dp');
        expect(r.height, greaterThanOrEqualTo(47.9));
      }
      expect(aendern.overlaps(loeschen), isFalse);
      expect(loeschen.top - aendern.bottom, greaterThanOrEqualTo(3.9));

      // Tipp in die 2-px-Lücke (4 dp) zwischen den beiden Knöpfen.
      await tester.tapAt(
        Offset(aendern.center.dx, (aendern.bottom + loeschen.top) / 2),
      );
      await frames(tester, 20);
      expect(
        find.text('Profil löschen?'),
        findsNothing,
        reason: 'B19: die Lücke darf den Löschen-Dialog nicht öffnen',
      );
      expect(find.text('Für Eltern'), findsOneWidget, reason: 'A5 bleibt offen');
    });
  });

  group('Trefferflaeche: Ausdehnung lässt sich begrenzen', () {
    testWidgets('maxAusdehnung deckelt die Fläche je Seite', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: Trefferflaeche(
              s: 2,
              maxAusdehnung: 2, // 2 dp je Seite → 16 dp + 4 dp = 20 dp
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(width: 16, height: 16),
              ),
            ),
          ),
        ),
      );
      final mitte = tester.getCenter(find.byType(GestureDetector));
      // 16 dp Kind + 2 dp je Seite = 20 dp hoch: 10,5 dp liegt außerhalb.
      await tester.tapAt(mitte + const Offset(0, 10.5));
      await tester.pump();
      expect(taps, 0, reason: '10,5 dp > 2 dp Ausdehnung');
      await tester.tapAt(mitte + const Offset(0, 9.5));
      await tester.pump();
      expect(taps, 1, reason: 'innerhalb der gedeckelten 20 dp');
    });
  });

  // ------------------------------------------------------------ R3-03

  group('R3-03: Hinweis-Zähler verbraucht sich nicht durch Neustarts', () {
    testWidgets('drei Ausflüge über die Pause zählen nicht, der gehörte '
        'Hinweis zählt einmal', (tester) async {
      kleinesHandy(tester);
      final repo = repoMit([testProfil(name: 'Mira')]);
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await frames(tester, 20);
      await tapText(tester, 'Mira');

      // Drei Mal: Level starten, vor dem Hinweis (500 ms) in die Pause,
      // über „Mut-Buch“ hinaus, danach zurück. Der Hinweis war nie hörbar.
      for (var i = 0; i < 3; i++) {
        await tapText(tester, 'Weiter träumen');
        await frames(tester, 12); // ~350 ms: `level_start` kommt erst nach 500 ms
        await tester.binding.handlePopRoute();
        await frames(tester, 15);
        expect(find.text('Pause'), findsOneWidget);
        await tester.tap(kinderKnopf('Mut-Buch'));
        await frames(tester, 25);
        expect(find.byType(MutBuchScreen), findsOneWidget);
        // Der Zurück-Knopf auf A8 zeigt nur ein Pfeil-Symbol.
        await tester.tap(kinderKnopf('Zurück'));
        await frames(tester, 25);
        expect(
          stimme.gesagt.where((id) => id.startsWith('level_')),
          isEmpty,
          reason: 'kein Level-Hinweis gehört',
        );
        expect(
          gespeicherteProfile(repo).single.hinweiseGesehen,
          0,
          reason: 'R3-03: Ausflüge ohne gehörten Hinweis verbrauchen nichts',
        );
      }

      // Jetzt bleibt das Kind im Level: der Hinweis läuft und zählt einmal.
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 80);
      expect(stimme.gesagt, contains(VoiceLine.levelStart));
      expect(gespeicherteProfile(repo).single.hinweiseGesehen, 1);
    });
  });

  // -------------------------------------------------------------- B18

  group('B18: manueller Tipp im 500-ms-Fenster spricht nur einmal', () {
    testWidgets('Tipp nach ~300 ms entwertet den Auto-Timer', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        DreamfallApp(seed: 3, repository: repoMit([testProfil(name: 'Mira')])),
      );
      // 5 + 13 Bilder à 16 ms ≈ 290 ms: der Auto-Timer (500 ms) wartet noch.
      await frames(tester, 5);
      await frames(tester, 13);
      expect(stimme.gesagt, isEmpty);
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt, [VoiceLine.profilTitel]);
      // Über die 500-ms-Grenze hinaus: kein zweiter Start.
      await frames(tester, 40);
      expect(
        stimme.gesagt,
        [VoiceLine.profilTitel],
        reason: 'B18: der Auto-Timer darf die Zeile nicht erneut starten',
      );
    });
  });

  // -------------------------------------------------------------- B17

  group('B17: Vorlese-Knopf zeigt den Zustand „spielt“', () {
    testWidgets('Wellen laufen während der Wiedergabe, sonst nicht', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: VorleseKnopf(s: 2, onTap: () {})),
        ),
      );
      const marker = ValueKey('vorlesen-spielt');
      expect(find.byKey(marker), findsNothing, reason: 'bereit');
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'bereit: keine laufende Animation',
      );

      stimme.spricht = true;
      await tester.pump();
      expect(find.byKey(marker), findsOneWidget, reason: 'spielt');
      expect(
        tester.binding.transientCallbackCount,
        greaterThan(0),
        reason: 'die Wellen animieren',
      );

      stimme.spricht = false;
      await tester.pump();
      expect(find.byKey(marker), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('Stumm: durchgestrichen statt „spielt“', (tester) async {
      Sprache.einstellungen(const Einstellungen(stumm: true));
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: VorleseKnopf(s: 2, onTap: () {})),
        ),
      );
      stimme.spricht = true;
      await tester.pump();
      expect(find.byKey(const ValueKey('vorlesen-spielt')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    });
  });
}
