import 'dart:convert';
import 'dart:math';

import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/profil_verwaltung.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart' as rig;
import 'helpers/puzzle_tapper.dart' as tapper;

/// D15: Die Hilfe löst das Rätsel vollständig, 2 Hilfen für die ganze Reise,
/// nach Level 4/8/12 kommt eine zurück (höchstens 2).

Future<void> _atmen(WidgetTester tester) async {
  final flaeche = find.byKey(const ValueKey('atem-flaeche'));
  expect(flaeche, findsOneWidget);
  final g = await tester.startGesture(tester.getCenter(flaeche));
  await tester.pump(const Duration(milliseconds: 2600));
  await g.up();
  await tester.pump(const Duration(milliseconds: 2300));
}

/// Wartet, bis die Hilfe das Rätsel gelöst hat. Die Begleiter-Animation
/// beginnt, wenn die Atemkarte verschwindet, und darf höchstens ~1,5 s dauern.
Future<void> _wartenBisHilfeGeloest(WidgetTester tester, Puzzle p) async {
  var ms = 0;
  var seit = -1;
  for (var i = 0; i < 160 && !p.solved; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    ms += 50;
    if (seit < 0 && find.byKey(const ValueKey('atem-hilfe')).evaluate().isEmpty) {
      seit = ms;
    }
  }
  expect(p.solved, isTrue, reason: 'Hilfe hat das Rätsel nicht gelöst');
  expect(seit, greaterThanOrEqualTo(0));
  expect(ms - seit, lessThanOrEqualTo(1550), reason: 'Animation zu lang');
}

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<ProfilVerwaltung> _frisch([InMemoryProfilRepository? repo]) async {
  final v = ProfilVerwaltung(
    repo ?? InMemoryProfilRepository(),
    jetzt: () => DateTime.utc(2026, 11, 13, 21),
  );
  await v.laden();
  return v;
}

