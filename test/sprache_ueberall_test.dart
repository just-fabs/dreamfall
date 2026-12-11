import 'dart:async';
import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/rechnen.dart';
import 'package:dreamfall/minigames/wortraten.dart';
import 'package:dreamfall/ui/ende_screens.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:dreamfall/ui/setup_screen.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';
import 'helpers/puzzle_tapper.dart' hide tapKey;

/// B15 / ux-spec 6: Sprache auf allen Kinder-Screens, Lob und Fehler, Level-
/// Hinweise, Wiederholung von `finale_3` und Musik-Ducking. Gesprochen wird
/// über [StilleStimme]; die Tests prüfen, welche ID gesagt wurde.
///
/// Spalte „Spec“ → Test: siehe Gruppennamen („6.2 …“, „6.5.x …“).

/// Abspieler-Attrappe: der Test entscheidet, wann ein Clip „zu Ende“ ist.
class _Abspieler implements SprachSpieler {
  Completer<void> _ende = Completer<void>()..complete();
  final List<String> gespielt = [];
  Object? playFehler;

  void beende() {
    if (!_ende.isCompleted) _ende.complete();
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> setVolume(double wert) async {}

  @override
  Future<void> play(String pfad) async {
    final fehler = playFehler;
    if (fehler != null) throw fehler;
    gespielt.add(pfad);
    _ende = Completer<void>();
  }

  @override
  Future<void> ende() => _ende.future;
}

/// Merkt sich jede Musik-Lautstärke, die die Sprache ausgelöst hat.
class _MusikRekorder extends SilentAudio {
  final List<double> verlauf = [];

