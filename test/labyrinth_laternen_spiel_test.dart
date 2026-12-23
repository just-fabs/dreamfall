import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show UniqueKey, ValueKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';
import 'helpers/profile_rig.dart' as rig;
import 'helpers/puzzle_tapper.dart' as tapper;

/// Laternen im echten Spiel (UX-Spec 11.3): Ton, Halte-Uhr hinter Karten und
/// Rätseln, Zeitleiste, Neustart und Ansagen.

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<void> _pumpe(WidgetTester tester, double sekunden) async {
  for (var i = 0; i < (sekunden * 20).round(); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<DreamfallGame> _starte(WidgetTester tester, {int level = 2}) async {
  rig.setView(tester);
  await tester.pumpWidget(
    DreamfallApp(
      key: UniqueKey(),
      seed: 3,
      startLevel: level,
      setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
    ),
  );
  await rig.frames(tester, 30);
  return _spiel(tester);
}

/// Laterne an, der Nebel steht an der Haltelinie, das Kind weit weg.
Future<LaternenStand> _imHalt(WidgetTester tester, DreamfallGame g) async {
  final s = g.session, l = s.laternen.first;
  s.started = true;
  zuendeAn(s, l);
  nebelAuf(s, l.laterne.kreuzung.y - 0.63);
  while (!l.haeltNebel) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return l;
}

void main() {
  late SilentAudio audio;
  setUp(() {
    Sfx.out = audio = SilentAudio();
    Sprache.out = StilleStimme();
  });

  testWidgets('LA-22: Ton „laterne“ einmal beim Anzünden, beim Halten keiner', (
    tester,
  ) async {
    final g = await _starte(tester);
    final l = await _imHalt(tester, g);
    expect(audio.played.where((t) => t == Sound.laterne), hasLength(1));
    final vorher = audio.played.length;
    while (l.haeltNebel) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(audio.played.length, vorher);
  });

  testWidgets('LA-26: der Nebel deckt eine dunkle Laterne zu, ohne Ton', (
    tester,
  ) async {
    final g = await _starte(tester);
    final s = g.session..started = true;
    final l = s.laternen.single;
    stelle(s, s.plan.maze.exit);
    nebelAuf(s, l.laterne.kreuzung.y - 0.7);
    while (s.fog.edge < l.laterne.kreuzung.y + 0.2) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(audio.played, isNot(contains(Sound.laterne)));
    expect(g.hud.value.laternen, [null], reason: 'keine Ansage mehr');
  });

  testWidgets('Zeitleiste und Uhr stehen im Halt und laufen danach weiter', (
    tester,
  ) async {
    final g = await _starte(tester);
    final l = await _imHalt(tester, g);
    final (sekunden, stuecke) = (g.hud.value.seconds, g.hud.value.segments);
    while (l.haeltNebel) {
      expect(g.hud.value.seconds, sekunden);
      expect(g.hud.value.segments, stuecke);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _pumpe(tester, 2);
    expect(g.hud.value.seconds, lessThan(sekunden));
  });

  group('LA-28 Halte-Uhr', () {
    /// Sie steht zwischen [an] und [aus] und läuft danach mit dem Rest weiter.
    Future<void> steht(
      WidgetTester tester,
      DreamfallGame g,
      LaternenStand l, {
      required void Function() an,
      required void Function() aus,
    }) async {
      await _pumpe(tester, 0.5);
      an();
      await tester.pump(const Duration(milliseconds: 50));
      final rest = l.haltRest, ms = l.haltMs;
      expect(rest, greaterThan(2));
      await _pumpe(tester, 2);
      expect(l.haltRest, rest);
      expect(l.haltMs, ms);
      aus();
      await _pumpe(tester, 1);
      expect(l.haltRest, closeTo(rest - 1, 0.11));
    }

    testWidgets('LA-28: Pause-Karte: steht', (tester) async {
      final g = await _starte(tester);
      final l = await _imHalt(tester, g);
      await steht(tester, g, l, an: g.pausieren, aus: g.weiterTraeumen);
    });

    testWidgets('LA-28: Atemkarte: steht', (tester) async {
      final g = await _starte(tester);
      final l = await _imHalt(tester, g);
      await steht(tester, g, l, an: g.startBreathPause, aus: g.endBreathPause);
    });

    testWidgets('LA-28: Erklärung: steht. Rätsel: läuft, danach läuft auch '
        'der Nebel bei offenem Rätsel', (tester) async {
      final g = await _starte(tester);
      final l = await _imHalt(tester, g);
      g.session.activePuzzle = g.session.plan.crystals.first;
      g.puzzleOeffnen(MinigameType.rechnen);
      await _pumpe(tester, 0.5);
      expect(g.session.paused, isTrue, reason: 'Erklärung offen');
      final rest = l.haltRest;
      await _pumpe(tester, 2);
      expect(l.haltRest, rest, reason: 'Erklärung: Uhr steht');
      await tapper.dismissIntro(tester);
      expect(g.session.paused, isFalse, reason: 'Rätsel läuft');
      final imRaetsel = l.haltRest, kante = g.session.fog.edge;
      await _pumpe(tester, 1);
      expect(l.haltRest, closeTo(imRaetsel - 1, 0.06));
      expect(g.session.fog.edge, kante);
      while (l.haeltNebel) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await _pumpe(tester, 1);
      expect(g.currentPuzzle, isNotNull);
      expect(g.session.fog.edge, greaterThan(kante));
    });
  });

  group('LA-29 Neustart', () {
    testWidgets('LA-29: nach „eingeholt“ sind alle Laternen aus und kein Halt '
        'ist offen', (tester) async {
      final g = await _starte(tester, level: 5);
      await _imHalt(tester, g);
      final plaetze = g.session.plan.laternen;
      nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
      await _pumpe(tester, 0.2);
      expect(g.session.status, LevelStatus.caught);
      g.restartLevel();
      await tester.pump(const Duration(milliseconds: 50));
      final s = g.session;
      expect(s.plan.laternen, plaetze);
      expect(
        [for (final l in s.laternen) l.zustand],
        [for (final _ in plaetze) LaternenZustand.aus],
      );
      expect(s.fog.elapsed, 0);
      stelle(s, s.plan.maze.exit);
      s
        ..started = true
        ..update(100);
      expect(s.fog.elapsed, 100, reason: 'kein Halt offen');
    });

    testWidgets('LA-29: nach „Zum Start“ sind alle Laternen aus', (
      tester,
    ) async {
      rig.setView(tester);
      final repo = rig.repoMit([
        rig.testProfil(name: 'Mira', naechstesLevel: 5),
      ]);
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await rig.frames(tester, 20);
      Future<DreamfallGame> insLevel() async {
        await rig.tapText(tester, 'Mira');
        await rig.tapText(tester, 'Weiter träumen');
        await rig.frames(tester, 25);
        return _spiel(tester);
      }

      final g = await insLevel();
      final vorher = {...repo.store.daten};
      await _imHalt(tester, g);
      g.pausieren();
      await rig.frames(tester, 10);
      await rig.tapKey(tester, 'pause-zum-start', nach: 30);
      expect(repo.store.daten, vorher, reason: 'nichts gespeichert');
      final neu = await insLevel();
      expect(neu, isNot(same(g)));
      expect(neu.session.laternen, isNotEmpty);
      for (final l in neu.session.laternen) {
        expect(l.zustand, LaternenZustand.aus);
      }
      expect(neu.session.fog.halt, isNull);
    });
  });

  testWidgets('Semantik: „Laterne, aus“, „Laterne, an“, „Laterne hält den '
      'Nebel“, angesagt nur beim Wechsel', (tester) async {
    final halter = tester.ensureSemantics();
    final g = await _starte(tester);
    final s = g.session, l = s.laternen.single;
    final knoten = find.byKey(const ValueKey('semantik-laterne-0'));
    // Laterne ins Bild holen.
    stelle(s, l.laterne.kreuzung);
    s.mover.cell = zugang(s, l).$1;
    await _pumpe(tester, 1);
    expect(g.hud.value.laternen.single!.text, 'Laterne, aus');
    expect(g.hud.value.laternen.single!.ansagen, isFalse);

    Future<void> angesagt(String text) async {
      await tester.pump(const Duration(milliseconds: 50));
      expect(g.hud.value.laternen.single!.text, text);
      expect(knoten, findsOneWidget);
      final daten = tester.getSemantics(find.bySemanticsLabel(text));
      expect(daten.label, text);
      expect(daten.flagsCollection.isLiveRegion, isTrue);
    }

    s.started = true;
    zuendeAn(s, l);
    await angesagt('Laterne, an');
    // Das Kind ist am Ausgang, die Laterne nicht im Bild: Die Ansage bleibt
    // trotzdem im freien Bereich.
    await _pumpe(tester, 2);
    nebelAuf(s, l.laterne.kreuzung.y - 0.63);
    while (!l.haeltNebel) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await angesagt('Laterne hält den Nebel');
    final Offset ort = g.hud.value.laternen.single!.ort;
    expect(g.freierBereich.contains(ort), isTrue);
    while (l.haeltNebel) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await angesagt('Laterne, aus');
    halter.dispose();
  });

  testWidgets('Eine wartende Laterne baut das HUD nicht in jedem Bild neu', (
    tester,
  ) async {
    final g = await _starte(tester);
    final l = await _imHalt(tester, g);
    await _pumpe(tester, 1);
    var neu = 0;
    g.hud.addListener(() => neu++);
    await rig.frames(tester, 60);
    expect(l.haeltNebel, isTrue);
    // Der Wegweiser darf in der Zeit seine Ansage wechseln.
    expect(neu, lessThan(3));
  });

  testWidgets('Level 1: keine Laterne, kein Ton, keine Ansage', (tester) async {
    final g = await _starte(tester, level: 1);
    expect(g.session.laternen, isEmpty);
    expect(g.hud.value.laternen, isEmpty);
    expect(audio.played, isNot(contains(Sound.laterne)));
  });
}
