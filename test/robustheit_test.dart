import 'dart:convert';

import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review R1-02 (App im Hintergrund holt das Kind nicht ein) und
/// R1-11 (ein defektes Profil kostet nicht die Geschwister).
void main() {
  Profil beispiel({int slot = 1, String name = 'Mira'}) => Profil(
    slot: slot,
    angelegtAm: DateTime.utc(2026, 11, 8),
    name: name,
    figur: Figur.maedchen,
    haarfarbe: Haarfarbe.blond,
    begleiter: Begleiter.schnuffi,
    albtraumName: 'Grummel',
    alter: 7,
    gruselstufe: Gruselstufe.kuscheltier,
    schwierigkeit: {for (final t in MinigameType.values) t: 1},
    naechstesLevel: 1,
    geschafft: List.filled(anzahlLevel, false),
    sterneLevel: List.filled(anzahlLevel, 0),
    endeLevel: List.filled(anzahlLevel, null),
    grummelStufe: 0,
    hoechsteGrummelStufe: 0,
    reisen: 0,
    abspannGesehen: false,
    erklaerungen: {for (final t in MinigameType.values) t: 0},
    hinweiseGesehen: 0,
    zuletztGespieltAm: DateTime.utc(2026, 11, 8),
  );

  String text(List<Map<String, Object?>> profile) => jsonEncode({
    'schemaVersion': profilSchemaVersion,
    'profile': profile,
  });

  group('R1-11: defekte Daten kosten nicht alle Profile', () {
    test('ein strukturell defektes Profil wird übersprungen, zwei bleiben', () {
      final kaputt = beispiel(slot: 2, name: 'Jano').toJson()..['slot'] = 9;
      final gelesen = KeyValueProfilRepository.profileAusText(
        text([
          beispiel(slot: 1).toJson(),
          kaputt,
          beispiel(slot: 3, name: 'Papa').toJson(),
        ]),
      );
      expect(gelesen.map((p) => p.slot), [1, 3]);
    });

    test('fehlender Eintrag in „schwierigkeit“ bekommt den Standardwert', () {
      final roh = beispiel().toJson();
      (roh['schwierigkeit']! as Map).remove(MinigameType.sudoku.name);
      final p = Profil.fromJson(roh);
      expect(p.schwierigkeit.length, MinigameType.values.length);
      expect(
        p.schwierigkeit[MinigameType.sudoku],
        startRang(MinigameType.sudoku, p.alter),
        reason: 'Startrang des Alters (8.7.1)',
      );
    });

    test('zu kurze Level-Liste wird aufgefüllt, zu lange abgeschnitten', () {
      final kurz = beispiel().toJson()..['sterneLevel'] = [4, 3];
      final p = Profil.fromJson(kurz);
      expect(p.sterneLevel.length, anzahlLevel);
      expect(p.sterneLevel.first, 4);
      expect(p.sterneLevel.last, 0);

      final lang = beispiel().toJson()
        ..['geschafft'] = List.filled(anzahlLevel + 3, true);
      expect(Profil.fromJson(lang).geschafft.length, anzahlLevel);
    });

    test('Alter außerhalb der Grenzen wird geklemmt statt verworfen', () {
      final zuJung = beispiel().toJson()..['alter'] = 3;
      expect(Profil.fromJson(zuJung).alter, minAlter);
      final zuAlt = beispiel().toJson()..['alter'] = 11;
      expect(Profil.fromJson(zuAlt).alter, maxAlter);
    });

    test('doppelter Slot: der erste gewinnt', () {
      final gelesen = KeyValueProfilRepository.profileAusText(
        text([
          beispiel(slot: 1, name: 'Mira').toJson(),
          beispiel(slot: 1, name: 'Jano').toJson(),
        ]),
      );
      expect(gelesen.length, 1);
      expect(gelesen.single.name, 'Mira');
    });

    test('gar kein lesbares Profil bleibt ein Fehler (Sicherung greift)', () {
      expect(
        () => KeyValueProfilRepository.profileAusText(
          text([
            (beispiel().toJson()..['name'] = ''),
          ]),
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('R1-02: Handy weggelegt darf das Kind nicht einholen', () {
    testWidgets('großer Zeitsprung lässt den Nebel nicht vorschießen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 3,
          startLevel: 1,
          setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
          .game!;
      // Loslaufen, damit der Nebel überhaupt aktiv ist.
      game.session.started = true;
      final vorher = game.session.fog.elapsed;
      game.update(600); // zehn Minuten in einem Frame
      final nachher = game.session.fog.elapsed;
      expect(nachher - vorher, lessThanOrEqualTo(DreamfallGame.maxDt + 0.001),
          reason: 'dt muss geklemmt sein (maxDt), sonst holt der Nebel 600 s auf');
      expect(game.session.status, LevelStatus.playing);
    });

    testWidgets('Hintergrund hält die Uhr an, Zurückkommen lässt sie weiterlaufen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 4,
          startLevel: 1,
          setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
          .game!;
      game.session.started = true;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(game.session.paused, isTrue, reason: 'im Hintergrund steht der Nebel');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(game.session.paused, isFalse, reason: 'zurück im Spiel läuft es weiter');
    });

    // R2b-01 / B11: Eine bestehende Pause überlebt den Weg in den Hintergrund.
    Future<DreamfallGame> startePausenTest(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 4,
          startLevel: 1,
          setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
          .game!;
      game.session.started = true;
      return game;
    }

    void hintergrundUndZurueck(WidgetTester tester) {
      final b = tester.binding;
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }

    void erwarteNebelSteht(DreamfallGame game) {
      final vorher = game.session.fog.elapsed;
      game.update(1);
      expect(game.session.fog.elapsed, vorher, reason: 'Nebel steht still');
    }

    testWidgets('Pause-Karte bleibt nach dem Hintergrund, Nebel steht', (
      tester,
    ) async {
      final game = await startePausenTest(tester);
      game.pausieren();
      expect(game.session.paused, isTrue);

      hintergrundUndZurueck(tester);
      expect(game.session.paused, isTrue, reason: 'Pause-Karte ist noch offen');
      expect(game.pausiert, isTrue);
      erwarteNebelSteht(game);

      game.weiterTraeumen();
      expect(game.session.paused, isFalse);
    });

    testWidgets('Atem-Pause bleibt nach dem Hintergrund, Nebel steht', (
      tester,
    ) async {
      final game = await startePausenTest(tester);
      game.startBreathPause();
      expect(game.session.paused, isTrue);

      hintergrundUndZurueck(tester);
      expect(game.session.paused, isTrue, reason: 'Atem-Karte ist noch offen');
      erwarteNebelSteht(game);

      game.endBreathPause();
      expect(game.session.paused, isFalse);
    });

    testWidgets('Minigame-Erklärung hält den Nebel auch nach dem Hintergrund an', (
      tester,
    ) async {
      final game = await startePausenTest(tester);
      game.setBreathing(true); // wie die Erklärung: onPause(true)

      hintergrundUndZurueck(tester);
      expect(game.session.paused, isTrue);
      erwarteNebelSteht(game);

      game.setBreathing(false); // „Los!“
      expect(game.session.paused, isFalse);
    });

    testWidgets('mehrere Hintergrund-Zustände nacheinander: danach läuft es', (
      tester,
    ) async {
      final game = await startePausenTest(tester);
      hintergrundUndZurueck(tester);
      expect(game.session.paused, isFalse);
    });
  });
}