void main() {
  late SilentAudio audio;
  late StilleStimme stimme;

  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
  });
  tearDown(() => Sfx.einstellungen(const Einstellungen()));

  // ------------------------------------------------------- Vorrat (Logik)

  group('Vorrat: Regeln', () {
    test('Erstattung nur nach Level 4, 8, 12 und nur unter 2', () {
      for (var level = 1; level <= 16; level++) {
        for (final max in [2, 4]) {
          for (var hilfen = 0; hilfen <= max; hilfen++) {
            final weltEnde = const {4, 8, 12}.contains(level);
            final erwartet = weltEnde && hilfen < max ? hilfen + 1 : hilfen;
            expect(
              hilfenNachLevel(level, hilfen, max),
              erwartet,
              reason: 'Level $level, Vorrat $hilfen, Höchstwert $max',
            );
            expect(gibtHilfeZurueck(level, hilfen, max), erwartet != hilfen);
          }
        }
      }
      expect(hilfenNachLevel(16, 0, 4), 0, reason: 'Level 16: keine Erstattung');
    });
  });

  group('Vorrat im Profil', () {
    test('neues Profil startet mit 2', () {
      expect(rig.testProfil().hilfen, 2);
      expect(hilfenStartFuer(6), 2);
    });

    test('Höchstwert nach Alter: unter 6 → 4, ab 6 → 2 (D16)', () {
      for (var alter = 4; alter <= 9; alter++) {
        expect(hilfenMaxFuer(alter), alter < 6 ? 4 : 2, reason: 'Alter $alter');
        expect(rig.testProfil(alter: alter).hilfen, hilfenMaxFuer(alter));
      }
    });

    test('Erstattung füllt bis 4 bei Alter 5, nie darüber', () {
      final jetzt = DateTime.utc(2026, 11, 13);
      var p = rig.testProfil(alter: 5, hilfen: 1);
      for (final level in [4, 8, 12]) {
        p = p.mitLevelEnde(level: level, sterne: 2, jetzt: jetzt);
      }
      expect(p.hilfen, 4);
      p = p.mitLevelEnde(level: 4, sterne: 2, jetzt: jetzt);
      expect(p.hilfen, 4, reason: 'nie über 4');
      expect(
        rig.testProfil(alter: 5, hilfen: 0).mitLevelEnde(level: 4, sterne: 2, jetzt: jetzt).hilfen,
        1,
        reason: '+1 je Welt',
      );
    });

    test('Altes Profil (ohne hilfenRegel) unter 6: einmalig auf 4, dann nie wieder', () async {
      // Gespeichert von 1.3.x: Vorrat 1, keine Regel-Marke.
      final alt = rig.testProfil(alter: 5, hilfen: 1).toJson()
        ..remove('hilfenRegel');
      final geladen = Profil.fromJson(alt);
      expect(geladen.hilfen, 4, reason: 'einmalig aufgefüllt');
      // Zwei verbrauchen, speichern, neu laden → 2.
      final nachVerbrauch = geladen.mitHilfeVerbraucht().mitHilfeVerbraucht();
      expect(nachVerbrauch.hilfen, 2);
      final gespeichert = jsonDecode(jsonEncode(nachVerbrauch.toJson()));
      expect(gespeichert['hilfenRegel'], hilfenRegelVersion);
      expect(Profil.fromJson(gespeichert).hilfen, 2, reason: 'nicht erneut gefüllt');
      // Altes Profil ab 6 behält den Vorrat (kein Auffüllen über 2).
      final alt7 = rig.testProfil(alter: 7, hilfen: 1).toJson()..remove('hilfenRegel');
      expect(Profil.fromJson(alt7).hilfen, 1);
      expect(Profil.fromJson(rig.testProfil(alter: 8).toJson()..remove('hilfenRegel')..['hilfen'] = 4).hilfen, 2);
    });

    test('R5-09: Marke steht direkt nach dem Laden in der Datei', () async {
      final pj = rig.testProfil(alter: 5, hilfen: 1).toJson()
        ..remove('hilfenRegel');
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: jsonEncode({
          'schemaVersion': profilSchemaVersion,
          'profile': [pj],
        }),
      });
      final v = await _frisch(repo);
      expect(v.profile.single.hilfen, 4);
      final roh = jsonDecode(repo.store.daten[KeyValueProfilRepository.profileKey]!);
      final p = (roh['profile'] as List).single;
      expect(p['hilfenRegel'], hilfenRegelVersion);
      expect(p['hilfen'], 4);
    });

    test('Über das Repository: Laden → 4, 2 verbrauchen, speichern, neu laden → 2', () async {
      // Datei im Stand 1.3.x: Vorrat 0, keine Regel-Marke.
      final pj = rig.testProfil(alter: 5, hilfen: 0).toJson()
        ..remove('hilfenRegel');
      final repo = InMemoryProfilRepository({
        KeyValueProfilRepository.profileKey: jsonEncode({
          'schemaVersion': profilSchemaVersion,
          'profile': [pj],
        }),
      });
      final v = await _frisch(repo);
      expect(v.profile.single.hilfen, 4);
      await v.hilfeVerbraucht(v.profile.single.slot);
      await v.hilfeVerbraucht(v.profile.single.slot);
      final neu = await _frisch(repo);
      expect(neu.profile.single.hilfen, 2);
    });

    test('2 Hilfen verbrauchen → 0, nie unter 0', () {
      var p = rig.testProfil();
      p = p.mitHilfeVerbraucht();
      expect(p.hilfen, 1);
      p = p.mitHilfeVerbraucht();
      expect(p.hilfen, 0);
      p = p.mitHilfeVerbraucht();
      expect(p.hilfen, 0);
    });

    test('Vorrat überlebt Speichern und Neu-Laden (Neustart)', () async {
      final repo = InMemoryProfilRepository();
      final v = await _frisch(repo);
      final angelegt = await v.anlegen(
        setup: const PlayerSetup(name: 'Mira', albtraumName: 'Puschel'),
        alter: 6,
        gruselstufe: Gruselstufe.kuscheltier,
      );
      final slot = angelegt!.slot;
      expect(v.profil(slot)!.hilfen, 2, reason: 'Alter 6');
      await v.hilfeVerbraucht(slot);
      await v.hilfeVerbraucht(slot);
      expect(v.profil(slot)!.hilfen, 0);

      final neu = await _frisch(repo);
      expect(neu.profil(slot)!.hilfen, 0, reason: 'nach Neustart weiter 0');
    });

    test('JSON-Roundtrip behält den Vorrat', () {
      for (final n in [0, 1, 2, 3, 4]) {
        final p = rig.testProfil(alter: 5, hilfen: n);
        final zurueck = Profil.fromJson(jsonDecode(jsonEncode(p.toJson())));
        expect(zurueck.hilfen, n);
      }
    });

    test('altes Profil ohne Feld (und kaputte Werte) → 2, kein Schemawechsel', () {
      final json = rig.testProfil(hilfen: 0).toJson()..remove('hilfen');
      expect(Profil.fromJson(json).hilfen, 2);
      for (final kaputt in <Object?>['x', null, 1.5, true]) {
        final j = rig.testProfil().toJson()..['hilfen'] = kaputt;
        expect(Profil.fromJson(j).hilfen, 2, reason: '$kaputt');
      }
      expect(Profil.fromJson(rig.testProfil().toJson()..['hilfen'] = 99).hilfen, 2);
      expect(Profil.fromJson(rig.testProfil().toJson()..['hilfen'] = -4).hilfen, 0);
    });

    test('Level 4/8/12 erstatten bei <2, nie über 2, Level 16 nie', () {
      final jetzt = DateTime.utc(2026, 11, 13);
      for (final level in [4, 8, 12]) {
        for (final (vorher, nachher) in [(0, 1), (1, 2), (2, 2)]) {
          final p = rig
              .testProfil(hilfen: vorher)
              .mitLevelEnde(level: level, sterne: 2, jetzt: jetzt);
          expect(p.hilfen, nachher, reason: 'Level $level, Vorrat $vorher');
        }
      }
      for (final level in [1, 2, 3, 5, 6, 7, 9, 10, 11, 13, 14, 15, 16]) {
        final p = rig
            .testProfil(hilfen: 0)
            .mitLevelEnde(level: level, sterne: 2, jetzt: jetzt);
        expect(p.hilfen, 0, reason: 'Level $level erstattet nichts');
      }
    });

    test('Level 4 zweimal schaffen erstattet nicht über 2', () {
      final jetzt = DateTime.utc(2026, 11, 13);
      var p = rig.testProfil(hilfen: 1);
      p = p.mitLevelEnde(level: 4, sterne: 2, jetzt: jetzt);
      expect(p.hilfen, 2);
      p = p.mitLevelEnde(level: 4, sterne: 2, jetzt: jetzt);
      expect(p.hilfen, 2);
      // Auch der Weg ohne Geschenk (mitLevelGeschafft) erstattet gedeckelt.
      p = rig.testProfil(hilfen: 0).mitLevelGeschafft(
        level: 8,
        sterne: 1,
        jetzt: jetzt,
      );
      expect(p.hilfen, 1);
    });

    test('„Nochmal träumen“ setzt den Vorrat auf 2', () {
      final p = rig
          .testProfil(hilfen: 0, reisen: 1, naechstesLevel: 16)
          .nochmalTraeumen(jetzt: DateTime.utc(2026, 11, 13));
      expect(p.hilfen, 2);
      expect(p.naechstesLevel, 1);
      final klein = rig
          .testProfil(alter: 5, hilfen: 0, reisen: 1, naechstesLevel: 16)
          .nochmalTraeumen(jetzt: DateTime.utc(2026, 11, 13));
      expect(klein.hilfen, 4, reason: 'unter 6: Höchstwert 4');
    });
  });

  group('Rang und Sterne', () {
    test('Hilfe-Rätsel zählt wie ein Fehler: kein Rang-Aufstieg', () {
      final ohne = DifficultyTracker(alter: 7, raenge: {MinigameType.rechnen: 3});
      final mit = DifficultyTracker(alter: 7, raenge: {MinigameType.rechnen: 3});
      final a = RechenPuzzle.generate(3, Random(1));
      final b = RechenPuzzle.generate(3, Random(1));
      while (!a.solved) {
        a.answer(a.current.answer);
      }
      expect(b.loeseMitHilfe(), isTrue);
      ohne.record(MinigameType.rechnen, mistakes: a.fehlerFuerRang);
      mit.record(MinigameType.rechnen, mistakes: b.fehlerFuerRang);
      expect(ohne.rangFor(MinigameType.rechnen), 4, reason: 'fehlerfrei: +1');
      expect(mit.rangFor(MinigameType.rechnen), 3, reason: 'Hilfe: wie ein Fehler');
    });
  });

  group('Levelende', () {
    test('LevelEnde meldet die Erstattung, im Finale nie', () {
      final e = LevelEnde.starte(
        level: 4,
        sterne: 2,
        angebot: const <Item>[],
        letztesLevel: false,
        hilfeErstattet: true,
      );
      expect(e.hilfeErstattet, isTrue);
      final f = LevelEnde.starte(
        level: 16,
        sterne: 2,
        angebot: const <Item>[],
        letztesLevel: true,
        hilfeErstattet: true,
      );
      expect(f.hilfeErstattet, isFalse);
      expect(
        LevelEnde.starte(
          level: 3,
          sterne: 2,
          angebot: const <Item>[],
          letztesLevel: false,
        ).hilfeErstattet,
        isFalse,
      );
    });
  });

  // -------------------------------------- Hilfe über die Oberfläche (je Typ)

  group('Hilfe löst das Rätsel (Oberfläche)', () {
    for (final type in topfMinigames) {
      for (final rang in [0, 3, 6]) {
        testWidgets('${type.label} R$rang: Atmen, Begleiter, gelöst', (
          tester,
        ) async {
          rig.setView(tester);
          final p = createPuzzle(type, rang, Random(rang + 11));
          var geloest = false;
          var genutzt = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: minigameViewFor(
                  p,
                  scale: 2,
                  buddy: Begleiter.baeri,
                  hilfen: 2,
                  onHilfeGenutzt: () => genutzt++,
                  onSolved: () => geloest = true,
                  onFailed: () {},
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));
          await tapper.dismissIntro(tester);
          if (type == MinigameType.spieluhr) {
            // Die Spieluhr spielt erst vor, solange ist die Hilfe gesperrt.
            for (var i = 0; i < 400; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }
          expect(p.solved, isFalse);
          await tapper.tapKey(tester, 'hilfe');
          await _atmen(tester);
          await _atmen(tester);
          expect(genutzt, 0, reason: 'erst nach der Begleiter-Animation');
          // Abschluss spätestens ~1,5 s nach der Atemübung.
          await _wartenBisHilfeGeloest(tester, p);
          expect(p.solved, isTrue);
          expect(p.mitHilfe, isTrue);
          expect(p.failed, isFalse);
          expect(genutzt, 1, reason: 'genau eine Hilfe verbraucht');
          // Schattenbilder zeigt die Lösung erst 1 bis 2 s (Spec 10.1) und
          // meldet danach „Geschafft!“, darum bis zu 5 s warten.
          for (var n = 0; n < 50 && !geloest; n++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(geloest, isTrue, reason: 'normaler gelöst-Weg');
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('Vorrat 0: Knopf ausgegraut, hilfe_keine, keine Atemübung', (
      tester,
    ) async {
      rig.setView(tester);
      final p = createPuzzle(MinigameType.sudoku, 1, Random(3));
      final pauses = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: minigameViewFor(
              p,
              scale: 2,
              hilfen: 0,
              onSolved: () {},
              onFailed: () {},
              onPause: pauses.add,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tapper.dismissIntro(tester);
      pauses.clear();
      stimme.gesagt.clear();
      expect(find.text('Keine Hilfe mehr'), findsOneWidget);
      await tapper.tapKey(tester, 'hilfe');
      expect(find.byKey(const ValueKey('atem-flaeche')), findsNothing);
      expect(stimme.gesagt, [VoiceLine.hilfeKeine]);
      expect(pauses, isEmpty);
      expect(p.solved, isFalse);
    });

    testWidgets('Vorrat 1: nach der Hilfe sofort gesperrt', (tester) async {
      rig.setView(tester);
      final p = createPuzzle(MinigameType.rechnen, 0, Random(3));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: minigameViewFor(
              p,
              scale: 2,
              hilfen: 1,
              onSolved: () {},
              onFailed: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tapper.dismissIntro(tester);
      expect(find.text('Hilfe'), findsOneWidget);
      await tapper.tapKey(tester, 'hilfe');
      await _atmen(tester);
      await _atmen(tester);
      await _wartenBisHilfeGeloest(tester, p);
      expect(find.text('Keine Hilfe mehr'), findsOneWidget);
    });
  });

  // ------------------------------------------------- Im Spiel (App + Profil)

  group('Im Spiel', () {
    Future<(DreamfallGame, InMemoryProfilRepository)> start(
      WidgetTester tester,
      Profil profil,
    ) async {
      rig.setView(tester);
      final repo = rig.repoMit([profil]);
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await rig.frames(tester, 20);
      await rig.tapText(tester, 'Mira');
      await rig.tapText(tester, 'Weiter träumen');
      await rig.frames(tester, 25);
      return (_game(tester), repo);
    }

    Future<void> hilfeHolen(WidgetTester tester) async {
      await tapper.tapKey(tester, 'hilfe');
      await _atmen(tester);
      await _atmen(tester);
      await _wartenBisHilfeGeloest(tester, _game(tester).currentPuzzle!);
    }

    testWidgets('2 Hilfen: danach 0, im Profil gespeichert, Knopf gesperrt', (
      tester,
    ) async {
      final (game, repo) = await start(tester, rig.testProfil(name: 'Mira'));
      expect(game.hilfen, 2);

      game.puzzleOeffnen(MinigameType.rechnen);
      await rig.frames(tester, 5);
      await tapper.dismissIntro(tester);
      await hilfeHolen(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(game.hilfen, 1);
      expect(rig.gespeicherteProfile(repo).single.hilfen, 1);
      expect(game.currentPuzzle, isNull, reason: 'gelöst und geschlossen');

      game.puzzleOeffnen(MinigameType.memory);
      await rig.frames(tester, 5);
      await tapper.dismissIntro(tester);
      await hilfeHolen(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(game.hilfen, 0);
      expect(rig.gespeicherteProfile(repo).single.hilfen, 0);

      // Drittes Rätsel: Knopf gesperrt, hilfe_keine.
      game.puzzleOeffnen(MinigameType.sudoku);
      await rig.frames(tester, 5);
      await tapper.dismissIntro(tester);
      stimme.gesagt.clear();
      expect(find.text('Keine Hilfe mehr'), findsOneWidget);
      await tapper.tapKey(tester, 'hilfe');
      expect(find.byKey(const ValueKey('atem-flaeche')), findsNothing);
      expect(stimme.gesagt, contains(VoiceLine.hilfeKeine));
      expect(game.currentPuzzle!.solved, isFalse);
    });

    testWidgets('Neustart: gespeicherter Vorrat steht im neuen Spiel', (
      tester,
    ) async {
      final (_, repo) = await start(
        tester,
        rig.testProfil(name: 'Mira', hilfen: 1),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await rig.frames(tester, 20);
      await rig.tapText(tester, 'Mira');
      await rig.tapText(tester, 'Weiter träumen');
      await rig.frames(tester, 25);
      expect(_game(tester).hilfen, 1);
    });

    testWidgets('Mit Hilfe gelöst: 1 Stern, kein Extra-Stern', (tester) async {
      final (game, _) = await start(tester, rig.testProfil(name: 'Mira'));
      game.puzzleOeffnen(MinigameType.rechnen);
      await rig.frames(tester, 5);
      await tapper.dismissIntro(tester);
      await hilfeHolen(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(game.mutSterneLevel, 1);
      expect(game.mutSterne, 1);
    });

    Future<InMemoryProfilRepository> weltEnde(
      WidgetTester tester, {
      required int level,
      required int vorrat,
    }) async {
      final (game, repo) = await start(
        tester,
        rig.testProfil(name: 'Mira', naechstesLevel: level, hilfen: vorrat),
      );
      expect(game.level, level);
      game.mutSterneLevel = 2;
      game.session.status = LevelStatus.won;
      await rig.frames(tester, 15);
      await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
      await rig.frames(tester, 5);
      await tester.pump(const Duration(milliseconds: 2600));
      await rig.frames(tester, 5);
      stimme.gesagt.clear();
      await rig.tapKey(tester, 'ende-weiter', nach: 25);
      // Zwischensequenz (Level 4, 8, 12) bis zur Geschafft-Karte weitertippen.
      for (var i = 0; i < 6 && find.text('Guten Morgen!').evaluate().isEmpty; i++) {
        if (find.byType(ZwischensequenzScreen).evaluate().isNotEmpty) {
          await tester.tap(find.byType(ZwischensequenzScreen));
        }
        await rig.frames(tester, 20);
      }
      return repo;
    }

    for (final level in [4, 8, 12]) {
      testWidgets('Level $level geschafft mit Vorrat 1: Hinweis, Sprechzeile, 2', (
        tester,
      ) async {
        final repo = await weltEnde(tester, level: level, vorrat: 1);
        expect(find.text('Guten Morgen!'), findsOneWidget);
        expect(find.textContaining('+1 Hilfe zurück!'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(stimme.gesagt, contains(VoiceLine.hilfeZurueck));
        expect(_game(tester).hilfen, 2);
        expect(rig.gespeicherteProfile(repo).single.hilfen, 2);
      });
    }

    testWidgets('Level 4 geschafft mit vollem Vorrat: kein Hinweis', (
      tester,
    ) async {
      final repo = await weltEnde(tester, level: 4, vorrat: 2);
      expect(rig.gespeicherteProfile(repo).single.hilfen, 2);
      expect(find.text('Guten Morgen!'), findsOneWidget);
      expect(find.textContaining('Hilfe zurück'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(stimme.gesagt, isNot(contains(VoiceLine.hilfeZurueck)));
      expect(_game(tester).hilfen, 2);
    });

    testWidgets('Level 3 geschafft: keine Erstattung', (tester) async {
      final repo = await weltEnde(tester, level: 3, vorrat: 0);
      expect(rig.gespeicherteProfile(repo).single.hilfen, 0);
      expect(find.textContaining('Hilfe zurück'), findsNothing);
      expect(_game(tester).hilfen, 0);
    });
  });
}
