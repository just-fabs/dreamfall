import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/setup_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Runde 3a: Vorlese-Knopf (B14), Sprach-Ketten an den Karten (B13),
/// Trefferflächen (R2b-06), „Überspringen“ (R2b-07/B12), Mut-Buch-Kopfzeile
/// (R2b-08) und „Animationen entfernen“ in Setup/Minigame (R2b-09).
void main() {
  late StilleStimme stimme;

  setUp(() {
    Sfx.out = SilentAudio();
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.einstellungen(const Einstellungen());
  });
  tearDown(() {
    Sprache.out = StilleStimme();
    Sprache.einstellungen(const Einstellungen());
    animationenAusOverride = null;
  });

  DreamfallGame spiel(WidgetTester tester) => tester
      .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
      .game!;

  /// Kleines Handy: 360 × 640 dp bei dpr 2 → Bühnen-Skalierung s = 2.
  void kleinesHandy(WidgetTester tester) {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  Future<void> startMitKarte(
    WidgetTester tester,
    String overlay, {
    bool klein = false,
  }) async {
    if (klein) {
      kleinesHandy(tester);
    } else {
      setView(tester);
    }
    await tester.pumpWidget(
      const DreamfallApp(
        seed: 3,
        setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
      ),
    );
    // Der Level-Hinweis `level_start` (500 ms nach Levelstart) soll die
    // Zeilen der Karte nicht stören: erst ausreden lassen, dann leeren.
    await frames(tester, 60);
    stimme.gesagt.clear();
    spiel(tester).overlays.add(overlay);
    await frames(tester, 20);
  }

  group('B14: Vorlese-Knopf auf den Karten', () {
    for (final klein in [false, true]) {
      testWidgets(
        'eingeholt: sichtbar, unten links, ≥ 48 dp (${klein ? 's = 2' : 's ≈ 2,67'})',
        (tester) async {
          await startMitKarte(tester, Overlays.caught, klein: klein);
          final knopf = find.byKey(const ValueKey('vorlesen'));
          expect(knopf, findsOneWidget);
          final r = tester.getRect(knopf);
          expect(r.width, greaterThanOrEqualTo(47.9));
          expect(r.height, greaterThanOrEqualTo(47.9));
          // Unten links in der Karte: links vom Hauptknopf „Nochmal“.
          final nochmal = tester.getRect(find.text('Nochmal'));
          expect(r.right, lessThanOrEqualTo(nochmal.left));
          final karte = tester.getRect(find.text('Hihi!'));
          expect(r.top, greaterThan(karte.bottom));
          expect(r.center.dx, lessThan(tester.view.physicalSize.width / 4));
        },
      );
    }

    testWidgets('Karte „eingeholt“ spricht Hihi → Namens-Baustein → Rest', (
      tester,
    ) async {
      await startMitKarte(tester, Overlays.caught);
      // Auto-Abspielen erst 500 ms nach dem Erscheinen der Karte (6.2).
      expect(stimme.gesagt, isEmpty);
      await frames(tester, 20);
      expect(stimme.gesagt, [
        VoiceLine.eingeholtHihi,
        VoiceLine.nameWusel,
        VoiceLine.eingeholt,
      ]);
      // Der Knopf liest den Text von vorn.
      stimme.gesagt.clear();
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt, [
        VoiceLine.eingeholtHihi,
        VoiceLine.nameWusel,
        VoiceLine.eingeholt,
      ]);
    });

    testWidgets('Stumm: durchgestrichen, Tipp zeigt „Ton ist aus“, kein Ton', (
      tester,
    ) async {
      Sprache.einstellungen(const Einstellungen(stumm: true));
      await startMitKarte(tester, Overlays.won);
      expect(stimme.gesagt, isEmpty);
      expect(find.text('Ton ist aus'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(find.text('Ton ist aus'), findsOneWidget);
      expect(stimme.gesagt, isEmpty);

      // Das Wölkchen verschwindet wieder.
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Ton ist aus'), findsNothing);
    });

    testWidgets('Geschafft-Karte: Knopf mit Namen „Vorlesen“', (tester) async {
      final semantik = tester.ensureSemantics();
      await startMitKarte(tester, Overlays.won);
      expect(
        find.bySemanticsLabel('Vorlesen'),
        findsOneWidget,
        reason: 'Semantikname laut ux-spec 2.7',
      );
      semantik.dispose();
    });
  });

  group('R2b-06: freistehender Knopf erreicht 48 dp (synthetisch)', () {
    // Prüft nur das Verhalten von `Trefferflaeche` an einem Knopf ohne
    // Nachbarn. Die echten Zeilen (Pause-Karte, A5) prüft
    // `runde4_auflagen_test.dart` — dort war die Aussage „mindestens 48 dp“
    // früher falsch (R3-04: Testname versprach mehr als geprüft wurde).
    testWidgets('kleiner Knopf trifft auch knapp daneben, aber nicht weiter', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ElternKnopf(
              s: 2,
              label: 'Klein',
              h: 16, // 32 dp hoch
              w: 30, // 60 dp breit
              onTap: () => taps++,
            ),
          ),
        ),
      );
      final mitte = tester.getCenter(find.byType(ElternKnopf));
      // Knopf ist 32 dp hoch: 23 dp über der Mitte liegt schon außerhalb.
      await tester.tapAt(mitte + const Offset(0, 23));
      await tester.pump();
      expect(taps, 1, reason: 'vertikal auf 48 dp erweitert');
      await tester.tapAt(mitte + const Offset(0, -23));
      await tester.pump();
      expect(taps, 2);
      // Weiter als 24 dp: kein Treffer.
      await tester.tapAt(mitte + const Offset(0, 30));
      await tester.pump();
      expect(taps, 2);
      // Breite ist schon ≥ 48 dp: keine Erweiterung nach links/rechts.
      await tester.tapAt(mitte + const Offset(36, 0));
      await tester.pump();
      expect(taps, 2);
    });
  });

  group('Mut-Buch-Kopfzeile (R2b-08)', () {
    Future<void> oeffneMutBuch(
      WidgetTester tester, {
      required int reisen,
    }) async {
      kleinesHandy(tester);
      await tester.pumpWidget(
        DreamfallApp(
          seed: 3,
          repository: repoMit([
            testProfil(
              name: 'Mira',
              naechstesLevel: 3,
              sterne: [4, 3, ...List.filled(14, 0)],
              geschafft: [true, true, ...List.filled(14, false)],
              reisen: reisen,
            ),
          ]),
        ),
      );
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapKey(tester, 'mutbuch', nach: 20);
    }

    testWidgets('Reise 2: einzeilig, Stufe ≥ 0,8, überdeckt nichts (s = 2)', (
      tester,
    ) async {
      await oeffneMutBuch(tester, reisen: 1);
      final reise = find.text('Reise 2');
      expect(reise, findsOneWidget);
      final r = tester.getRect(reise);
      // s aus der Zurück-Fläche ableiten: 24 Bühnen-px = 48 dp → s = 2.
      const s = 2.0;
      expect(
        r.width,
        greaterThanOrEqualTo(7 * 6 * 0.8 * s * 0.99),
        reason: 'Schrift darf nicht unter Stufe 0,8 schrumpfen',
      );
      final zurueck = tester.getRect(
        find.byWidgetPredicate((w) => w is KinderKnopf && w.label == 'Zurück'),
      );
      expect(r.overlaps(zurueck), isFalse, reason: 'Zurück verdeckt nichts');
      final banderole = tester.getRect(find.text('Mut-Buch'));
      expect(r.overlaps(banderole), isFalse);
    });

    testWidgets('erste Reise: keine Reisenzeile', (tester) async {
      await oeffneMutBuch(tester, reisen: 0);
      expect(find.textContaining('Reise'), findsNothing);
    });
  });

  group('R2b-09: „Animationen entfernen“', () {
    Future<void> oeffneSetup(WidgetTester tester) async {
      setView(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SetupScreen(onDone: (_) {})),
        ),
      );
      await frames(tester, 10);
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('Setup/Intro: kein laufender Ticker', (tester) async {
      animationenAusOverride = true;
      await oeffneSetup(tester);
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'Himmel steht still, wenn Animationen aus sind',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Gegenprobe: mit Animationen läuft der Setup-Himmel', (
      tester,
    ) async {
      await oeffneSetup(tester);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
    });
  });

  testWidgets('Level-Ende: Wahl-Knopf liest Baustein, Titel, drei Namen', (
    tester,
  ) async {
    setView(tester);
    await tester.pumpWidget(
      DreamfallApp(
        seed: 3,
        repository: repoMit([testProfil(name: 'Mira', naechstesLevel: 2)]),
      ),
    );
    await frames(tester, 20);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 25);
    final g = spiel(tester);
    g.mutSterneLevel = 2;
    g.session.status = LevelStatus.won;
    await frames(tester, 15);

    expect(find.text('Ein Geschenk!'), findsOneWidget);
    // `level_start` kam schon vor der Karte; die Kette startet 500 ms nach
    // dem Erscheinen der Karte.
    stimme.gesagt.clear();
    await frames(tester, 40);
    expect(stimme.gesagt.take(2), [VoiceLine.nameGrummel, VoiceLine.itemTitel]);
    expect(stimme.gesagt.length, 5, reason: '+ drei Karten-Namen');
    expect(stimme.gesagt.skip(2), everyElement(startsWith('ilabel_')));
    final r = tester.getRect(find.byKey(const ValueKey('vorlesen')));
    expect(r.width, greaterThanOrEqualTo(47.9));
    expect(r.height, greaterThanOrEqualTo(47.9));
  });

  // R3-01/B16: Der Knopf wuchs auf 72 Bühnen-px, `x` blieb bei 70 → rechte
  // Kante bei 142 (Spalte: 128). Der Test prüft jetzt die **rechte Kante**
  // gegen den Bildschirmrand, bei s = 2 und s = 3.
  for (final (name, physB, physH, dpr, sollS) in [
    ('s = 2 (360 × 640 dp)', 720.0, 1280.0, 2.0, 2.0),
    ('s = 3 (400 × 800 dp)', 1200.0, 2400.0, 3.0, 3.0),
  ]) {
    testWidgets(
      '„Überspringen“: rechte Kante im Bild, Schrift ≥ 1,0, Höhe ≥ 48 dp — $name',
      (tester) async {
        tester.view.physicalSize = Size(physB, physH);
        tester.view.devicePixelRatio = dpr;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          DreamfallApp(
            seed: 3,
            repository: repoMit([
              testProfil(name: 'Mira', naechstesLevel: 2, reisen: 1),
            ]),
          ),
        );
        await frames(tester, 20);
        await tapText(tester, 'Mira');
        await tapText(tester, 'Weiter träumen');
        await frames(tester, 25);
        final g = spiel(tester);
        g.mutSterneLevel = 2;
        g.session.status = LevelStatus.won;
        await frames(tester, 15);
        await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
        await frames(tester, 5);
        await tester.pump(const Duration(milliseconds: 2600));
        await frames(tester, 5);
        await tapKey(tester, 'ende-weiter', nach: 25);

        final knopf = find.byKey(const ValueKey('ueberspringen'));
        expect(knopf, findsOneWidget);
        final k = tester.getRect(knopf);
        expect(k.height, greaterThanOrEqualTo(47.9), reason: 'B12: ≥ 48 dp');
        final s = k.width / 84;
        expect(s, closeTo(sollS, 0.01), reason: 'Bühnen-Skalierung der View');
        final breiteDp = physB / dpr;
        expect(
          k.right,
          lessThanOrEqualTo(breiteDp + 0.01),
          reason: 'R3-01/B16: rechte Kante liegt außerhalb des Bildschirms',
        );
        expect(k.left, greaterThanOrEqualTo(0));
        final text = tester.getRect(find.text('Überspringen'));
        expect(
          text.width,
          greaterThanOrEqualTo(12 * 6 * 1.0 * s * 0.99),
          reason: 'B12/R2b-07: Schrift mindestens Stufe 1,0 (8.4)',
        );
        expect(
          text.right,
          lessThanOrEqualTo(k.right + 0.01),
          reason: 'R3-01/B16: die Beschriftung endet nicht hinter dem Knopf',
        );
        expect(find.byKey(const ValueKey('vorlesen')), findsOneWidget);
      },
    );
  }
}
