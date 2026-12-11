import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/rang.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/glitzerspur.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart' as rig;

/// RT-01 und NZ-02 (Review Stufe 2): Tests am echten Neustart
/// (`DreamfallGame.restartLevel`, der Knopf „Nochmal“ nach „eingeholt“).
///  (a) L2-07: Nach dem Neustart ist die Spur leer.
///  (b) L2-19: Nach „eingeholt“ und Neustart ist nichts im Profil gespeichert.
///  (c) Der Neustart rechnet mit dem aktuellen Rang, nicht mit dem Startrang.

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

const _kind = PlayerSetup(name: 'Finn', albtraumName: 'Wusel');

Future<DreamfallGame> _starte(WidgetTester tester, {int level = 5}) async {
  rig.setView(tester);
  await tester.pumpWidget(
    DreamfallApp(seed: 13, startLevel: level, setup: _kind),
  );
  await tester.pump(const Duration(milliseconds: 100));
  return _spiel(tester);
}

/// Stellt die Figur auf eine Wegzelle und lässt sie auf einer senkrechten
/// Strecke ein Stück nach oben laufen, damit die Spur Strecken hat.
Future<void> _laufeEinStueck(WidgetTester tester, DreamfallGame game) async {
  final s = game.session;
  final route = s.plan.route;
  final i = route.indexWhere((c) => c.y >= 2);
  final k = [
    for (var j = i; j < route.length - 1; j++)
      if (route[j + 1].y == route[j].y + 1) j,
  ].first;
  s.mover
    ..cell = route[k]
    ..moving = null;
  game.steer(Direction.up);
  await _frames(tester, 4);
  expect(s.mover.moving, Direction.up, reason: 'Vorbedingung: Figur läuft');
}

/// Der Nebel holt die Figur ein, mitten auf der Strecke: Die Kante liegt
/// knapp über der Figur, die Strecke vor ihr bleibt in der Spur (die Spur
/// verweht nur, was ganz unter dem Nebel liegt).
Future<void> _eingeholt(WidgetTester tester, DreamfallGame game) async {
  final s = game.session;
  s.started = true;
  final kante = min(s.mover.y + 0.3, s.mover.y.floor() + 0.99);
  s.fog.elapsed = (kante + 1) * s.plan.timeLimit / s.plan.maze.height;
  for (var i = 0; i < 30 && s.status == LevelStatus.playing; i++) {
    await _frames(tester, 1);
  }
  expect(s.status, LevelStatus.caught);
  expect(game.overlays.isActive(Overlays.caught), isTrue);
}