  @override
  void lautstaerke({required double musik, required double effekte}) {
    verlauf.add(musik);
    super.lautstaerke(musik: musik, effekte: effekte);
  }
}

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Lässt [ms] Millisekunden in 16-ms-Bildern vergehen (Spiel und Timer).
Future<void> _warte(WidgetTester tester, int ms) =>
    frames(tester, (ms / 16).ceil());

void main() {
  late StilleStimme stimme;
  late SilentAudio audio;

  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    FehlerRegel.zuruecksetzen();
    LobWaehler.geteilt = LobWaehler(Random(7));
  });

  tearDown(() {
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
    Sfx.einstellungen(const Einstellungen());
    Sfx.musikLeise(false);
    Sfx.stimmeSpricht(false);
  });

  Future<InMemoryProfilRepository> startApp(
    WidgetTester tester,
    List<Profil> profile, {
    Einstellungen einstellungen = const Einstellungen(),
  }) async {
    setView(tester);
    final repo = repoMit(profile, einstellungen: einstellungen);
    await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
    await frames(tester, 20);
    return repo;
  }

  group('6.2 / 6.5.1 Profil-Screens', () {
    testWidgets('A1 Profilauswahl: profil_titel nach 500 ms, einmal je Start', (
      tester,
    ) async {
      await startApp(tester, [testProfil(name: 'Mira')]);
      expect(stimme.gesagt, isEmpty, reason: 'erst nach 500 ms');
      await _warte(tester, 400);
      expect(stimme.gesagt, [VoiceLine.profilTitel]);

      // Vorlese-Knopf liest von vorn.
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt, [VoiceLine.profilTitel, VoiceLine.profilTitel]);

      // A2: profil_hub von selbst; zurück zu A1: nicht noch einmal von selbst.
      await tapText(tester, 'Mira');
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.profilHub);
      await tapKey(tester, 'hub-zurueck', nach: 40);
      await _warte(tester, 700);
      expect(
        stimme.gesagt.where((i) => i == VoiceLine.profilTitel).length,
        2,
        reason: 'Begrüßung nur einmal je App-Start von selbst',
      );
      // Der Knopf geht aber immer.
      expect(find.byKey(const ValueKey('vorlesen')), findsOneWidget);
    });

    testWidgets('A1 Willkommen (0 Profile): profil_leer', (tester) async {
      await startApp(tester, []);
      await _warte(tester, 700);
      expect(stimme.gesagt, [VoiceLine.profilLeer]);
      expect(find.byKey(const ValueKey('vorlesen')), findsOneWidget);
    });

    testWidgets('A2 Reise fertig: profil_hub_fertig', (tester) async {
      await startApp(tester, [
        testProfil(name: 'Mira', grummelStufe: 8, reisen: 1),
      ]);
      await tapText(tester, 'Mira');
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.profilHubFertig);
    });

    testWidgets('A8 Mut-Buch: buch_titel; nach dem Abspann buch_fertig', (
      tester,
    ) async {
      await startApp(tester, [testProfil(name: 'Mira')]);
      await tapText(tester, 'Mira');
      await tapKey(tester, 'mutbuch', nach: 30);
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.buchTitel);
      expect(find.byKey(const ValueKey('vorlesen')), findsOneWidget);
    });

    testWidgets('A8 Mut-Buch nach dem Abspann: buch_fertig', (tester) async {
      await startApp(tester, [
        testProfil(name: 'Mira', grummelStufe: 8, reisen: 1),
      ]);
      await tapText(tester, 'Mira');
      await tapKey(tester, 'mutbuch', nach: 30);
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.buchFertig);
    });

    testWidgets('A3 Eltern-Sperre: sperre_hinweis einmal beim Öffnen', (
      tester,
    ) async {
      await startApp(tester, [testProfil(name: 'Mira')]);
      await _warte(tester, 700);
      stimme.gesagt.clear();
      await tapKey(tester, 'zahnrad', nach: 30);
      await _warte(tester, 700);
      expect(stimme.gesagt, [VoiceLine.sperreHinweis]);
    });

    testWidgets('A4c Übergabe: uebergabe + Vorlese-Knopf', (tester) async {
      setView(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: UebergabeScreen(onLos: () {})),
        ),
      );
      await _warte(tester, 300);
      expect(stimme.gesagt, isEmpty);
      await _warte(tester, 400);
      expect(stimme.gesagt, [VoiceLine.uebergabe]);
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt, [VoiceLine.uebergabe, VoiceLine.uebergabe]);
    });

    testWidgets('A9 Pause-Karte: pause_titel + Vorlese-Knopf', (tester) async {
      await startApp(tester, [testProfil(name: 'Mira')]);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await _warte(tester, 700);
      stimme.gesagt.clear();
      _spiel(tester).pausieren();
      await _warte(tester, 700);
      expect(stimme.gesagt, [VoiceLine.pauseTitel]);
      expect(find.byKey(const ValueKey('vorlesen')), findsOneWidget);
    });
  });

  group('6.5.2 Setup, Intro, Albtraum taufen', () {
    testWidgets('jeder Schritt spricht seine Zeile', (tester) async {
      setView(tester);
      PlayerSetup? fertig;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SetupScreen(onDone: (s) => fertig = s)),
        ),
      );
      await _warte(tester, 700);
      expect(stimme.gesagt, [VoiceLine.setupFigurTitel]);

      // „Weiter“ mit leerem Namen.
      await tapText(tester, 'Weiter');
      expect(stimme.gesagt.last, VoiceLine.setupFigurFehlt);
      expect(stimme.gesagt, isNot(contains(VoiceLine.fehler1)));

      await tester.enterText(find.byType(TextField), 'Mira');
      await frames(tester, 5);
      await tapText(tester, 'Weiter');
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.setupBegleiterTitel);

      // Tippen auf Bäri: Satz plus Kuschel-Akkord.
      await tapText(tester, 'Bäri');
      expect(stimme.gesagt.last, VoiceLine.setupBegleiterBaeri);
      expect(
        audio.played.any({Sound.baer1, Sound.baer2, Sound.baer3}.contains),
        isTrue,
        reason: 'Bäri brummt (8.6.1)',
      );

      // Intro Bild 1: „Gute Nacht!“ → Begleiter-Baustein → Rest.
      stimme.gesagt.clear();
      await tapText(tester, 'Weiter');
      await _warte(tester, 700);
      expect(stimme.gesagt, [
        VoiceLine.intro1a,
        VoiceLine.bsBaeri,
        VoiceLine.intro1b,
      ]);
      expect(stimme.pausen.last, [300, 150]);

      // Vorlese-Knopf im Intro.
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt.length, 6);

      stimme.gesagt.clear();
      await tapText(tester, 'Weiter');
      await _warte(tester, 700);
      expect(stimme.gesagt, [VoiceLine.intro2]);
      await tapText(tester, 'Weiter');
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.intro3);

      // Albtraum taufen.
      await tapText(tester, 'Weiter');
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.taufeTitel);
      await tapText(tester, "Los geht's");
      expect(stimme.gesagt.last, VoiceLine.taufeFehlt);
      expect(fertig, isNull);

      // Chip getippt → Namens-Baustein.
      await tapText(tester, 'Wusel');
      expect(stimme.gesagt.last, VoiceLine.nameWusel);

      await tapText(tester, "Los geht's");
      expect(stimme.gesagt.last, VoiceLine.taufeFertig);
      expect(fertig, isNotNull);

      // `taufe_fertig` läuft über der Blende weiter: Verlassen bricht nicht ab.
      final stoppsVorher = stimme.stopps;
      await tester.pumpWidget(const SizedBox());
      expect(stimme.stopps, stoppsVorher);
    });
  });

  group('6.5.3 Level-Hinweise', () {
    Future<void> startLevel(
      WidgetTester tester, {
      int startLevel = 1,
      int? seed,
    }) async {
      setView(tester);
      await tester.pumpWidget(
        DreamfallApp(
          seed: seed ?? 3,
          startLevel: startLevel,
          setup: const PlayerSetup(name: 'Finn'),
        ),
      );
      await frames(tester, 20);
    }

    testWidgets(
      'Level 1: level_start nach 500 ms, level_nebel beim ersten Wisch',
      (tester) async {
        await startLevel(tester);
        expect(stimme.gesagt, isEmpty);
        await _warte(tester, 700);
        expect(stimme.gesagt, [VoiceLine.levelStart]);

        final g = _spiel(tester);
        for (final d in Direction.values) {
          g.steer(d);
          if (g.session.started) break;
        }
        expect(g.session.started, isTrue);
        await _warte(tester, 100);
        expect(stimme.gesagt, [VoiceLine.levelStart, VoiceLine.levelNebel]);
      },
    );

    testWidgets('Level 3: kein level_start und kein level_nebel', (
      tester,
    ) async {
      await startLevel(tester, startLevel: 3);
      await _warte(tester, 900);
      expect(stimme.gesagt, isEmpty);
    });

    testWidgets('Hinweise warten, solange die Stimme noch spricht', (
      tester,
    ) async {
      stimme.spricht = true; // z. B. `taufe_fertig` über der Blende
      await startLevel(tester);
      await _warte(tester, 900);
      expect(stimme.gesagt, isEmpty);
      stimme.spricht = false;
      await _warte(tester, 100);
      expect(stimme.gesagt, [VoiceLine.levelStart]);
    });

    testWidgets('Stumm: keine Hinweise', (tester) async {
      Sprache.einstellungen(const Einstellungen(stumm: true));
      await startLevel(tester);
      await _warte(tester, 900);
      expect(stimme.gesagt, isEmpty);
    });

    testWidgets('Zähler hinweiseGesehen: zählt je Level, nach 3 Leveln still', (
      tester,
    ) async {
      final repo = await startApp(tester, [testProfil(name: 'Mira')]);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await _warte(tester, 700);
      expect(stimme.gesagt.last, VoiceLine.levelStart);
      expect(gespeicherteProfile(repo).single.hinweiseGesehen, 1);
    });

    testWidgets('Profil mit 3 gesehenen Leveln: kein Hinweis mehr', (
      tester,
    ) async {
      final repo = await startApp(tester, [
        testProfil(name: 'Mira').copyWith(hinweiseGesehen: 3),
      ]);
      await tapText(tester, 'Mira');
      stimme.gesagt.clear();
      await tapText(tester, 'Weiter träumen');
      await _warte(tester, 900);
      expect(stimme.gesagt, isEmpty);
      expect(gespeicherteProfile(repo).single.hinweiseGesehen, 3);
    });

    test('levelHinweisErlaubt: Level-Grenzen laut Spec 6.5.3', () {
      bool ok(LevelHinweis h, int level, [int gesehen = 0]) =>
          levelHinweisErlaubt(h, level: level, hinweiseGesehen: gesehen);
      expect(ok(LevelHinweis.start, 1), isTrue);
      expect(ok(LevelHinweis.start, 2), isTrue);
      expect(ok(LevelHinweis.start, 3), isFalse);
      expect(ok(LevelHinweis.nebel, 2), isTrue);
      expect(ok(LevelHinweis.nebel, 3), isFalse);
      expect(ok(LevelHinweis.tuer, 3), isTrue);
      expect(ok(LevelHinweis.tuer, 4), isFalse);
      expect(ok(LevelHinweis.tuer, 1, 3), isFalse, reason: 'Zähler ≥ 3');
      expect(levelHinweisId(LevelHinweis.tuer), VoiceLine.levelTuer);
    });
  });

  group('6.2 / 6.5.5 Lob und Fehler im Minigame', () {
    Future<Puzzle> oeffne(WidgetTester tester, Puzzle p) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: minigameViewFor(
              p,
              scale: 2,
              onSolved: () {},
              onFailed: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      return p;
    }

    testWidgets('Erklärung: 500 ms nach dem Öffnen, Knopf liest neu', (
      tester,
    ) async {
      final p = RechenPuzzle.generate(0, Random(1));
      await oeffne(tester, p);
      expect(stimme.gesagt, isEmpty);
      await tester.pump(const Duration(milliseconds: 600));
      expect(stimme.gesagt, [Sprache.minigameId(p.type, erklaerungStufe(p.rang))]);
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(stimme.gesagt.length, 2);
    });

    testWidgets('Lob 400 ms nach der Fanfare, ohne Hilfe mit lob_ohne_hilfe', (
      tester,
    ) async {
      final p = RechenPuzzle.generate(0, Random(1));
      await oeffne(tester, p);
      await solveByTapping(tester, p);
      expect(p.solved, isTrue);
      expect(audio.played, contains(Sound.solved));
      stimme.gesagt.clear();
      stimme.pausen.clear();
      // Die Fanfare lief gerade; vor 400 ms ist das Lob noch nicht dran.
      await tester.pump(const Duration(milliseconds: 100));
      expect(stimme.gesagt, isEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(stimme.gesagt.length, 2);
      expect(LobWaehler.ids, contains(stimme.gesagt.first));
      expect(stimme.gesagt.last, VoiceLine.lobOhneHilfe);
      expect(stimme.pausen.last, [300]);
    });

    testWidgets('Lösung mit Hilfe: nur lob_*, kein lob_ohne_hilfe', (
      tester,
    ) async {
      final p = RechenPuzzle.generate(0, Random(2));
      await oeffne(tester, p);
      await dismissIntro(tester);
      // Hilfe über die Oberfläche: Atemübung, Begleiter löst, dann Lob.
      await tapKey(tester, 'hilfe');
      for (var i = 0; i < 2; i++) {
        final flaeche = find.byKey(const ValueKey('atem-flaeche'));
        final g = await tester.startGesture(tester.getCenter(flaeche));
        await tester.pump(const Duration(milliseconds: 2600));
        await g.up();
        await tester.pump(const Duration(milliseconds: 2300));
      }
      for (var i = 0; i < 160 && !p.solved; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      stimme.gesagt.clear();
      await tester.pump(const Duration(seconds: 1));
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(stimme.gesagt.length, 1);
      expect(LobWaehler.ids, contains(stimme.gesagt.single));
    });

    testWidgets('Fehler: erst ab dem 2. Fehler in Folge, nie mitten im Satz', (
      tester,
    ) async {
      final p = RechenPuzzle.generate(0, Random(1));
      await oeffne(tester, p);
      await dismissIntro(tester);
      stimme.gesagt.clear();
      final falsche = [
        for (var i = 0; i < p.current.options.length; i++)
          if (p.current.options[i] != p.current.answer) i,
      ];

      await tapKey(tester, 'rechnen-${falsche[0]}');
      expect(stimme.gesagt, isEmpty, reason: '1. Fehler: nur der Effekt');
      expect(audio.played, contains(Sound.wrong));

      await tester.pump(const Duration(milliseconds: 500));
      await tapKey(tester, 'rechnen-${falsche[1]}');
      expect(stimme.gesagt.length, 1, reason: '2. Fehler in Folge');
      expect([
        VoiceLine.fehler1,
        VoiceLine.fehler2,
        VoiceLine.fehler3,
      ], contains(stimme.gesagt.single));

      // Innerhalb von 8 s kommt kein zweiter Fehler-Satz.
      await tester.pump(const Duration(milliseconds: 500));
      await tapKey(tester, 'rechnen-${falsche[2]}');
      expect(stimme.gesagt.length, 1);
    });

    testWidgets('Fehler wird verworfen, solange die Stimme spricht', (
      tester,
    ) async {
      final p = RechenPuzzle.generate(0, Random(1));
      await oeffne(tester, p);
      await dismissIntro(tester);
      stimme.gesagt.clear();
      stimme.spricht = true; // Lob, Hinweis oder Story läuft
      final falsche = [
        for (var j = 0; j < p.current.options.length; j++)
          if (p.current.options[j] != p.current.answer) j,
      ];
      for (final i in falsche) {
        await tapKey(tester, 'rechnen-$i');
      }
      expect(stimme.gesagt, isEmpty);
    });

    testWidgets('Wortraten gescheitert: fehler_wort', (tester) async {
      final p = WortPuzzle.generate(1, Random(3));
      await oeffne(tester, p);
      await dismissIntro(tester);
      const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
      for (final c in alphabet.split('')) {
        if (p.failed) break;
        if (p.word.contains(c)) continue;
        final k = find.byKey(ValueKey('wort-$c'));
        if (k.evaluate().isEmpty) continue;
        await tapKey(tester, 'wort-$c');
      }
      expect(p.failed, isTrue);
      stimme.gesagt.clear();
      await tester.pump(const Duration(milliseconds: 600));
      expect(stimme.gesagt, [VoiceLine.fehlerWort]);
    });

    test('scheiternId: Wort, Code, sonst nochmal', () {
      expect(scheiternId('wortraten'), VoiceLine.fehlerWort);
      expect(scheiternId('codeKnacker'), VoiceLine.fehlerCode);
      expect(scheiternId('sudoku'), VoiceLine.fehlerNochmal);
    });

    test('FehlerRegel: ab 2. Fehler, 8 s Abstand, reihum, ab 3. fehler_4', () {
      final r = FehlerRegel();
      expect(r.fehler(0), isNull, reason: '1. Fehler');
      expect(r.fehler(1), VoiceLine.fehler1, reason: '2. Fehler');
      expect(r.fehler(5), isNull, reason: 'weniger als 8 s');
      expect(r.fehler(9), VoiceLine.fehler4, reason: '4. in Folge, 8 s später');
      r.richtig();
      expect(r.fehler(20), isNull, reason: 'Folge neu gestartet');
      expect(r.fehler(21), VoiceLine.fehler2, reason: 'reihum weiter');
      r.richtig();
      expect(r.fehler(40), isNull);
      expect(r.fehler(41), VoiceLine.fehler3);
      r.richtig();
      expect(r.fehler(60), isNull);
      expect(r.fehler(61), VoiceLine.fehler1, reason: 'wieder von vorn');
    });

    test('LobWaehler: nie zweimal dasselbe Lob hintereinander', () {
      final w = LobWaehler(Random(1));
      String? vorher;
      final gesehen = <String>{};
      for (var i = 0; i < 200; i++) {
        final id = w.naechstes();
        expect(id, isNot(vorher));
        expect(LobWaehler.ids, contains(id));
        gesehen.add(id);
        vorher = id;
      }
      expect(gesehen.length, 6, reason: 'alle sechs kommen vor');
    });
  });

  group('6.5.6 Geschafft-Karte: level_geschafft → sterne_*', () {
    testWidgets('Kette mit Mut-Sternen des Levels', (tester) async {
      await startApp(tester, [testProfil(name: 'Mira', naechstesLevel: 2)]);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = _spiel(tester);
      g.overlays.add(Overlays.won);
      g.mutSterneLevel = 3;
      await _warte(tester, 700);
      stimme.gesagt.clear();
      stimme.pausen.clear();
      // Die Karte steht seit 500 ms: Kette läuft schon, also neu öffnen.
      g.overlays.remove(Overlays.won);
      await frames(tester, 3);
      g.overlays.add(Overlays.won);
      await _warte(tester, 700);
      expect(stimme.gesagt, [VoiceLine.levelGeschafft, VoiceLine.sterne3]);
      expect(stimme.pausen.last, [300]);
    });
  });

  group('6.5.9 / 6.5.10 Finale und Abspann', () {
    Future<void> zumFinale(WidgetTester tester) async {
      await startApp(tester, [
        testProfil(name: 'Mira', naechstesLevel: 16).copyWith(
          grummelStufe: 7,
          hoechsteGrummelStufe: 7,
          sterneLevel: [4, 3, ...List.filled(14, 0)],
          geschafft: [for (var i = 0; i < 16; i++) i < 15],
        ),
      ]);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = _spiel(tester);
      g.mutSterneLevel = 4;
      g.session.status = LevelStatus.won;
      await frames(tester, 15);
      expect(find.byType(FinaleScreen), findsOneWidget);
      stimme.gesagt.clear();
    }

    Future<void> zuBild3(WidgetTester tester) async {
      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, 8);
      await tester.tap(find.byType(FinaleScreen));
      await frames(tester, 8);
      expect(find.byKey(const ValueKey('finale-nachtlicht')), findsOneWidget);
    }

    testWidgets('finale_3 wiederholt sich einmal nach 8 s ohne Antippen', (
      tester,
    ) async {
      await zumFinale(tester);
      await zuBild3(tester);
      stimme.gesagt.clear();

      await tester.pump(const Duration(milliseconds: 600));
      expect(stimme.gesagt, [VoiceLine.finale3], reason: 'beim Erscheinen');

      await tester.pump(const Duration(seconds: 7));
      expect(stimme.gesagt, [VoiceLine.finale3], reason: 'noch keine 8 s');

      await tester.pump(const Duration(milliseconds: 1500));
      expect(stimme.gesagt, [
        VoiceLine.finale3,
        VoiceLine.finale3,
      ], reason: 'nach 8 s Wartezeit einmal wiederholt');

      await tester.pump(const Duration(seconds: 60));
      expect(stimme.gesagt.length, 2, reason: 'nur einmal');
    });

    testWidgets('Antippen vor Ablauf der 8 s: keine Wiederholung', (
      tester,
    ) async {
      await zumFinale(tester);
      await zuBild3(tester);
      stimme.gesagt.clear();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byKey(const ValueKey('finale-nachtlicht')));
      await frames(tester, 8);
      stimme.gesagt.clear();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 30));
      expect(stimme.gesagt, isNot(contains(VoiceLine.finale3)));
    });

    testWidgets('Abspann-Schlusskarte: abspann_5 und Vorlese-Knopf', (
      tester,
    ) async {
      await zumFinale(tester);
      await zuBild3(tester);
      await tester.tap(find.byKey(const ValueKey('finale-nachtlicht')));
      await frames(tester, 8);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byType(FinaleScreen));
        await frames(tester, 8);
      }
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 3));
        await tester.tap(find.byType(AbspannScreen));
        await frames(tester, 8);
      }
      stimme.gesagt.clear();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Danke fürs\nTräumen!'), findsOneWidget);
      expect(stimme.gesagt, [VoiceLine.abspann5]);
      expect(find.byKey(const ValueKey('vorlesen')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt, [VoiceLine.abspann5, VoiceLine.abspann5]);
    });
  });

  group('6.2 Einstellungen und Überlappung', () {
    testWidgets('Sprache 0: A1 bleibt still', (tester) async {
      await startApp(tester, [
        testProfil(name: 'Mira'),
      ], einstellungen: const Einstellungen(lautstaerkeSprache: 0));
      await _warte(tester, 900);
      expect(stimme.gesagt, isEmpty);
      // Auch der Knopf spricht nicht, sondern zeigt „Ton ist aus“.
      await tester.tap(find.byKey(const ValueKey('vorlesen')));
      await frames(tester, 3);
      expect(stimme.gesagt, isEmpty);
      expect(find.text('Ton ist aus'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Doppeltipp auf den Knopf innerhalb 1 s startet nicht neu', (
      tester,
    ) async {
      await startApp(tester, [testProfil(name: 'Mira')]);
      await _warte(tester, 700);
      stimme.gesagt.clear();
      final knopf = find.byKey(const ValueKey('vorlesen'));
      await tester.tap(knopf);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(knopf);
      await tester.pump(const Duration(milliseconds: 100));
      expect(stimme.gesagt.length, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(knopf);
      await tester.pump(const Duration(milliseconds: 100));
      expect(stimme.gesagt.length, 2);
    });

    testWidgets('Neuer Screen bricht den alten Satz ab (Verlassen = stopp)', (
      tester,
    ) async {
      await startApp(tester, [testProfil(name: 'Mira')]);
      await _warte(tester, 700);
      final vorher = stimme.stopps;
      await tapText(tester, 'Mira');
      expect(stimme.stopps, greaterThan(vorher));
    });
  });

  group('6.2 Musik-Ducking', () {
    late _MusikRekorder musik;
    late _Abspieler spieler;
    late GeraeteStimme geraet;
    const e = Einstellungen();

    setUp(() {
      musik = _MusikRekorder();
      Sfx.out = musik;
      Sfx.einstellungen(e);
      spieler = _Abspieler();
      geraet = GeraeteStimme(spieler: spieler, beiSprechen: Sfx.stimmeSpricht);
      musik.verlauf.clear();
    });

    test(
      'Musik duckt auf 40 % solange die Stimme spricht, danach zurück',
      () async {
        expect(Sfx.duckFaktor, 0.4);
        geraet.sage(VoiceLine.lob1);
        await pumpEventQueue();
        expect(spieler.gespielt, ['voice/lob_1.mp3']);
        expect(geraet.spricht, isTrue);
        expect(musik.musikLautstaerke, closeTo(e.musik * 0.4, 1e-9));

        spieler.beende();
        await pumpEventQueue();
        expect(geraet.spricht, isFalse);
        expect(musik.musikLautstaerke, closeTo(e.musik, 1e-9));
        expect(musik.verlauf, [
          closeTo(e.musik * 0.4, 1e-9),
          closeTo(e.musik, 1e-9),
        ]);
      },
    );

    test('Ein neuer Satz mitten im alten lässt die Musik unten', () async {
      geraet.sage(VoiceLine.lob1);
      await pumpEventQueue();
      geraet.sage(VoiceLine.lob2);
      await pumpEventQueue();
      expect(musik.verlauf.length, 1, reason: 'kein Hochfahren dazwischen');
      expect(musik.musikLautstaerke, closeTo(e.musik * 0.4, 1e-9));
      spieler.beende();
      await pumpEventQueue();
      expect(musik.musikLautstaerke, closeTo(e.musik, 1e-9));
    });

    test('stopp holt die Musik sofort zurück', () async {
      geraet.sage(VoiceLine.lob1);
      await pumpEventQueue();
      geraet.stopp();
      expect(musik.musikLautstaerke, closeTo(e.musik, 1e-9));
      expect(geraet.spricht, isFalse);
    });

    test('Fehlender Clip: Musik bleibt nicht unten hängen', () async {
      spieler.playFehler = Exception('Asset fehlt');
      geraet.sage('gibt_es_nicht');
      await pumpEventQueue();
      expect(musik.musikLautstaerke, closeTo(e.musik, 1e-9));
    });

    test('Kette: die Musik bleibt über alle Glieder unten', () async {
      geraet.sageKette([VoiceLine.nameWusel, VoiceLine.eingeholt], [10]);
      await pumpEventQueue();
      spieler.beende();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await pumpEventQueue();
      expect(spieler.gespielt.length, 2);
      expect(musik.musikLautstaerke, closeTo(e.musik * 0.4, 1e-9));
      spieler.beende();
      await pumpEventQueue();
      expect(musik.musikLautstaerke, closeTo(e.musik, 1e-9));
    });

    test('Pause-Karte (20 %) und Stimme (40 %) multiplizieren sich', () {
      Sfx.musikLeise(true);
      expect(musik.musikLautstaerke, closeTo(e.musik * 0.2, 1e-9));
      Sfx.stimmeSpricht(true);
      expect(musik.musikLautstaerke, closeTo(e.musik * 0.2 * 0.4, 1e-9));
      Sfx.stimmeSpricht(false);
      expect(musik.musikLautstaerke, closeTo(e.musik * 0.2, 1e-9));
    });
  });
}
