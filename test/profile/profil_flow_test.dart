import 'dart:convert';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/descriptions.dart';
import 'package:dreamfall/minigames/erklaerung_kurz.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/profile/eltern_screens.dart';
import 'package:dreamfall/ui/profile/buehne.dart';

import '../helpers/profile_rig.dart';

late SilentAudio _audio;

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<InMemoryProfilRepository> _start(
  WidgetTester tester,
  List<Profil> profile, {
  Einstellungen einstellungen = const Einstellungen(),
  InMemoryProfilRepository? repo,
}) async {
  setView(tester);
  final r = repo ?? repoMit(profile, einstellungen: einstellungen);
  await tester.pumpWidget(DreamfallApp(seed: 3, repository: r));
  await frames(tester, 20);
  return r;
}

/// Kinder-Ablauf bis Level 1: Figur → Begleiter → Intro → Albtraum.
Future<void> _kinderAblauf(
  WidgetTester tester, {
  String name = 'Mira',
  String albtraum = 'Wusel',
  bool ueberspringen = false,
}) async {
  expect(find.text('Wer bist du?'), findsOneWidget);
  await tester.enterText(find.byType(TextField), name);
  await frames(tester, 10);
  await tapText(tester, 'Weiter');
  expect(find.text('Wer kommt mit?'), findsOneWidget);
  await tapText(tester, 'Weiter');
  if (ueberspringen) {
    await tapText(tester, 'Überspringen');
  } else {
    expect(find.text('Überspringen'), findsNothing);
    for (var i = 0; i < 3; i++) {
      await tapText(tester, 'Weiter');
    }
  }
  expect(find.text('Dein Monsterchen'), findsOneWidget);
  await tapText(tester, albtraum);
  await tapText(tester, "Los geht's");
  await frames(tester, 30);
}

Future<void> _zumMenue(WidgetTester tester) async {
  await tapKey(tester, 'zahnrad');
  await loeseSperre(tester);
  expect(find.text('Ton'), findsOneWidget);
}

