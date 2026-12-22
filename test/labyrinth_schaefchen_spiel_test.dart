import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/main.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show UniqueKey, ValueKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf;
import 'helpers/profile_rig.dart' as rig;
import 'helpers/schaefchen.dart';

/// Schäfchen im echten Spiel (UX-Spec 11.2): Ton, Pause, Neustart, Ansagen.

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Startet [level] mit einem Seed, bei dem alle [anzahl] Schäfchen ohne
/// Kristall und Tor zu erreichen sind.
Future<DreamfallGame> _starte(
  WidgetTester tester, {
  int level = 3,
  int anzahl = 1,
}) async {
  rig.setView(tester);
  for (var seed = 1; seed < 40; seed++) {
    await tester.pumpWidget(
      DreamfallApp(
        key: UniqueKey(),
        seed: seed,
        startLevel: level,
        setup: const PlayerSetup(name: 'Mira', albtraumName: 'Grummel'),
      ),
    );
    await rig.frames(tester, 30);
    final g = _spiel(tester);
    if (freieSchafe(g.session.plan, anzahl)) return g;
  }
  throw StateError('kein Seed für Level $level');
}

/// Läuft zu Schäfchen [i] und wartet, bis es folgt.
Future<SchafStand> _wecke(WidgetTester tester, DreamfallGame g, int i) async {
  final schaf = g.session.herde.staende[i];
  for (var n = 0; n < 2000; n++) {
    if (schaf.zustand == SchafZustand.folgt && !g.session.mover.isMoving) {
      return schaf;
    }
    if (schaf.zustand == SchafZustand.schlaeft || g.session.mover.isMoving) {
      wischeNach(g.session, schaf.platz);
    }
    await tester.pump(const Duration(milliseconds: 16));
  }
  throw StateError('nicht geweckt');
}

void _allesSchlaeft(LevelSession s) {
  expect(s.herde.staende, isNotEmpty);
  expect(s.herde.kette, isEmpty);
  for (final schaf in s.herde.staende) {
    expect(schaf.zustand, SchafZustand.schlaeft);
    expect(schaf.ort, Point(schaf.platz.x, schaf.platz.y));
    expect(schaf.wachMs, isNull);
    expect(schaf.reihe, isNull);
  }
}

