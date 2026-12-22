import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/level_wahl.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show UniqueKey, ValueKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf;
import 'helpers/maze_lagen.dart' show messSeed;
import 'helpers/profile_rig.dart';
import 'helpers/spiel_bot.dart';

/// Alle Aufgaben im Labyrinth zusammen (UX-Spec 11.5, 11.9): Der Spiel-Bot
/// spielt ganze Level in der echten App, mit „eingeholt“, Neustart und „Zum
/// Start“ dazwischen. Dazu LA-63: Der Wegweiser zeigt nie auf ein Ding.

const _bild = Duration(milliseconds: 16);

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Alles, worauf der Wegweiser nie zeigen darf.
Set<Cell> _nieZiel(LevelPlan p) => {
  for (final d in dingeImPlan(p)) ...[d.platz, d.zelle],
}..removeAll([p.maze.exit, p.torUnten, ...p.crystals]);

void _pruefeWegweiser(DreamfallGame g) {
  final p = g.session.plan, ziel = g.wegweiser.ziel;
  if (ziel == null) return;
  expect(
    switch (ziel.art) {
      WegweiserArt.kristall => p.crystals.contains(ziel.zelle),
      WegweiserArt.tor => ziel.zelle == p.torUnten,
      WegweiserArt.tuer => ziel.zelle == p.maze.exit,
    },
    isTrue,
    reason: '$ziel',
  );
  expect(_nieZiel(p), isNot(contains(ziel.zelle)));
}

/// Ein Durchgang des Bots im echten Spiel, Bild für Bild.
class _Durchgang {
  _Durchgang(this.tester, this.g)
    : bot = BotSteuerung(
        g.session,
        wegMitAllem(g.session.plan, dingeImPlan(g.session.plan)),
        sucheGrummel: true,
      ) {
    // Mitzählen, ohne dem Spiel etwas wegzunehmen.
    final gefunden = s.onGrummelGefunden, licht = s.onVersteckLicht;
    final stern = s.onSchaefchenStern;
    s
      ..onGrummelGefunden = () {
        grummelGefunden++;
        gefunden?.call();
      }
      ..onVersteckLicht = () {
        versteckLicht++;
        licht?.call();
      }
      ..onSchaefchenStern = () {
        schafSterne++;
        stern?.call();
      };
  }

  int grummelGefunden = 0;
  int versteckLicht = 0;
  int schafSterne = 0;

  final WidgetTester tester;
  final DreamfallGame g;
  final BotSteuerung bot;
  LevelSession get s => g.session;

  /// Ziele, auf die der Wegweiser zeigte.
  final Set<WegweiserArt> ziele = {};

  /// Spielt, bis [ende] gilt oder das Level vorbei ist. Rätsel löst er nach
  /// einer halben Sekunde ohne Hilfe.
  Future<void> bis(bool Function() ende) async {
    for (var i = 0; i < 6000; i++) {
      if (ende() || s.status != LevelStatus.playing) return;
      if (g.currentPuzzle != null) {
        for (var k = 0; k < 30; k++) {
          await tester.pump(_bild);
        }
        g.puzzleSolved();
      } else {
        bot.wischeWennNoetig();
      }
      await tester.pump(_bild);
      _pruefeWegweiser(g);
      if (g.wegweiser.ziel case final z?) ziele.add(z.art);
    }
    fail('Der Bot kommt nicht ans Ziel: ${s.mover.cell}');
  }
}

/// Ein frischer Durchgang: nichts geholt, alles wieder an seinem Platz.
void _pruefeFrisch(DreamfallGame g) {
  final s = g.session;
  expect(s.solved, isEmpty);
  expect(s.sternchenGefunden, 0);
  expect(s.schaefchenAbgegeben, 0);
  expect(s.herde.abgaben, isEmpty);
  expect(s.herde.kette, isEmpty);
  expect({for (final k in s.herde.staende) k.zustand}, {SchafZustand.schlaeft});
  expect({for (final l in s.laternen) l.zustand}, {LaternenZustand.aus});
  expect(s.versteck.begonnen, isFalse);
  expect(s.versteck.geschrumpft, isFalse);
  expect(s.fog.elapsed, 0);
  expect(s.fog.halt, isNull);
  expect(g.hud.value.sterne, 0);
  expect(g.mutSterneLevel, 0);
}

List<Object?> _plaetze(LevelPlan p) => [
  p.seed,
  p.crystals,
  p.sternchen,
  p.schaefchen,
  p.laternen,
  p.versteck,
];

/// Was ein Durchgang im Profil ändern könnte.
Map<String, Object?> _fortschritt(InMemoryProfilRepository repo) =>
    gespeicherteProfile(repo).single.toJson()
      ..remove('zuletztGespieltAm')
      ..remove('hinweiseGesehen')
      ..remove('schwierigkeit');