void main() {
  setUp(() {
    _audio = SilentAudio();
    Sfx.out = _audio;
    // R2b-10(b): der statische Sperr-Zustand darf nicht zwischen Tests wandern.
    ElternSperreScreen.sperreZuruecksetzen();
  });
  tearDown(() {
    Sfx.musikLeise(false);
    Sfx.einstellungen(const Einstellungen());
  });

  testWidgets(
    'Erststart: Willkommen → Sperre → Einrichtung → Kinder-Ablauf → Level 1, '
    'Profil wird erst am Ende gespeichert',
    (tester) async {
      final repo = await _start(
        tester,
        const [],
        repo: InMemoryProfilRepository(),
      );

      // A1 Willkommen
      expect(find.text('Dreamfall'), findsOneWidget);
      expect(find.text('Einrichten'), findsOneWidget);
      expect(find.text('Wer träumt?'), findsNothing);

      await tapText(tester, 'Einrichten');
      // A3 Sperre
      expect(find.text('Für Eltern'), findsOneWidget);
      expect(find.textContaining('×'), findsOneWidget);
      await loeseSperre(tester);

      // A4a Alter: keine Vorauswahl, Weiter erst nach Wahl
      expect(find.text('Wie alt ist\ndas Kind?'), findsOneWidget);
      await tapText(tester, 'Weiter');
      expect(find.text('Wie alt ist\ndas Kind?'), findsOneWidget);
      await tapText(tester, '7');
      await tapText(tester, 'Weiter');

      // A4b Gruselstufe: Kuscheltier vorausgewählt
      expect(find.text('Wie schnell kommt\nder Nebel?'), findsOneWidget);
      await tapText(tester, 'Flott');
      await tapText(tester, 'Weiter');

      // A4c Übergabe
      expect(find.text('Los!'), findsOneWidget);
      expect(find.text('Fertig! Gib das Gerät\njetzt dem Kind.'), findsOneWidget);
      await tapText(tester, 'Los!');

      // Kinder-Ablauf: noch nichts gespeichert (kein halbes Profil)
      expect(find.text('Wer bist du?'), findsOneWidget);
      expect(repo.store.daten[KeyValueProfilRepository.profileKey], isNull);
      await _kinderAblauf(tester);

      expect(find.text('Level 1'), findsOneWidget);
      final p = gespeicherteProfile(repo).single;
      expect(p.slot, 1);
      expect(p.name, 'Mira');
      expect(p.albtraumName, 'Wusel');
      expect(p.alter, 7);
      expect(p.gruselstufe, Gruselstufe.abenteuer);
      for (final e in p.schwierigkeit.entries) {
        expect(
          e.value,
          e.key == MinigameType.lichterAus ? 0 : 3,
          reason: 'Alter 7 → R3 (${e.key.name})',
        );
      }
      expect(p.naechstesLevel, 1);
      expect(gespeicherteEinstellungen(repo).letztesProfil, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Zweites Profil: Intro lässt sich überspringen, Slot 2', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    expect(find.text('Neues Profil'), findsNothing);
    expect(find.text('+ Neues Profil'), findsOneWidget);
    await tapText(tester, '+ Neues Profil');
    await loeseSperre(tester);
    await tapText(tester, '4');
    await tapText(tester, 'Weiter');
    await tapText(tester, 'Weiter');
    await tapText(tester, 'Los!');
    await _kinderAblauf(tester, name: 'Ben', ueberspringen: true);
    expect(find.text('Level 1'), findsOneWidget);
    final ps = gespeicherteProfile(repo);
    expect(ps.map((p) => p.slot), [1, 2]);
    expect(ps.last.name, 'Ben');
    expect(ps.last.alter, 4);
    expect(ps.last.schwierigkeit.values, everyElement(0));
    expect(ps.last.gruselstufe, Gruselstufe.kuscheltier);
  });

  testWidgets('App-Neustart: Profilkarten, Weiterspielen bei gespeichertem Level',
      (tester) async {
    final repo = await _start(
      tester,
      [
        testProfil(name: 'Mira', slot: 1, naechstesLevel: 3, sterne: [
          4, 3, ...List.filled(14, 0),
        ]),
        testProfil(name: 'Ben', slot: 2, alter: 8),
      ],
      einstellungen: const Einstellungen(letztesProfil: 2),
    );
    expect(find.text('Wer träumt?'), findsOneWidget);
    expect(find.text('Mira'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('7'), findsOneWidget, reason: 'Mut-Sterne von Mira');
    expect(find.text('+ Neues Profil'), findsOneWidget);

    await tapText(tester, 'Mira');
    // A2
    expect(find.text('Level 3'), findsOneWidget);
    expect(find.text('Wolkenwiese'), findsOneWidget);
    expect(find.text('Schön, dass\ndu da bist!\nWeiter träumen?'), findsOneWidget);
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    expect(find.text('Level 3'), findsOneWidget);
    expect(_game(tester).level, 3);
    expect(gespeicherteEinstellungen(repo).letztesProfil, 1);
  });

  testWidgets('A1 mit 4 Profilen und 10-Zeichen-Namen: keine Neues-Profil-Karte, '
      'kein Überlauf', (tester) async {
    await _start(tester, [
      testProfil(slot: 1, name: 'WWWWWWWWWW'),
      testProfil(slot: 2, name: 'MMMMMMMMMM'),
      testProfil(slot: 3, name: 'Emma'),
      testProfil(slot: 4, name: 'Jonathan'),
    ]);
    expect(find.text('WWWWWWWWWW'), findsOneWidget);
    expect(find.text('MMMMMMMMMM'), findsOneWidget);
    expect(find.text('+ Neues Profil'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A1: zuletzt gespieltes Profil ist gold umrahmt, Reihenfolge fest',
      (tester) async {
    await _start(
      tester,
      [
        testProfil(slot: 1, name: 'Anna'),
        testProfil(slot: 2, name: 'Ben'),
        testProfil(slot: 3, name: 'Cleo'),
      ],
      einstellungen: const Einstellungen(letztesProfil: 2),
    );
    final karten = tester
        .widgetList<PixelKarte>(find.byType(PixelKarte))
        .where((k) => k.w == 112 && k.h == 40 && !k.gestrichelt)
        .toList();
    expect(karten.map((k) => k.gewaehlt), [false, true, false]);
    final y = [
      for (final n in ['Anna', 'Ben', 'Cleo']) tester.getTopLeft(find.text(n)).dy,
    ];
    expect(y[0] < y[1] && y[1] < y[2], isTrue, reason: 'Anlege-Reihenfolge');
  });

  testWidgets('Profil löschen: doppelte Bestätigung, 300 ms Sperre, Slot bleibt',
      (tester) async {
    final repo = await _start(tester, [
      testProfil(slot: 1, name: 'Mira'),
      testProfil(slot: 2, name: 'Ben'),
    ]);
    await _zumMenue(tester);
    expect(find.text('Mira'), findsOneWidget);

    // Dialog 1: „Behalten“ bricht ab.
    await tapKey(tester, 'loeschen-1');
    expect(find.text('Profil löschen?'), findsOneWidget);
    await tapText(tester, 'Behalten');
    expect(find.text('Profil löschen?'), findsNothing);
    expect(gespeicherteProfile(repo), hasLength(2));

    // Dialog 1 → 2, direkt danach „Endgültig löschen“ wird ignoriert.
    await tapKey(tester, 'loeschen-1');
    await tapText(tester, 'Weiter', nach: 1);
    expect(find.text('Wirklich alles löschen?'), findsOneWidget);
    await tester.tap(find.text('Endgültig löschen'), warnIfMissed: false);
    await frames(tester, 3);
    expect(find.text('Wirklich alles löschen?'), findsOneWidget);
    expect(gespeicherteProfile(repo), hasLength(2));

    await frames(tester, 30); // > 300 ms
    await tapText(tester, 'Endgültig löschen', nach: 20);
    expect(find.text('Wirklich alles löschen?'), findsNothing);
    final rest = gespeicherteProfile(repo);
    expect(rest.map((p) => p.slot), [2]);
    expect(rest.single.name, 'Ben');
    expect(find.text('Profil gelöscht'), findsOneWidget);
    expect(find.text('Mira'), findsNothing);
  });

  testWidgets('Letztes Profil löschen → Willkommen', (tester) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await _zumMenue(tester);
    await tapKey(tester, 'loeschen-1');
    await tapText(tester, 'Weiter', nach: 0);
    await frames(tester, 30);
    await tapText(tester, 'Endgültig löschen', nach: 20);
    expect(gespeicherteProfile(repo), isEmpty);
    expect(find.text('Einrichten'), findsOneWidget);
  });

  testWidgets('Löschen schlägt fehl → Dialog „Nochmal“, Profil bleibt', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await _zumMenue(tester);
    repo.store.schreibenSchlaegtFehl = true;
    await tapKey(tester, 'loeschen-1');
    await tapText(tester, 'Weiter', nach: 0);
    await frames(tester, 30);
    await tapText(tester, 'Endgültig löschen', nach: 20);
    expect(find.textContaining('nicht gelöscht werden'), findsOneWidget);
    expect(gespeicherteProfile(repo), hasLength(1));
    repo.store.schreibenSchlaegtFehl = false;
    await tapText(tester, 'Nochmal', nach: 20);
    expect(gespeicherteProfile(repo), isEmpty);
  });

  testWidgets('Mut-Buch zeigt Sterne und Sticker, keine Bestenliste', (
    tester,
  ) async {
    await _start(tester, [
      testProfil(
        name: 'Mira',
        naechstesLevel: 3,
        sterne: [4, 3, ...List.filled(14, 0)],
        geschafft: [true, true, ...List.filled(14, false)],
      ),
      testProfil(slot: 2, name: 'Ben', sterne: [1, ...List.filled(15, 0)]),
    ]);
    await tapText(tester, 'Mira');
    await tapKey(tester, 'mutbuch');
    expect(find.text('Mut-Buch'), findsOneWidget);
    expect(find.text('7'), findsOneWidget, reason: '4 + 3 Mut-Sterne');
    expect(find.text('Wolkenwiese'), findsOneWidget);
    expect(find.text('Unterwasser-Traum'), findsOneWidget);
    expect(find.text('1'), findsOneWidget, reason: 'Sticker Level 1');
    expect(find.text('2'), findsOneWidget, reason: 'Sticker Level 2');
    expect(find.text('3'), findsNothing, reason: 'nächstes Level: nur Pfeil');
    // B9: Level 3 heißt Stufe 1 (stufeNachLevel(2)), nicht 0.
    expect(find.text('Stufe 1 von 8'), findsOneWidget);
    expect(find.text('Rundes\nLächeln'), findsOneWidget);
    expect(find.text('Ben'), findsNothing, reason: 'kein Vergleich');
    expect(tester.takeException(), isNull);

    // Weiter träumen startet bei naechstesLevel.
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 20);
    expect(_game(tester).level, 3);
  });

  testWidgets('Zurück-Taste im Level: Pause-Karte, Nebel/Uhr stehen, Musik leiser',
      (tester) async {
    await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    final g = _game(tester);
    g.session.started = true;
    await frames(tester, 60);
    final vorher = g.session.fog.remainingSeconds;
    expect(vorher, lessThan(g.session.fog.timeLimit));
    expect(find.text('Pause'), findsNothing);

    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Ich warte hier\nauf dich.'), findsOneWidget);
    expect(g.session.paused, isTrue);
    expect(_audio.musikLautstaerke, closeTo(0.35 * 0.2, 1e-9));
    final beiPause = g.session.fog.remainingSeconds;
    await frames(tester, 120);
    expect(g.session.fog.remainingSeconds, closeTo(beiPause, 0.001));

    // Nochmal Zurück = Weiter träumen.
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    expect(find.text('Pause'), findsNothing);
    expect(g.session.paused, isFalse);
    expect(_audio.musikLautstaerke, closeTo(0.35, 1e-9));
    await frames(tester, 60);
    expect(g.session.fog.remainingSeconds, lessThan(beiPause));

    // „Zum Start“ verliert nur das laufende Level.
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    expect(find.text('Dein Level beginnt\ndann von vorn.'), findsOneWidget);
    await tapText(tester, 'Zum Start');
    expect(find.text('Wer träumt?'), findsOneWidget);
    expect(_audio.musikLautstaerke, closeTo(0.35, 1e-9));
  });

  testWidgets('Pause: Weiter-Knopf und Mut-Buch-Knopf', (tester) async {
    await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 20);
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    await tapText(tester, 'Weiter träumen');
    expect(find.text('Pause'), findsNothing);
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    await tapText(tester, 'Mut-Buch');
    expect(find.text('Stufe 0 von 8'), findsOneWidget);
  });

  testWidgets('Level geschafft: Sterne (Maximum), geschafft, naechstesLevel', (
    tester,
  ) async {
    final repo = await _start(tester, [
      testProfil(name: 'Mira', sterne: [2, ...List.filled(15, 0)]),
    ]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    final g = _game(tester);
    g.mutSterneLevel = 1; // weniger als der gespeicherte Bestwert
    g.session.status = LevelStatus.won;
    await frames(tester, 15);

    // Gutes Ende wählen (4.4), danach wird gespeichert (3.11).
    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    await tester.pump(const Duration(milliseconds: 2600));
    await frames(tester, 5);
    await tapKey(tester, 'ende-weiter', nach: 20);
    var p = gespeicherteProfile(repo).single;
    expect(p.geschafft[0], isTrue);
    expect(p.sterneLevel[0], 2, reason: 'Maximum, nie abziehen');
    expect(p.naechstesLevel, 2);

    // Zweiter Durchgang (Level 2) mit mehr Sternen erhöht.
    g.nextLevel();
    await frames(tester, 10);
    expect(g.level, 2);
    g.mutSterneLevel = 4;
    g.session.status = LevelStatus.won;
    await frames(tester, 15);
    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    await tester.pump(const Duration(milliseconds: 2600));
    await frames(tester, 5);
    await tapKey(tester, 'ende-weiter', nach: 20);
    // Nach Level 2 kommt die Zwischensequenz (4.5), dann die Karte.
    expect(find.text('Ein Lächeln!'), findsOneWidget);
    await tester.tap(find.byType(ZwischensequenzScreen));
    await frames(tester, 10);
    await tester.tap(find.byType(ZwischensequenzScreen));
    await frames(tester, 15);
    p = gespeicherteProfile(repo).single;
    expect(p.sterneLevel[1], 4);
    expect(p.mutSterne, 6);
    expect(p.naechstesLevel, 3);
  });

  testWidgets('B2: Geschafft-Karte bietet „Mut-Buch“ und zeigt das Aufwach-Bild', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    final g = _game(tester);
    g.mutSterneLevel = 2;
    g.session.status = LevelStatus.won;
    await frames(tester, 15);
    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    await tester.pump(const Duration(milliseconds: 2600));
    await frames(tester, 5);
    await tapKey(tester, 'ende-weiter', nach: 25);

    // Level 1 hat keine Zwischensequenz: direkt die Geschafft-Karte.
    expect(find.text('Guten Morgen!'), findsOneWidget);
    expect(find.text('Nächste Nacht'), findsOneWidget);
    expect(find.text('Mut-Buch'), findsOneWidget, reason: 'zweiter Weg (4.3)');
    // Das Level ist gespeichert, bevor der zweite Weg gegangen wird.
    final p = gespeicherteProfile(repo).single;
    expect(p.geschafft[0], isTrue);

    await tapKey(tester, 'karte-zweit', nach: 40);
    expect(find.text('Guten Morgen!'), findsNothing);
    // Level 1 → Stufe 0 (4.1), und das Mut-Buch ist offen.
    expect(find.text('Stufe 0 von 8'), findsOneWidget);
    expect(find.text('Mut-Buch'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('B5: Plättchen zeigt das gewählte Item, Kopf zeigt „Reise 2“', (
    tester,
  ) async {
    await _start(tester, [
      testProfil(
        name: 'Mira',
        naechstesLevel: 3,
        sterne: [4, 3, ...List.filled(14, 0)],
        geschafft: [true, true, ...List.filled(14, false)],
        items: ItemBestand()
            .mitGeschenk(1, 'seifenblasen')
            .mitGeschenk(2, 'sonnenbrille'),
        reisen: 1,
      ),
    ]);
    await tapText(tester, 'Mira');
    await tapKey(tester, 'mutbuch');
    // 4.9: „Reise 2“ in der Kopfzeile.
    expect(find.text('Reise 2'), findsOneWidget);

    // 3.9/8.5.7: Ein Tipp zeigt den Item-Namen als Wölkchen, startet kein
    // Level.
    await tapKey(tester, 'plattchen-1', nach: 5);
    expect(find.text('Seifenblasen'), findsOneWidget);
    expect(find.text('Mut-Buch'), findsOneWidget);
    // Nach 2 s verschwindet das Wölkchen wieder.
    await tester.pump(const Duration(seconds: 3));
    await frames(tester, 5);
    expect(find.text('Seifenblasen'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('R1-04: Der Leer-Satz im Mut-Buch steht in zwei Zeilen', (
    tester,
  ) async {
    await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, 'Mira');
    await tapKey(tester, 'mutbuch');
    const satz = 'Hier sammelst du\ndeine Mut-Sterne.';
    final t = tester.widget<Text>(find.text(satz));
    expect(t.maxLines, 2, reason: 'R1-04: zwei Zeilen erlaubt');
  });

  testWidgets('Rätsel beendet speichert Schwierigkeit; Erklärungs-Zähler zählt',
      (tester) async {
    final repo = await _start(tester, [testProfil(name: 'Mira', alter: 4)]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    final g = _game(tester);
    expect(g.difficulty.rangFor(MinigameType.sudoku), 0);
    g.currentPuzzle = createPuzzle(MinigameType.sudoku, 0, Random(1));
    g.overlays.add(Overlays.puzzle);
    await frames(tester, 20);
    // Zähler 0: lange Version
    expect(find.text(minigameIntro(MinigameType.sudoku, 0)), findsOneWidget);
    expect(find.byKey(const ValueKey('minigame-erklaeren')), findsNothing);
    await tapKey(tester, 'minigame-los');
    expect(
      gespeicherteProfile(repo).single.erklaerungen[MinigameType.sudoku],
      1,
    );
    // Rätsel fehlerfrei gelöst → schwerer, wird gespeichert.
    g.currentPuzzle = createPuzzle(MinigameType.sudoku, 0, Random(1));
    g.puzzleSolved();
    await frames(tester, 5);
    expect(
      gespeicherteProfile(repo).single.schwierigkeit[MinigameType.sudoku],
      2,
      reason: 'fehlerfrei und sofort (< 30 % der Zeit): R0 + 2 (8.7.5)',
    );
  });

  testWidgets('Ab dem 3. Mal Kurzversion, „Erklären“ zeigt die lange', (
    tester,
  ) async {
    final repo = await _start(tester, [
      testProfil(name: 'Mira').copyWith(
        erklaerungen: {
          for (final t in MinigameType.values) t: kurzAbZaehler,
        },
      ),
    ]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    final g = _game(tester);
    g.currentPuzzle = createPuzzle(MinigameType.sudoku, 3, Random(1));
    g.overlays.add(Overlays.puzzle);
    await frames(tester, 20);
    expect(find.text(minigameKurz(MinigameType.sudoku)), findsOneWidget);
    expect(find.text(minigameIntro(MinigameType.sudoku, 1)), findsNothing);
    await tapKey(tester, 'minigame-erklaeren');
    expect(find.text(minigameIntro(MinigameType.sudoku, 1)), findsOneWidget);
    await tapKey(tester, 'minigame-los');
    expect(
      gespeicherteProfile(repo).single.erklaerungen[MinigameType.sudoku],
      kurzAbZaehler + 1,
    );
  });

  testWidgets('Eltern-Sperre: falsche Antwort, 3 Fehler → 30 s Pause', (
    tester,
  ) async {
    // Die Sperre rechnet mit einer Uhr (R2b-02): im Test eine eigene, die
    // mit den gepumpten Sekunden vorrückt.
    var jetzt = DateTime(2026, 11, 9, 12);
    ElternSperreScreen.uhr = () => jetzt;
    await _start(tester, const []);
    await tapText(tester, 'Einrichten');
    await falscheSperreAntwort(tester);
    expect(find.text('Nicht ganz. Neue Aufgabe!'), findsOneWidget);
    await falscheSperreAntwort(tester);
    await falscheSperreAntwort(tester);
    expect(find.text('Bitte kurz warten: 30'), findsOneWidget);
    jetzt = jetzt.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Bitte kurz warten: 25'), findsOneWidget);
    jetzt = jetzt.add(const Duration(seconds: 25));
    await tester.pump(const Duration(seconds: 25));
    expect(find.textContaining('Bitte kurz warten'), findsNothing);
    // Abbrechen bleibt immer aktiv.
    await tapText(tester, 'Abbrechen');
    expect(find.text('Einrichten'), findsOneWidget);
  });

  testWidgets('Eltern-Menü: Lautstärke wirkt sofort, wird gespeichert; stumm',
      (tester) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await _zumMenue(tester);
    expect(find.text('35 %'), findsOneWidget);
    expect(find.text('80 %'), findsOneWidget);
    expect(find.text('100 %'), findsOneWidget);

    final regler = find.byType(Slider);
    expect(regler, findsNWidgets(3));
    await tester.ensureVisible(regler.first);
    await tester.drag(regler.first, const Offset(-800, 0));
    await frames(tester, 5);
    expect(_audio.musikLautstaerke, 0);
    expect(gespeicherteEinstellungen(repo).lautstaerkeMusik, 0);
    expect(find.text('0 %'), findsOneWidget);

    await tester.ensureVisible(regler.at(1));
    await tester.drag(regler.at(1), const Offset(-800, 0));
    await frames(tester, 5);
    expect(_audio.effekteLautstaerke, 0);
    expect(_audio.played, contains(Sound.pling), reason: 'Hörprobe Effekte');

    await tester.ensureVisible(regler.at(2));
    await tester.drag(regler.at(2), const Offset(-300, 0));
    await frames(tester, 5);
    expect(gespeicherteEinstellungen(repo).lautstaerkeSprache, lessThan(100));

    // Alles stumm: Reglerwerte bleiben, Wirkung 0.
    await tester.drag(regler.first, const Offset(800, 0));
    await frames(tester, 5);
    final musik = gespeicherteEinstellungen(repo).lautstaerkeMusik;
    expect(musik, 100);
    await tapText(tester, 'Alles stumm');
    expect(Sfx.stumm, isTrue);
    expect(_audio.musikLautstaerke, 0);
    final e = gespeicherteEinstellungen(repo);
    expect(e.stumm, isTrue);
    expect(e.lautstaerkeMusik, 100);
  });

  testWidgets('Gespeicherte Lautstärke gilt nach Neustart', (tester) async {
    await _start(
      tester,
      [testProfil(name: 'Mira')],
      einstellungen: const Einstellungen(
        lautstaerkeMusik: 60,
        lautstaerkeEffekte: 30,
      ),
    );
    expect(_audio.musikLautstaerke, closeTo(0.6, 1e-9));
    expect(_audio.effekteLautstaerke, closeTo(0.3, 1e-9));
  });

  testWidgets('Speicherfehler im Kinder-Bereich: Wölkchen einmal bei A1', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 30);
    repo.store.schreibenSchlaegtFehl = true;
    final g = _game(tester);
    g.mutSterneLevel = 2;
    g.session.status = LevelStatus.won;
    await frames(tester, 15);
    // Spiel läuft weiter: kein Dialog, trotz fehlgeschlagenem Speichern.
    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    await tester.pump(const Duration(milliseconds: 2600));
    await frames(tester, 5);
    await tapKey(tester, 'ende-weiter', nach: 20);
    expect(find.textContaining('Konnte nicht'), findsNothing);
    expect(find.text('Speichern hat\nnicht geklappt'), findsNothing);

    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    await tapText(tester, 'Zum Start');
    expect(find.text('Speichern hat\nnicht geklappt'), findsOneWidget);
    await frames(tester, 150);
    expect(find.text('Speichern hat\nnicht geklappt'), findsNothing);
  });

  testWidgets('Speicherfehler im Eltern-Menü: Dialog Nochmal / Später', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira')]);
    await _zumMenue(tester);
    repo.store.schreibenSchlaegtFehl = true;
    await tester.ensureVisible(find.byType(Slider).first);
    await tester.drag(find.byType(Slider).first, const Offset(-800, 0));
    await frames(tester, 5);
    expect(find.textContaining('Konnte nicht'), findsOneWidget);
    repo.store.schreibenSchlaegtFehl = false;
    await tapText(tester, 'Nochmal', nach: 10);
    expect(find.textContaining('Konnte nicht'), findsNothing);
    expect(gespeicherteEinstellungen(repo).lautstaerkeMusik, 0);

    // Zu wenig Platz: eigener Text, „Später“ schließt.
    repo.store.zuWenigPlatz = true;
    await tester.ensureVisible(find.byType(Slider).at(1));
    await tester.drag(find.byType(Slider).at(1), const Offset(-800, 0));
    await frames(tester, 5);
    expect(find.textContaining('zu wenig Platz'), findsOneWidget);
    await tapText(tester, 'Später');
    expect(find.textContaining('zu wenig Platz'), findsNothing);
  });

  testWidgets('Profil bearbeiten: Name, Alter (mit Rückfrage), Gruselstufe', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira', alter: 4)]);
    await _zumMenue(tester);
    await tapKey(tester, 'aendern-1');
    expect(find.text('Profil ändern'), findsOneWidget);

    // Unverändert: Speichern deaktiviert.
    await tapText(tester, 'Speichern');
    expect(find.text('Alter geändert'), findsNothing);
    expect(find.text('Profil ändern'), findsOneWidget);

    // Leerer Name: Fehlertext.
    await tester.enterText(find.byKey(const ValueKey('albtraum-feld')), '');
    await frames(tester, 5);
    expect(find.text('Der Name darf nicht leer sein.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('albtraum-feld')),
      'brumm',
    );
    await frames(tester, 5);
    expect(find.text('5/10'), findsOneWidget);
    await tapText(tester, '9');
    await tapText(tester, 'Schnell');
    await tapText(tester, 'Speichern');
    expect(find.text('Alter geändert'), findsOneWidget);
    await tapText(tester, 'Ja, neu einstellen', nach: 20);

    final p = gespeicherteProfile(repo).single;
    expect(p.albtraumName, 'Brumm');
    expect(p.alter, 9);
    expect(p.gruselstufe, Gruselstufe.spooky);
    for (final e in p.schwierigkeit.entries) {
      expect(
        e.value,
        e.key == MinigameType.lichterAus ? 1 : 5,
        reason: 'Alter 9 → R5 (${e.key.name})',
      );
    }
    expect(p.name, 'Mira', reason: 'Kindname bleibt');
    expect(find.text('Gespeichert'), findsOneWidget);
    expect(find.text('Ton'), findsOneWidget, reason: 'zurück im Menü');
  });

  testWidgets('Alter ändern, „Nein, so lassen“ behält die Schwierigkeit', (
    tester,
  ) async {
    final repo = await _start(tester, [testProfil(name: 'Mira', alter: 4)]);
    await _zumMenue(tester);
    await tapKey(tester, 'aendern-1');
    await tapText(tester, '8');
    await tapText(tester, 'Speichern');
    await tapText(tester, 'Nein, so lassen', nach: 20);
    final p = gespeicherteProfile(repo).single;
    expect(p.alter, 8);
    expect(p.schwierigkeit.values, everyElement(0));
  });

  // B31 / D16: Altersänderung kappt den Hilfe-Vorrat, füllt ihn nie auf.
  for (final f in [
    (von: 5, hilfen: 4, nach: '6', erwartet: 2),
    (von: 6, hilfen: 1, nach: '5', erwartet: 1),
  ]) {
    testWidgets(
      'Alter ${f.von} → ${f.nach}: ${f.hilfen} Hilfen → ${f.erwartet}',
      (tester) async {
        final repo = await _start(tester, [
          testProfil(name: 'Mira', alter: f.von, hilfen: f.hilfen),
        ]);
        await _zumMenue(tester);
        await tapKey(tester, 'aendern-1');
        await tapText(tester, f.nach);
        await tapText(tester, 'Speichern');
        await tapText(tester, 'Nein, so lassen', nach: 20);
        final p = gespeicherteProfile(repo).single;
        expect(p.alter, int.parse(f.nach));
        expect(p.hilfen, f.erwartet);
        // Rohwert in der Datei: Beim Laden würde `fromJson` ohnehin kappen
        // und einen fehlenden Kappen-Schritt beim Speichern verdecken.
        final roh = jsonDecode(
          repo.store.daten[KeyValueProfilRepository.profileKey]!,
        );
        expect((roh['profile'] as List).single['hilfen'], f.erwartet);
      },
    );
  }

  testWidgets('Eltern-Menü: nach 3 Minuten ohne Eingabe zurück zu A1', (
    tester,
  ) async {
    await _start(tester, [testProfil(name: 'Mira')]);
    await _zumMenue(tester);
    await tester.pump(const Duration(minutes: 2));
    expect(find.text('Ton'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await frames(tester, 3);
    expect(find.text('Wer träumt?'), findsOneWidget);
  });

  testWidgets('Defekte Profil-Datei: Hoppla-Karte, Neu anfangen', (
    tester,
  ) async {
    final repo = await _start(
      tester,
      const [],
      repo: InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: '{kaputt',
      }),
    );
    expect(find.text('Hoppla'), findsOneWidget);
    expect(find.text('Wer träumt?'), findsNothing);
    await tapText(tester, 'Für Erwachsene');
    await loeseSperre(tester);
    expect(find.text('Neu anfangen?'), findsOneWidget);
    // Abbrechen: Hoppla bleibt.
    await tapText(tester, 'Abbrechen');
    expect(find.text('Hoppla'), findsOneWidget);
    await tapText(tester, 'Für Erwachsene');
    await loeseSperre(tester);
    await tapText(tester, 'Neu anfangen', nach: 20);
    expect(find.text('Einrichten'), findsOneWidget);
    expect(repo.store.daten[KeyValueProfilRepository.profileKey], isNull);
  });

  testWidgets('Android-Zurück: Einrichtung Schritt für Schritt, Dialog zuerst',
      (tester) async {
    await _start(tester, [testProfil(name: 'Mira')]);
    await tapText(tester, '+ Neues Profil');
    await loeseSperre(tester);
    await tapText(tester, '5');
    await tapText(tester, 'Weiter');
    expect(find.text('Wie schnell kommt\nder Nebel?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    expect(find.text('Wie alt ist\ndas Kind?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    expect(find.text('Wer träumt?'), findsOneWidget);
  });
}