void main() {
  late SilentAudio audio;
  setUp(() {
    Sfx.out = audio = SilentAudio();
    Sprache.out = StilleStimme();
  });

  testWidgets('LA-04: `maeh` spielt einmal je Schäfchen, gleich beim '
      'Aufwachen', (tester) async {
    final g = await _starte(tester, level: 7, anzahl: 2);
    int maeh() => audio.played.where((t) => t == Sound.maeh).length;
    await rig.frames(tester, 120);
    expect(maeh(), 0);
    final schaf = g.session.herde.staende.first;
    while (schaf.zustand == SchafZustand.schlaeft) {
      expect(maeh(), 0);
      wischeNach(g.session, schaf.platz);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(maeh(), 1);
    await _wecke(tester, g, 0);
    expect(maeh(), 1);
    await _wecke(tester, g, 1);
    await rig.frames(tester, 60);
    expect(maeh(), 2);
  });

  test('`maeh.wav`: höchstens 400 ms und leiser als die übrigen Töne', () {
    (double, int) wav(String name) {
      final d = File('assets/audio/$name.wav')
          .readAsBytesSync()
          .buffer
          .asByteData();
      var spitze = 0;
      for (var i = 44; i + 1 < d.lengthInBytes; i += 2) {
        spitze = max(spitze, d.getInt16(i, Endian.little).abs());
      }
      final rate = d.getUint32(24, Endian.little);
      return ((d.lengthInBytes - 44) / 2 / rate * 1000, spitze);
    }

    final (ms, spitze) = wav('maeh');
    expect(ms, inInclusiveRange(250, 400));
    expect(spitze, greaterThan(2000), reason: 'nicht stumm');
    for (final n in ['laterne', 'pling', 'light']) {
      expect(spitze, lessThan(wav(n).$2), reason: n);
    }
  });

  testWidgets('Pause und Atemkarte: Schäfchen und ihre Uhren stehen', (
    tester,
  ) async {
    final g = await _starte(tester);
    final schaf = g.session.herde.staende.single;
    while (schaf.zustand == SchafZustand.schlaeft) {
      wischeNach(g.session, schaf.platz);
      await tester.pump(const Duration(milliseconds: 16));
    }
    for (final (an, aus) in [
      (g.pausieren, g.weiterTraeumen),
      (g.startBreathPause, g.endBreathPause),
    ]) {
      an();
      await tester.pump(const Duration(milliseconds: 16));
      final (wach, schlaf) = (schaf.wachMs, g.session.herde.schlafMs);
      await rig.frames(tester, 60);
      expect((schaf.wachMs, g.session.herde.schlafMs), (wach, schlaf));
      aus();
      await rig.frames(tester, 3);
      expect(schaf.wachMs, greaterThan(wach!));
    }
  });

  group('LA-13 Neustart', () {
    testWidgets('LA-13: nach „eingeholt“ schlafen alle wieder an ihren '
        'Plätzen und lassen sich neu wecken', (tester) async {
      final g = await _starte(tester, level: 7, anzahl: 2);
      final plaetze = g.session.plan.schaefchen;
      await _wecke(tester, g, 0);
      await _wecke(tester, g, 1);
      expect(g.session.herde.kette, hasLength(2));
      nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
      await rig.frames(tester, 5);
      expect(g.session.status, LevelStatus.caught);
      g.restartLevel();
      await tester.pump(const Duration(milliseconds: 16));
      expect(g.session.plan.schaefchen, plaetze);
      _allesSchlaeft(g.session);
      expect(g.hud.value.schaefchen.map((a) => a!.text), [
        'Schäfchen, schläft',
        'Schäfchen, schläft',
      ]);
      expect(g.hud.value.sterne, 0);
      await _wecke(tester, g, 1);
      expect(g.session.herde.kette.single, g.session.herde.staende[1]);
    });

    testWidgets('LA-13: nach „Zum Start“ schlafen alle, nichts gespeichert', (
      tester,
    ) async {
      rig.setView(tester);
      final repo = rig.repoMit([
        rig.testProfil(name: 'Mira', naechstesLevel: 3),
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
      expect(freieSchafe(g.session.plan, 1), isTrue);
      await _wecke(tester, g, 0);
      g.pausieren();
      await rig.frames(tester, 10);
      await rig.tapKey(tester, 'pause-zum-start', nach: 30);
      expect(repo.store.daten, vorher, reason: 'nichts gespeichert');
      final neu = await insLevel();
      expect(neu, isNot(same(g)));
      _allesSchlaeft(neu.session);
    });
  });

  testWidgets('Semantik: „Schäfchen, schläft“, „Schäfchen folgt dir“, '
      'angesagt nur beim Wechsel, ohne Neubau in jedem Bild', (tester) async {
    final halter = tester.ensureSemantics();
    final g = await _starte(tester);
    expect(g.hud.value.schaefchen.single!.text, 'Schäfchen, schläft');
    expect(g.hud.value.schaefchen.single!.ansagen, isFalse);
    await _wecke(tester, g, 0);
    await tester.pump();
    expect(find.byKey(const ValueKey('semantik-schaefchen-0')), findsOneWidget);
    final daten = tester.getSemantics(
      find.bySemanticsLabel('Schäfchen folgt dir'),
    );
    expect(daten.flagsCollection.isLiveRegion, isTrue);
    expect(find.bySemanticsLabel('Schäfchen, schläft'), findsNothing);
    final ansage = g.hud.value.schaefchen.single!;
    expect(g.freierBereich.contains(ansage.ort), isTrue);
    var neu = 0;
    g.hud.addListener(() => neu++);
    for (var i = 0; i < 60; i++) {
      wischeNach(g.session, g.session.plan.maze.start);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(g.hud.value.schaefchen.single, same(ansage));
    // Uhr und Wegweiser dürfen in der Zeit wechseln.
    expect(neu, lessThan(5));
    halter.dispose();
  });

  testWidgets('Level 1 und 2: kein Schäfchen, kein Ton, keine Ansage', (
    tester,
  ) async {
    for (final level in [1, 2]) {
      final g = await _starte(tester, level: level, anzahl: 0);
      expect(g.session.herde.staende, isEmpty);
      expect(g.hud.value.schaefchen, isEmpty);
      expect(
        g.world.children.whereType<KetteComponent>(),
        hasLength(1),
        reason: 'der Begleiter bleibt',
      );
    }
    expect(audio.played, isNot(contains(Sound.maeh)));
  });
}
