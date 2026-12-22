import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/schaefchen.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show UniqueKey, ValueKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/profile_rig.dart' as rig;
import 'helpers/schaefchen.dart';

/// Abgabe am Tor im echten Spiel (UX-Spec 11.2, 11.6): Töne, Zähler, Pause,
/// Neustart, Ansagen.

const _bild = Duration(milliseconds: 16);

void main() {
  late SilentAudio audio;
  setUp(() {
    Sfx.out = audio = SilentAudio();
    Sprache.out = StilleStimme();
  });
  tearDown(() => animationenAusOverride = null);

  int ton(Sound t) => audio.played.where((x) => x == t).length;

  /// Spiel mit [anzahl] folgenden Schäfchen, die Figur läuft gerade aus dem
  /// Tor-Feld. Der Nebel ist unten.
  Future<DreamfallGame> abgabe(
    WidgetTester tester, {
    int level = 7,
    int anzahl = 2,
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
      await rig.frames(tester, 10);
      final g = tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
      if (!freieSchafe(g.session.plan, level < 7 ? 1 : 2)) continue;
      final s = g.session, m = s.plan.maze;
      kommVorsTor(s, anzahl: anzahl);
      await rig.frames(tester, 10);
      s.steer(richtung(m.torUnten!, m.torOben!));
      while (s.herde.abgaben.isEmpty) {
        await tester.pump(_bild);
      }
      audio.played.clear();
      return g;
    }
    throw StateError('kein Seed für Level $level');
  }

  testWidgets('LA-09, LA-64: je Schäfchen ein `pling`, einmal `light`, die '
      'Sterne fliegen ab 900 ms und zählen bei 1400 ms', (tester) async {
    for (final n in [1, 2]) {
      final g = await abgabe(tester, anzahl: n);
      final a = g.session.herde.abgaben.single;
      expect(g.session.schaefchenAbgegeben, n);
      while (a.ms < 2000) {
        final ms = a.ms;
        expect(
          ton(Sound.pling),
          [for (var k = 1; k <= n; k++) 400 + 150 * k]
              .where((t) => ms >= t)
              .length,
          reason: '$ms ms',
        );
        expect(ton(Sound.light), ms >= 900 ? 1 : 0);
        expect(
          g.hud.value.fluege,
          hasLength(ms >= 900 && ms < 1400 ? n : 0),
          reason: '$ms ms',
        );
        expect(g.hud.value.sterne, ms >= 1400 ? n : 0, reason: '$ms ms');
        await tester.pump(_bild);
      }
      expect(g.sternEffekte.aktiv, isEmpty);
    }
  });

  testWidgets('LA-64: Zähler zählt Sternchen und Schäfchen zusammen, höchstens '
      '4, Semantik „Mut-Sterne unterwegs: N“', (tester) async {
    final halter = tester.ensureSemantics();
    final g = await abgabe(tester);
    final s = g.session;
    expect(find.bySemanticsLabel(RegExp('unterwegs')), findsNothing);
    expect(s.plan.sternchen, hasLength(2));
    var n = 0;
    for (final c in s.plan.sternchen) {
      expect(s.sammleSternchen(c), isTrue);
      await rig.frames(tester, 3);
    }
    while (n < 4) {
      await tester.pump(_bild);
      expect(g.hud.value.sterne, greaterThanOrEqualTo(n));
      n = g.hud.value.sterne;
      expect(n, lessThanOrEqualTo(4));
    }
    await rig.frames(tester, 60);
    expect(g.hud.value.sterne, 4);
    expect(find.bySemanticsLabel('Mut-Sterne unterwegs: 4'), findsOneWidget);
    expect(s.sternchenGefunden, 2, reason: 'getrennt gezählt');
    expect(s.schaefchenAbgegeben, 2);
    halter.dispose();
  });

  testWidgets('LA-15: „Animationen entfernen“: nichts fliegt, die Zahl springt '
      'bei 900 ms, Töne wie sonst', (tester) async {
    animationenAusOverride = true;
    final g = await abgabe(tester);
    final a = g.session.herde.abgaben.single;
    while (a.ms < 2000) {
      expect(g.hud.value.fluege, isEmpty);
      expect(g.hud.value.zaehlerMs, isNull);
      expect(g.hud.value.sterne, a.ms >= 900 ? 2 : 0, reason: '${a.ms} ms');
      await tester.pump(_bild);
    }
    expect((ton(Sound.pling), ton(Sound.light)), (2, 1));
  });

  testWidgets(
    'Pause, Atemkarte und Rätsel 2 mitten in der Abgabe: Alles steht, '
    'danach genau ein Lichtstoß',
    (tester) async {
      final g = await abgabe(tester);
      final s = g.session, a = s.herde.abgaben.single;
      Future<void> steht(void Function() an, void Function() aus) async {
        an();
        await tester.pump(_bild);
        final ms = a.ms;
        final sterne = [for (final e in g.sternEffekte.aktiv) e.ms];
        await rig.frames(tester, 80);
        expect(a.ms, ms);
        expect([for (final e in g.sternEffekte.aktiv) e.ms], sterne);
        expect(ton(Sound.light), 0);
        aus();
        await rig.frames(tester, 8);
        expect(a.ms, greaterThan(ms));
      }

      await steht(g.pausieren, g.weiterTraeumen);
      await steht(g.startBreathPause, g.endBreathPause);
      // Rätsel 2: Die Figur läuft in den Kristall.
      final m = s.plan.maze, k = s.plan.crystals.last;
      final n = m.neighbor(
        k,
        Direction.values.firstWhere((d) => m.isOpen(k, d)),
      );
      stelle(s, n);
      s.steer(richtung(n, k));
      while (g.currentPuzzle == null) {
        await tester.pump(_bild);
      }
      expect(a.ms, lessThan(900));
      final ms = a.ms;
      await rig.frames(tester, 80);
      expect(a.ms, ms);
      expect(ton(Sound.light), 0);
      g.puzzleSolved();
      expect(ton(Sound.light), 1, reason: 'der vom Rätsel');
      while (a.ms < 2000) {
        await tester.pump(_bild);
      }
      expect(ton(Sound.light), 2);
      expect(ton(Sound.pling), 2);
      expect(g.hud.value.sterne, 2);
    },
  );

  testWidgets(
    'LA-13: „Eingeholt“ und Neustart mitten in der Abgabe: Bett leer, '
    'Zähler aus, kein später Lichtstoß',
    (tester) async {
      for (final bei in [100, 480, 800, 1200]) {
        final g = await abgabe(tester);
        while (g.session.herde.abgaben.single.ms < bei) {
          await tester.pump(_bild);
        }
        nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
        await rig.frames(tester, 3);
        expect(g.session.status, LevelStatus.caught);
        expect(g.sternEffekte.aktiv, isEmpty);
        final licht = ton(Sound.light), pling = ton(Sound.pling);
        g.restartLevel();
        await tester.pump(_bild);
        final s = g.session;
        expect(s.schaefchenAbgegeben, 0);
        expect(s.herde.abgaben, isEmpty);
        expect(s.herde.geweckt, isFalse);
        for (final k in s.herde.staende) {
          expect(k.zustand, SchafZustand.schlaeft);
        }
        expect(g.hud.value.sterne, 0);
        final nebel = s.fog.elapsed;
        await rig.frames(tester, 120);
        expect(s.fog.elapsed, nebel, reason: 'steht, bis das Kind losläuft');
        expect((ton(Sound.light), ton(Sound.pling)), (licht, pling));
        expect(g.hud.value.sterne, 0);
      }
    },
  );

  testWidgets('LA-10: Tür vor Ablauf der 900 ms: Die Sterne vom Tor stehen im '
      'Zähler, kein Lichtstoß', (tester) async {
    final g = await abgabe(tester);
    final s = g.session, m = s.plan.maze;
    s.solved.addAll(s.plan.crystals);
    final n = m.neighbor(
      m.exit,
      Direction.values.firstWhere((d) => m.isOpen(m.exit, d)),
    );
    stelle(s, n);
    s.steer(richtung(n, m.exit));
    while (s.status == LevelStatus.playing) {
      await tester.pump(_bild);
    }
    expect(s.herde.abgaben.single.ms, lessThan(900));
    await rig.frames(tester, 80);
    expect(g.hud.value.sterne, 2);
    expect(g.hud.value.fluege, isEmpty);
    expect(s.schaefchenAbgegeben, 2);
    expect(ton(Sound.light), 0);
  });

  testWidgets('Semantik: „Schäfchen im Bett“, angesagt beim Wechsel, ohne '
      'Neubau in jedem Bild', (tester) async {
    final halter = tester.ensureSemantics();
    final g = await abgabe(tester, level: 3, anzahl: 1);
    expect(g.hud.value.schaefchen.single!.text, 'Schäfchen folgt dir');
    while (g.session.herde.abgaben.single.ms < 1700) {
      await tester.pump(_bild);
    }
    await tester.pump();
    final daten = tester.getSemantics(
      find.bySemanticsLabel('Schäfchen im Bett'),
    );
    expect(daten.flagsCollection.isLiveRegion, isTrue);
    expect(find.byKey(const ValueKey('semantik-schaefchen-0')), findsOneWidget);
    final ansage = g.hud.value.schaefchen.single!;
    expect(g.freierBereich.contains(ansage.ort), isTrue);
    await rig.frames(tester, 60);
    expect(g.hud.value.schaefchen.single, same(ansage));
    halter.dispose();
  });

  testWidgets('Der Begleiter bleibt 15 px hinter der Figur, wenn die Kette ins '
      'Bett geht', (tester) async {
    final g = await abgabe(tester);
    final kette = g.world.children.whereType<KetteComponent>().single;
    final s = g.session;
    while (s.herde.abgaben.single.ms < 1000) {
      final soll = s.herde.verlauf.hinter(15 / 32)!;
      expect(kette.begleiterOrt, g.layout.cellCenter(soll.x, soll.y));
      await tester.pump(_bild);
    }
  });
}
