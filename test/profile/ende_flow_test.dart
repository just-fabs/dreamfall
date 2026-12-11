import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/profile_rig.dart';

/// Feature B im Spiel: Levelende (4.3), Ende-Auswahl (4.4),
/// Zwischensequenz (4.5), Finale und Abspann (4.7–4.9).

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<InMemoryProfilRepository> _start(
  WidgetTester tester,
  List<Profil> profile,
) async {
  setView(tester);
  final repo = repoMit(profile);
  await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
  await frames(tester, 20);
  return repo;
}

/// Spiel starten und das Level sofort gewinnen.
Future<DreamfallGame> _gewinne(WidgetTester tester, {int sterne = 2}) async {
  await tapText(tester, 'Weiter träumen');
  await frames(tester, 25);
  final g = _game(tester);
  g.mutSterneLevel = sterne;
  g.session.status = LevelStatus.won;
  await frames(tester, 15);
  return g;
}

/// Ende wählen und die 2,5 s Animation abwarten.
Future<void> _waehleEnde(WidgetTester tester, {int karte = 0}) async {
  await tester.tap(find.byKey(ValueKey('ende-karte-$karte')));
  await frames(tester, 5);
  await tester.pump(const Duration(milliseconds: 2600));
  await frames(tester, 5);
  await tapKey(tester, 'ende-weiter', nach: 25);
}

