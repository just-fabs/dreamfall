import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/profile_rig.dart' as rig;
import 'helpers/schaefchen.dart';
import 'helpers/versteck.dart';
import 'helpers/versteck_fund.dart';

/// Grummel finden im echten Spiel (UX-Spec 11.4): Töne, Ansage, Neustart.

const _bild = Duration(milliseconds: 16);

void main() {
  late SilentAudio audio;
  late StilleStimme stimme;
  setUp(() {
    Sfx.out = audio = SilentAudio();
    Sprache.out = stimme = StilleStimme();
  });
  tearDown(() => animationenAusOverride = null);

  /// Level 4, Grummel sitzt im Versteck, die Figur steht ein Feld vor der
  /// Zelle vor ihm. Der Nebel ist unten.
  Future<DreamfallGame> vorGrummel(WidgetTester tester) async {
    rig.setView(tester);
    for (var seed = 1; seed < 60; seed++) {
      final g = await starteSpiel(tester, level: 4, seed: seed);
      final s = g.session;
      if (s.plan.versteck == null) continue;
      kommVorsTor(s, anzahl: 0);
      insTor(s);
      while (!s.versteck.aktiv) {
        await tester.pump(_bild);
      }
      anlauf(s);
      s.fog.elapsed = 0;
      s.paused = true;
      await rig.frames(tester, 60);
      s.paused = false;
      audio.played.clear();
      stimme.gesagt.clear();
      return g;
    }
    throw StateError('kein Seed');
  }

  Future<void> bisGefunden(WidgetTester tester, DreamfallGame g) async {
    final s = g.session;
    g
      ..steer(richtung(s.mover.cell, davor(s.plan)))
      ..steer(zuGrummel(s.plan));
    for (var i = 0; i < 60 && !s.versteck.gefunden; i++) {
      expect(audio.played, isEmpty);
      await tester.pump(_bild);
    }
    expect(s.versteck.gefunden, isTrue);
  }

  for (final ruhig in [false, true]) {
    testWidgets(
      'LA-55, LA-51: Kichern bei 0 ms, Licht bei 500 ms, sonst kein '
      'Ton, nur der Satz zum Finden${ruhig ? ', auch ohne Animationen' : ''}',
      (tester) async {
        final g = await vorGrummel(tester);
        animationenAusOverride = ruhig;
        await tester.pump(_bild);
        await bisGefunden(tester, g);
        expect(audio.played, [Sound.giggle]);
        var ms = 0;
        while (audio.played.length == 1) {
          await tester.pump(_bild);
          ms += 16;
        }
        expect(ms, inInclusiveRange(500, 516));
        await rig.frames(tester, 100);
        expect(audio.played, [Sound.giggle, Sound.light]);
        // Der Satz zum Finden, ab 700 ms (LA-49).
        expect(stimme.gesagt.last, 'versteck_gefunden');
        expect(g.session.versteck.aktiv, isFalse);
      },
    );
  }

  testWidgets('Semantik: „Da lugt jemand hervor“, dann „Grummel gefunden“', (
    tester,
  ) async {
    final halter = tester.ensureSemantics();
    final g = await vorGrummel(tester);
    await rig.frames(tester, 2);
    expect(find.bySemanticsLabel('Da lugt jemand hervor'), findsOneWidget);
    await bisGefunden(tester, g);
    await rig.frames(tester, 2);
    expect(find.bySemanticsLabel('Da lugt jemand hervor'), findsNothing);
    expect(find.bySemanticsLabel('Grummel gefunden'), findsOneWidget);
    final ansage = g.hud.value.versteck;
    expect(ansage!.ansagen, isTrue);
    await rig.frames(tester, 120);
    expect(g.hud.value.versteck, same(ansage), reason: 'eine Ansage');
    halter.dispose();
  });

  testWidgets('LA-46, LA-50: „Eingeholt“ in den Phasen und Neustart: volle '
      'Größe, das Versteck ist wieder frei', (tester) async {
    final g = await vorGrummel(tester);
    final groesse = g.session.grummelGroesse(1);
    await bisGefunden(tester, g);
    await rig.frames(tester, 40);
    expect(g.session.grummelGroesse(1), closeTo(groesse * 0.85, 1e-9));
    nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
    await rig.frames(tester, 3);
    expect(g.session.status, LevelStatus.caught);
    g.restartLevel();
    await rig.frames(tester, 3);
    final s = g.session;
    expect(s.grummelGroesse(1), closeTo(0.95, 1e-9));
    expect((s.versteck.aktiv, s.versteck.gefunden), (false, false));
    expect(g.hud.value.versteck, isNull);
    kommVorsTor(s, anzahl: 0);
    insTor(s);
    for (var i = 0; i < 60 && !s.versteck.aktiv; i++) {
      await tester.pump(_bild);
    }
    expect(s.versteck.aktiv, isTrue);
  });

  testWidgets('Pause, Atemkarte und Rätsel 2 mitten in den Phasen', (
    tester,
  ) async {
    final g = await vorGrummel(tester);
    await bisGefunden(tester, g);
    final s = g.session;
    await rig.frames(tester, 10);
    for (final (an, aus) in [
      (g.pausieren, g.weiterTraeumen),
      (g.startBreathPause, g.endBreathPause),
    ]) {
      an();
      await tester.pump(_bild);
      final ms = s.versteck.fundMs;
      await rig.frames(tester, 60);
      expect(s.versteck.fundMs, ms);
      aus();
    }
    nebelAuf(s, 2);
    final m = s.plan.maze, k = s.plan.crystals.last;
    final n = m.neighbor(k, ausgaenge(m, k).first);
    stelle(s, n);
    g.steer(richtung(n, k));
    s.mover.progress = 0.99;
    await tester.pump(_bild);
    expect(s.activePuzzle, k);
    expect((s.versteck.aktiv, s.versteck.geschrumpft), (false, true));
    expect(s.fog.edge, closeTo(1.5, 0.05));
    g.puzzleSolved();
    await rig.frames(tester, 150);
    expect(
      audio.played.where((t) => t == Sound.light),
      hasLength(1),
      reason: 'nur der Lichtstoß vom Rätsel',
    );
    g.steer(ausgaenge(m, k).first);
    stelle(s, davor(s.plan));
    g.steer(zuGrummel(s.plan));
    expect(s.mover.isMoving, isTrue, reason: 'Zelle frei');
  });
}
