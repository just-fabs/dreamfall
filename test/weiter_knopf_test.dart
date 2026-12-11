import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/profile/buehne.dart';
import 'package:dreamfall/ui/setup_screen.dart';
import 'package:dreamfall/ui/weiter_knopf.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Weiter-Knöpfe (ux-spec 8.4): echte Knöpfe mit Hintergrund, ≥ 48 dp hoch,
/// Schrift ≥ Stufe 1,0, rechte Kante in der Bühne, keine Überlappung.
///
/// Stellen aus der Tabelle 8.4 (Nr. → Test):
///  1 Zwischensequenz → „ZS Bild 1–2“   2 Finale → „Finale Bild 1–6“
///  3 Abspann Bild 1–5 → „Abspann“       4 Abspann Schlusskarte → „Abspann“
///  5 Item-Auswahl (Strang C baut sie um) → nicht hier
///  6/7 Geschafft-Karte → „Geschafft-Karte“   8 Intro → „Setup“
///  9/10 Setup Weiter / Los geht’s → „Setup“
/// 11/12/14/17 bleiben (≥ 26 hoch bzw. Eltern-Grau) → nicht geändert
/// 13 Pause „Zum Start“ → „Pause“   15/18 Minigame-Knöpfe (Strang A) → nicht hier
/// 16 Überspringen → „ZS“, „Finale“, „Setup“ (Intro)
void main() {
  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
    Sprache.einstellungen(const Einstellungen());
  });
  tearDown(() {
    animationenAusOverride = null;
    Sprache.out = StilleStimme();
  });

  DreamfallGame spiel(WidgetTester tester) => tester
      .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
      .game!;

  /// Ansicht mit Bühnen-Skalierung [s] (2: 360 × 640 dp, 3: 400 × 800 dp).
  void ansicht(WidgetTester tester, double s) {
    final dpr = s;
    tester.view.physicalSize = s == 2 ? const Size(720, 1280) : const Size(1200, 2400);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
  }

  /// Prüft einen Knopf gegen 8.4: Widget-Typ mit Hintergrund, Größe, Schrift,
  /// Bühnenrand, keine Überlappung mit den Nachbarknöpfen.
  void pruefe(
    WidgetTester tester,
    Finder f,
    KnopfStil stil,
    double s,
    String ort, {
    double minBreite = 56,
  }) {
    expect(f, findsOneWidget, reason: '$ort: Knopf fehlt');
    final knopf = tester.widget<KinderKnopf>(f);
    expect(knopf.stil, stil, reason: '$ort: Aussehen (Holz-Knopf-Widget)');
    expect(knopf.symbol, isNull, reason: '$ort: Text statt nacktem Symbol');
    final r = tester.getRect(f);
    expect(r.height, greaterThanOrEqualTo(47.9), reason: '$ort: ≥ 48 dp hoch');
    expect(
      r.width,
      greaterThanOrEqualTo(minBreite * s - 0.1),
      reason: '$ort: Breite ≥ $minBreite px',
    );
    final stufe = tester.widget<BuehnenTextStufe>(
      find.descendant(of: f, matching: find.byType(BuehnenTextStufe)),
    );
    expect(stufe.stufe, greaterThanOrEqualTo(1.0), reason: '$ort: Schrift ≥ 1,0');
    final breite = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final buehneRechts = (breite + 128 * s) / 2;
    expect(r.right, lessThanOrEqualTo(buehneRechts + 0.5 * s), reason: '$ort: rechte Kante');
    expect(r.right, lessThanOrEqualTo(breite), reason: '$ort: im Bild');
    expect(r.left, greaterThanOrEqualTo(0));
    // Keine Überlappung mit anderen Knöpfen oder dem Lautsprecher.
    final andere = find.byType(FokusKnopf);
    for (var i = 0; i < andere.evaluate().length; i++) {
      final o = tester.getRect(andere.at(i));
      final selbst = (o.center - r.center).distance < 0.5 &&
          (o.width - r.width).abs() < 0.5;
      if (selbst) continue;
      expect(r.overlaps(o), isFalse, reason: '$ort: überlappt Knopf $o');
    }
    final laut = find.byKey(const ValueKey('vorlesen'));
    if (laut.evaluate().isNotEmpty) {
      expect(r.overlaps(tester.getRect(laut)), isFalse, reason: '$ort: Lautsprecher');
    }
  }

  test('Maße K: 72 × max(22, ⌈56 / s⌉), unten rechts, im 128er-Raster', () {
    expect(weiterBreite, 72);
    expect(weiterHoehe(3), 22);
    expect(weiterHoehe(2.5), 23);
    expect(weiterHoehe(2), 28);
    expect(weiterX, 50);
    expect(weiterX + weiterBreite, lessThanOrEqualTo(128 - 6));
    expect(weiterY(3), 238);
    expect(weiterY(2) + weiterHoehe(2), 260);
    // Lautsprecher links (6, 240, 18, 18) bleibt frei.
    expect(6 + 18, lessThan(weiterX));
    for (final s in [2.0, 2.5, 3.0, 4.0]) {
      expect(weiterHoehe(s) * s, greaterThanOrEqualTo(56), reason: 's=$s');
      expect(zweitHoehe(s) * s, greaterThanOrEqualTo(48), reason: 's=$s');
      expect(zweitHoehe(s), greaterThanOrEqualTo(20));
    }
  });

  for (final s in [2.0, 3.0]) {
    final tag = 's = ${s.toInt()}';

    testWidgets("Setup: Weiter / Los geht's (H) und Überspringen (Z) — $tag", (
      tester,
    ) async {
      ansicht(tester, s);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SetupScreen(onDone: (_) {}, introUeberspringbar: true),
          ),
        ),
      );
      await frames(tester, 10);
      final weiter = find.byKey(const ValueKey('setup-weiter'));
      // Schritt 1 Figur (Stelle 9)
      pruefe(tester, weiter, KnopfStil.haupt, s, 'Setup Figur', minBreite: 84);
      await tester.enterText(find.byType(TextField), 'Mira');
      await frames(tester, 5);
      await tapKey(tester, 'setup-weiter');
      // Schritt 2 Begleiter (Stelle 9)
      expect(find.text('Wer kommt mit?'), findsOneWidget);
      pruefe(tester, weiter, KnopfStil.haupt, s, 'Setup Begleiter', minBreite: 84);
      await tapKey(tester, 'setup-weiter');
      // Intro Bild 1–3 (Stelle 8: der Hauptknopf unten war schon da)
      for (var bild = 1; bild <= 3; bild++) {
        pruefe(tester, weiter, KnopfStil.haupt, s, 'Intro Bild $bild', minBreite: 84);
        pruefe(
          tester,
          find.byKey(const ValueKey('intro-ueberspringen')),
          KnopfStil.holz,
          s,
          'Intro Überspringen',
        );
        if (bild < 3) await tapKey(tester, 'setup-weiter');
      }
      await tapKey(tester, 'setup-weiter');
      // Schritt 4: „Los geht's“ (Stelle 10)
      expect(find.text('Dein Monsterchen'), findsOneWidget);
      expect(find.text("Los geht's"), findsOneWidget);
      expect(find.byKey(const ValueKey('intro-ueberspringen')), findsNothing);
      pruefe(tester, weiter, KnopfStil.haupt, s, "Los geht's", minBreite: 84);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ZS Bild 1–2: Weiter (K) und Überspringen (Z), Geschafft-Karte — $tag', (
      tester,
    ) async {
      ansicht(tester, s);
      await tester.pumpWidget(
        DreamfallApp(
          seed: 3,
          repository: repoMit([testProfil(name: 'Mira', naechstesLevel: 2, reisen: 1)]),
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

      final weiter = find.byKey(const ValueKey('weiter'));
      expect(find.text('Ein Lächeln!'), findsOneWidget);
      for (var bild = 1; bild <= 2; bild++) {
        pruefe(tester, weiter, KnopfStil.weiter, s, 'ZS Bild $bild');
        expect(tester.getRect(weiter).width, closeTo(72 * s, 0.1));
        expect(tester.getRect(weiter).height, closeTo(weiterHoehe(s) * s, 0.1));
        pruefe(
          tester,
          find.byKey(const ValueKey('ueberspringen')),
          KnopfStil.holz,
          s,
          'ZS Überspringen',
        );
        await tapKey(tester, 'weiter', nach: 15);
      }

      // Geschafft-Karte: „Nächste Nacht“ (H, Stelle 6), „Mut-Buch“ (Z, 7)
      expect(find.text('Guten Morgen!'), findsOneWidget);
      // Die Karte skaliert mit dem Spiel-Zoom (`game.pixelScale`, ganzzahlige
      // Gerätepixel je Welt-Pixel, hier 7/3 statt 3), nicht mit der Bühnen-
      // Skalierung der Setup-Screens. Die Spec (Vault 8.4) misst in
      // Bühnen-Pixeln, also gegen den tatsächlichen Maßstab der Karte.
      final sk = spiel(tester).pixelScale.value;
      pruefe(
        tester,
        find.byKey(const ValueKey('karte-haupt')),
        KnopfStil.haupt,
        sk,
        'Geschafft-Karte Nächste Nacht',
        minBreite: 84,
      );
      pruefe(
        tester,
        find.byKey(const ValueKey('karte-zweit')),
        KnopfStil.holz,
        sk,
        'Geschafft-Karte Mut-Buch',
        minBreite: 100,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Finale Bild 1–6 und Abspann Bild 1–5 + Schlusskarte — $tag', (
      tester,
    ) async {
      ansicht(tester, s);
      await tester.pumpWidget(
        DreamfallApp(
          seed: 3,
          repository: repoMit([
            testProfil(name: 'Mira', naechstesLevel: 16).copyWith(
              grummelStufe: 7,
              hoechsteGrummelStufe: 7,
              sterneLevel: [4, 3, ...List.filled(14, 0)],
              geschafft: [for (var i = 0; i < 16; i++) i < 15],
            ),
          ]),
        ),
      );
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = spiel(tester);
      g.mutSterneLevel = 4;
      g.session.status = LevelStatus.won;
      await frames(tester, 15);

      final weiter = find.byKey(const ValueKey('weiter'));
      expect(find.text(storyText('finale_1')), findsOneWidget);
      for (var bild = 1; bild <= 6; bild++) {
        if (bild == 3) {
          // Bild 3 (Nachtlicht) bleibt ohne Weiter-Knopf.
          expect(weiter, findsNothing, reason: 'Finale Bild 3: kein Weiter');
          await tapKey(tester, 'finale-nachtlicht', nach: 10);
          continue;
        }
        pruefe(tester, weiter, KnopfStil.weiter, s, 'Finale Bild $bild');
        await tapKey(tester, 'weiter', nach: 12);
      }

      // Abspann Bild 1–5 (Stelle 3), danach die Schlusskarte (Stelle 4)
      expect(find.text(storyText('abspann_1')), findsOneWidget);
      for (var bild = 1; bild <= 5; bild++) {
        pruefe(tester, weiter, KnopfStil.weiter, s, 'Abspann Bild $bild');
        await tester.pump(const Duration(seconds: 3));
        await tapKey(tester, 'weiter', nach: 12);
      }
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Danke fürs\nTräumen!'), findsOneWidget);
      expect(weiter, findsNothing);
      pruefe(
        tester,
        find.byKey(const ValueKey('abspann-mutbuch')),
        KnopfStil.haupt,
        s,
        'Abspann Schlusskarte',
        minBreite: 100,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Pause: „Zum Start“ (Z) mit Hintergrund — $tag', (tester) async {
      ansicht(tester, s);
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
      pruefe(
        tester,
        find.byKey(const ValueKey('pause-zum-start')),
        KnopfStil.holz,
        s,
        'Pause Zum Start',
        minBreite: 96,
      );
    });
  }
}