void main() {
  setUp(() => Sfx.out = SilentAudio());
  tearDown(() => Sfx.einstellungen(const Einstellungen()));

  testWidgets('Levelende: 3 Items, Tippen wählt, Animation, Speichern', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, 'Mira');
    await _gewinne(tester);

    expect(find.text('Ein Geschenk!'), findsOneWidget);
    expect(find.textContaining('ist ganz'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(ValueKey('ende-karte-$i')), findsOneWidget);
    }
    // Vor der Wahl wird nichts gespeichert.
    expect(gespeicherteProfile(repo).single.geschafft[0], isFalse);

    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    // Während der Animation gibt es kein „Weiter“.
    expect(find.byKey(const ValueKey('ende-weiter')), findsNothing);
    await tester.pump(const Duration(milliseconds: 2600));
    await frames(tester, 5);
    expect(find.byKey(const ValueKey('ende-weiter')), findsOneWidget);
    await tapKey(tester, 'ende-weiter', nach: 25);

    expect(find.text('Guten Morgen!'), findsOneWidget);
    final p = gespeicherteProfile(repo).single;
    expect(p.geschafft[0], isTrue);
    expect(p.sterneLevel[0], 2);
    expect(p.itemLevel[0], isNotNull);
    expect(p.naechstesLevel, 2);
    expect(p.grummelStufe, 0, reason: 'Level 3–4 wäre Stufe 1');

    // „Nächste Nacht“ startet Level 2.
    await tapText(tester, 'Nächste Nacht', nach: 25);
    expect(_game(tester).level, 2);
  });

  testWidgets('Nach Level 2: Zwischensequenz mit Spec-Texten, dann Karte', (
    tester,
  ) async {
    final repo = await _start(tester, [
      testProfil(name: 'Mira', naechstesLevel: 2),
    ]);
    await tapText(tester, 'Mira');
    await _gewinne(tester);
    await _waehleEnde(tester);

    expect(find.text('Ein Lächeln!'), findsOneWidget);
    expect(find.text(storyText('grummel_1a')), findsOneWidget);
    // Weiter nur per Tippen (kein Auto-Weiter).
    await frames(tester, 90);
    expect(find.text(storyText('grummel_1a')), findsOneWidget);

    await tester.tap(find.byType(ZwischensequenzScreen));
    await frames(tester, 10);
    expect(find.text(storyText('grummel_1b')), findsOneWidget);
    await tester.tap(find.byType(ZwischensequenzScreen));
    await frames(tester, 15);

    expect(find.text('Guten Morgen!'), findsOneWidget);
    final p = gespeicherteProfile(repo).single;
    expect(p.grummelStufe, 1);
    expect(p.hoechsteGrummelStufe, 1);
  });

  testWidgets('Level 16: Finale, Abspann, Mut-Buch, „Nochmal träumen“', (
    tester,
  ) async {
    final repo = await _start(tester, [
      testProfil(name: 'Mira', naechstesLevel: 16).copyWith(
        grummelStufe: 7,
        hoechsteGrummelStufe: 7,
        sterneLevel: [4, 3, ...List.filled(14, 0)],
        geschafft: [for (var i = 0; i < 16; i++) i < 15],
      ),
    ]);
    await tapText(tester, 'Mira');
    await _gewinne(tester, sterne: 4);

    // Level 16 hat keine Auswahl, sondern das Finale.
    expect(find.text('Ein Geschenk!'), findsNothing);
    expect(find.text(storyText('finale_1')), findsOneWidget);

    await tester.tap(find.byType(FinaleScreen));
    await frames(tester, 8);
    await tester.tap(find.byType(FinaleScreen));
    await frames(tester, 8);
    // Bild 3: das Nachtlicht wird angetippt.
    expect(find.byKey(const ValueKey('finale-nachtlicht')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('finale-nachtlicht')));
    await frames(tester, 8);
    expect(find.text('Traumwächter!'), findsOneWidget);

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, 8);
    }
    await tester.tap(find.byType(FinaleScreen));
    await frames(tester, 15);
    expect(find.text(storyText('abspann_1')), findsOneWidget);

    var p = gespeicherteProfile(repo).single;
    expect(p.itemLevel[15], 'nachtlicht');
    expect(p.geschafft[15], isTrue);
    expect(p.sterneLevel[15], 4);
    expect(p.grummelStufe, 8);

    // B4: Jedes Abspann-Bild bleibt mindestens 3 s stehen.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byType(AbspannScreen));
      await frames(tester, 8);
    }
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Danke fürs\nTräumen!'), findsOneWidget);
    await tapKey(tester, 'abspann-mutbuch', nach: 30);

    // Mut-Buch in der Variante „Reise fertig“ (4.9): Banderole und
    // Veränderungs-Name tragen beide „Traumwächter!“.
    expect(find.text('Traumwächter!'), findsNWidgets(2));
    // R2b-08 / R2-02: „Reise 2“ erst, wenn die zweite Reise läuft.
    expect(find.textContaining('Reise 2'), findsNothing);
    expect(find.text('Du hast alle Level\ngeschafft.'), findsOneWidget);
    p = gespeicherteProfile(repo).single;
    expect(p.abspannGesehen, isTrue);
    expect(p.reisen, 1);
    expect(p.reiseFertig, isTrue);

    await tapKey(tester, 'nochmal-traeumen', nach: 30);
    expect(_game(tester).level, 1);
    final neu = gespeicherteProfile(repo).single;
    expect(neu.naechstesLevel, 1);
    expect(neu.grummelStufe, 0);
    expect(neu.mutSterne, 11, reason: 'Mut-Sterne bleiben (4 + 3 + 4)');
    expect(neu.abspannGesehen, isTrue);
  });

  testWidgets('R4-06: Doppeltipp auf die Schlusskarte zählt die Reise nur einmal', (
    tester,
  ) async {
    final repo = await _start(tester, [
      testProfil(name: 'Mira', naechstesLevel: 16).copyWith(
        grummelStufe: 7,
        hoechsteGrummelStufe: 7,
        sterneLevel: [4, 3, ...List.filled(14, 0)],
        geschafft: [for (var i = 0; i < 16; i++) i < 15],
      ),
    ]);
    await tapText(tester, 'Mira');
    await _gewinne(tester, sterne: 4);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, 8);
    }
    await tester.tap(find.byKey(const ValueKey('finale-nachtlicht')));
    await frames(tester, 8);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, i == 2 ? 15 : 8);
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byType(AbspannScreen));
      await frames(tester, 8);
    }
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Danke fürs\nTräumen!'), findsOneWidget);

    // Zweimal im selben Frame: kein pump zwischen den Tipps.
    final knopf = find.byKey(const ValueKey('abspann-mutbuch'));
    await tester.tap(knopf);
    await tester.tap(knopf, warnIfMissed: false);
    await frames(tester, 30);

    expect(find.text('Du hast alle Level\ngeschafft.'), findsOneWidget);
    final p = gespeicherteProfile(repo).single;
    expect(p.abspannGesehen, isTrue);
    expect(p.reisen, 1, reason: 'zwei Tipps dürfen nur eine Reise zählen');
  });

  testWidgets('A2 nach dem Abspann: „Nochmal träumen“ statt „Weiter“', (
    tester,
  ) async {
    final repo = await _start(tester, [
      testProfil(name: 'Mira', naechstesLevel: 16).copyWith(
        abspannGesehen: true,
        grummelStufe: 8,
        hoechsteGrummelStufe: 8,
        reisen: 1,
      ),
    ]);
    await tapText(tester, 'Mira');
    expect(find.text(storyText('profil_hub_fertig')), findsOneWidget);
    expect(find.text('Nochmal träumen'), findsOneWidget);
    expect(find.text('Weiter träumen'), findsNothing);

    await tapKey(tester, 'hub-nochmal', nach: 30);
    expect(_game(tester).level, 1);
    final p = gespeicherteProfile(repo).single;
    expect(p.naechstesLevel, 1);
    expect(p.grummelStufe, 0);
    expect(p.reisen, 1);
  });

  testWidgets('Mut-Buch und A2 zeigen die gespeicherte Stufe', (tester) async {
    await _start(tester, [
      testProfil(
        name: 'Mira',
        naechstesLevel: 10,
      ).copyWith(grummelStufe: 4, hoechsteGrummelStufe: 5),
    ]);
    await tapText(tester, 'Mira');
    await tapKey(tester, 'mutbuch');
    expect(find.text('Stufe 5 von 8'), findsOneWidget);
    expect(find.text('Hält\nHändchen'), findsOneWidget);
  });

  testWidgets('Ende-Auswahl ohne Profil speichert nicht, Ablauf gleich', (
    tester,
  ) async {
    setView(tester);
    await tester.pumpWidget(
      const DreamfallApp(seed: 3, setup: PlayerSetup(name: 'Max')),
    );
    await frames(tester, 30);
    final g = _game(tester);
    g.session.status = LevelStatus.won;
    await frames(tester, 15);
    expect(find.text('Ein Geschenk!'), findsOneWidget);
    await _waehleEnde(tester, karte: 1);
    expect(find.text('Guten Morgen!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('B3: „Überspringen“ in der zweiten Reise, nicht in der ersten', (
    tester,
  ) async {
    // Erste Reise: kein Überspringen (4.9).
    await _start(tester, [testProfil(name: 'Mira', naechstesLevel: 2)]);
    await tapText(tester, 'Mira');
    await _gewinne(tester);
    await _waehleEnde(tester);
    expect(find.text('Ein Lächeln!'), findsOneWidget);
    expect(find.byKey(const ValueKey('ueberspringen')), findsNothing);
  });

  testWidgets('B3: „Überspringen“ führt zur Geschafft-Karte', (tester) async {
    await _start(tester, [
      testProfil(name: 'Mira', naechstesLevel: 2, reisen: 1),
    ]);
    await tapText(tester, 'Mira');
    await _gewinne(tester);
    await _waehleEnde(tester);
    expect(find.text('Ein Lächeln!'), findsOneWidget);

    await tapKey(tester, 'ueberspringen', nach: 15);
    expect(find.text('Guten Morgen!'), findsOneWidget);
    expect(find.text(storyText('grummel_1b')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('B3: „Überspringen“ im Finale speichert Level 16', (tester) async {
    final repo = await _start(tester, [
      testProfil(
        name: 'Mira',
        naechstesLevel: 16,
        reisen: 1,
        sterne: [4, 3, ...List.filled(14, 0)],
        geschafft: [for (var i = 0; i < 16; i++) i < 15],
      ),
    ]);
    await tapText(tester, 'Mira');
    await _gewinne(tester, sterne: 4);
    expect(find.text(storyText('finale_1')), findsOneWidget);

    await tapKey(tester, 'ueberspringen', nach: 15);
    expect(find.text(storyText('abspann_1')), findsOneWidget);
    final p = gespeicherteProfile(repo).single;
    expect(p.geschafft[15], isTrue, reason: 'Level 16 bleibt gespeichert');
    expect(p.itemLevel[15], 'nachtlicht');
    expect(p.grummelStufe, 8);
  });
}