void main() {
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('RT-01 (a) L2-07: nach dem Neustart ist die Spur leer', (
    tester,
  ) async {
    final game = await _starte(tester);
    await _laufeEinStueck(tester, game);
    final alteSpur = game.world.children
        .whereType<GlitzerspurComponent>()
        .single
        .spur;
    expect(game.session.spur, isNotEmpty, reason: 'Vorbedingung: Spur da');
    expect(alteSpur.sichtbar, isNotEmpty, reason: 'Vorbedingung: Körner da');

    await _eingeholt(tester, game);
    expect(
      game.session.spur,
      isNotEmpty,
      reason: 'Vorbedingung: beim Einholen liegt noch Spur',
    );
    game.restartLevel();
    await _frames(tester, 2);

    expect(game.session.status, LevelStatus.playing);
    expect(game.session.spur, isEmpty);
    final neueSpur = game.world.children
        .whereType<GlitzerspurComponent>()
        .single
        .spur;
    expect(identical(neueSpur, alteSpur), isFalse);
    expect(neueSpur.sichtbar, isEmpty);
    expect(identical(neueSpur.session, game.session), isTrue);
  });

  testWidgets(
    'NZ-02 (b) L2-19: nach „eingeholt“ und Neustart ist nichts gespeichert',
    (tester) async {
      rig.setView(tester);
      final repo = rig.repoMit([rig.testProfil(name: 'Mira')]);
      await tester.pumpWidget(DreamfallApp(seed: 13, repository: repo));
      await _frames(tester, 10);
      await rig.tapText(tester, 'Mira');
      await rig.tapText(tester, 'Weiter träumen', nach: 30);
      final game = _spiel(tester);
      final vorher = Map<String, String>.of(repo.store.daten);
      expect(vorher, isNotEmpty);
      final profilVorher = rig.gespeicherteProfile(repo).single.toJson();

      // Ein Sternchen einsammeln, damit aus dem Durchgang etwas zu
      // speichern wäre.
      final stern = game.session.plan.sternchen.first;
      final (richtung, nachbar) = Direction.values
          .where((d) => game.session.plan.maze.isOpen(stern, d))
          .map((d) => (d, game.session.plan.maze.neighbor(stern, d)))
          .first;
      game.session.mover
        ..cell = nachbar
        ..moving = null;
      game.steer(richtung.opposite);
      await _frames(tester, 90);
      expect(game.session.sternchenGefunden, 1, reason: 'Vorbedingung');
      expect(game.hud.value.sterne, 1);

      await _eingeholt(tester, game);
      await _frames(tester, 10);
      final nachEingeholt = rig.gespeicherteProfile(repo).single.toJson();
      game.restartLevel();
      await _frames(tester, 10);
      expect(game.session.sternchenGefunden, 0);

      // Der Neustart selbst schreibt nichts.
      expect(rig.gespeicherteProfile(repo).single.toJson(), nachEingeholt);
      // Aus dem abgebrochenen Durchgang ist nichts im Fortschritt: weder
      // Funde, Sterne, Items noch das nächste Level. (Der Sprach-Hinweis-
      // Zähler `hinweiseGesehen` zählt, sobald ein Hinweis lief; er gehört
      // nicht zum Durchgang.)
      for (final k in [
        'fundeLevel',
        'sterneLevel',
        'naechstesLevel',
        'geschafft',
        'endeLevel',
        'items',
        'itemLevel',
        'getragen',
        'reisen',
        'hilfen',
        'grummelStufe',
      ]) {
        expect(nachEingeholt[k], profilVorher[k], reason: 'Feld $k');
      }
    },
  );

  testWidgets(
    'NZ-02 (c): der Neustart rechnet mit dem aktuellen Rang, nicht dem Startrang',
    (tester) async {
      final game = await _starte(tester, level: 5);
      final vor = game.session.plan;
      final typ = vor.puzzleTypes.first;
      final startSek = vor.puzzleSeconds.first;
      final rangVorher = game.difficulty.rangFor(typ);

      // Das Kind löst das Rätsel fehlerfrei und schnell, mehrmals: der Rang
      // steigt (8.7.5).
      for (var i = 0; i < 3; i++) {
        game.puzzleOeffnen(typ);
        game.puzzleSolved();
      }
      final rangJetzt = game.difficulty.rangFor(typ);
      expect(rangJetzt, greaterThan(rangVorher), reason: 'Vorbedingung');

      await _eingeholt(tester, game);
      game.restartLevel();
      await _frames(tester, 2);

      final nach = game.session.plan;
      final mitAktuellem = LevelPlan.raetselSekunden(
        nach.puzzleTypes,
        level: 5,
        alter: game.alter,
        rangFor: (t) => effektiverRang(game.difficulty.rangFor(t), 5, game.alter),
      );
      final mitStartrang = LevelPlan.raetselSekunden(
        nach.puzzleTypes,
        level: 5,
        alter: game.alter,
        rangFor: (t) => effektiverRang(startRang(t, game.alter), 5, game.alter),
      );
      expect(
        mitAktuellem.first,
        isNot(mitStartrang.first),
        reason: 'Vorbedingung: Rang ändert die Rätselzeit',
      );
      expect(startSek, mitStartrang.first);
      expect(nach.puzzleSeconds, mitAktuellem);
      expect(nach.puzzleSeconds.first, isNot(startSek));
      // Das Zeitlimit folgt den neuen Zeiten.
      expect(game.session.fog.timeLimit, nach.timeLimit);
    },
  );
}