void main() {
  late SilentAudio audio;
  setUp(() {
    Sfx.out = audio = SilentAudio();
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });
  tearDown(Sprache.zuruecksetzen);

  test('LA-63: Der Wegweiser zielt in keinem Zustand auf Schäfchen, Laterne '
      'oder Versteck (16 Level × 100 Seeds)', () {
    var plaeneMitAllem = 0;
    for (var level = 1; level <= 16; level++) {
      for (var i = 0; i < 100; i++) {
        final p = waehleLevelPlan(
          ersterSeed: messSeed(i),
          erzeuge: (seed) => LevelPlan.generate(level: level, seed: seed),
        );
        final dinge = {for (final d in dingeImPlan(p)) d.platz};
        if (level >= 4 && p.fehlendeDinge == 0) plaeneMitAllem++;
        final [k1, k2] = p.crystals;
        for (final (geloest, unten, offen, soll) in [
          (<Cell>{}, true, false, k1),
          ({k1}, true, false, p.torUnten),
          ({k1}, true, true, p.torUnten),
          ({k1}, false, true, k2),
          ({k1, k2}, false, true, p.maze.exit),
          ({k1, k2}, true, true, p.maze.exit),
        ]) {
          final ziel = wegweiserZiel(
            kristalle: p.crystals,
            geloest: geloest,
            tuer: p.maze.exit,
            torUnten: p.torUnten,
            torOffen: offen,
            figurImUnterenRaum: unten,
          );
          final wo = 'Level $level Seed ${p.seed}, $geloest';
          expect(ziel.zelle, soll, reason: wo);
          expect(dinge, isNot(contains(ziel.zelle)), reason: wo);
        }
      }
    }
    expect(plaeneMitAllem, greaterThan(1200));
  });

  for (final level in [7, 13]) {
    testWidgets('Level $level ganz mit allen Dingen: eingeholt, Neustart, '
        '„Zum Start“, geschafft (LA-13, LA-29, LA-50, LA-63, LA-64, LA-68)', (
      tester,
    ) async {
      setView(tester);
      final repo = repoMit([testProfil(naechstesLevel: level)]);
      await tester.pumpWidget(
        DreamfallApp(key: UniqueKey(), seed: 3, repository: repo),
      );
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen', nach: 25);
      var g = _spiel(tester);
      expect(g.level, level);
      final plan = g.session.plan;
      expect(plan.fehlendeDinge, 0);
      expect(plan.sternchen, hasLength(2));
      expect(plan.schaefchen, hasLength(2));
      final vorher = _fortschritt(repo);

      // 1. Durchgang: alles holen; der Nebel kommt, während Grummel noch
      // kichert. Es ist fast alles gezählt, aber nichts gespeichert.
      var d = _Durchgang(tester, g);
      await d.bis(() => d.s.versteck.fundLaeuft && d.s.versteck.fundMs > 200);
      expect(d.s.versteck.geschrumpft, isFalse);
      expect(d.s.schaefchenAbgegeben, greaterThan(0));
      nebelAuf(d.s, plan.maze.exit.y + 0.0);
      await frames(tester, 3);
      expect(d.s.status, LevelStatus.caught);
      expect(_fortschritt(repo), vorher);

      // 2. Durchgang nach „eingeholt“: dasselbe Labyrinth, alles frisch.
      g.restartLevel();
      await tester.pump(_bild);
      expect(_plaetze(g.session.plan), _plaetze(plan));
      _pruefeFrisch(g);
      d = _Durchgang(tester, g);
      await d.bis(() => d.s.schaefchenAbgegeben > 0);
      await frames(tester, 120);
      expect(
        g.hud.value.sterne,
        d.s.sternchenGefunden + d.s.schaefchenAbgegeben,
      );
      // „Zum Start“ mitten im Level: auch das speichert nichts.
      await tester.binding.handlePopRoute();
      await frames(tester, 5);
      await tapText(tester, 'Zum Start', nach: 25);
      expect(_fortschritt(repo), vorher);

      // 3. Durchgang: wieder ins Level und ganz durch.
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen', nach: 25);
      g = _spiel(tester);
      expect(g.level, level);
      _pruefeFrisch(g);
      audio.played.clear();
      d = _Durchgang(tester, g);
      final s = d.s;
      await d.bis(() => s.doorOpen);
      // Vor der Tür steht alles fest, was am Tor und oben zu holen war.
      expect(s.versteck.gefunden && !s.versteck.aktiv, isTrue);
      expect(s.versteck.geschrumpft, isTrue);
      await d.bis(() => false);
      expect(s.status, LevelStatus.won);
      expect(d.ziele, WegweiserArt.values.toSet(), reason: 'LA-63');

      // Jedes Ding genau einmal.
      int ton(Sound t) => audio.played.where((x) => x == t).length;
      expect(ton(Sound.laterne), s.plan.laternen.length);
      expect(ton(Sound.maeh), 2);
      expect((d.grummelGefunden, d.versteckLicht, d.schafSterne), (1, 1, 2));
      expect(s.sternchenGefunden, 2);
      expect(s.schaefchenAbgegeben, 2);
      expect(s.laternen.every((l) => l.anMs != null), isTrue);

      final karte = find.byKey(const ValueKey('ende-karte-0'));
      await frames(tester, 15);
      await tester.tap(karte);
      await frames(tester, 5);
      final p = gespeicherteProfile(repo).single;
      final i = level - 1;
      List<int> nur(int wert) => [
        for (var n = 0; n < 16; n++) n == i ? wert : 0,
      ];
      expect(p.sterneLevel, nur(4));
      expect(p.fundeLevel, nur(2));
      expect(p.schaefchenLevel, nur(2));
      expect(p.mutSterne, 8);
      expect(p.geschafft[i], isTrue);
      expect(p.naechstesLevel, level + 1);
      // Jeder Hinweis-Zähler steigt je Level höchstens um 1.
      for (final z in [
        p.laterneHinweise,
        p.schafHinweise,
        p.versteckHinweise,
      ]) {
        expect(z, 1);
      }

      await tester.pump(const Duration(milliseconds: 2600));
      await frames(tester, 5);
      await tapKey(tester, 'ende-weiter', nach: 25);
      expect(find.text('+8 Mut-Sterne'), findsOneWidget);
      expect(find.text('2 davon gefunden'), findsOneWidget);
      expect(find.text('2 Schäfchen im Bett'), findsOneWidget);
    });
  }
}
