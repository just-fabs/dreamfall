import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/profile_rig.dart' as rig;
import 'helpers/schaefchen.dart';
import 'helpers/versteck.dart';

/// Grummels Versteck im echten Spiel (UX-Spec 11.4).

const _bild = Duration(milliseconds: 16);

void main() {
  late SilentAudio audio;
  late StilleStimme stimme;
  setUp(() {
    Sfx.out = audio = SilentAudio();
    Sprache.out = stimme = StilleStimme();
  });
  tearDown(() => animationenAusOverride = null);

  /// Level 4 mit Versteck, die Figur steht vor dem offenen Tor, der Nebel
  /// [reihen] Reihen darunter.
  Future<DreamfallGame> vorDemTor(
    WidgetTester tester, {
    double reihen = 2,
  }) async {
    rig.setView(tester);
    for (var seed = 1; seed < 40; seed++) {
      final g = await starteSpiel(tester, level: 4, seed: seed);
      final s = g.session;
      if (s.plan.versteck == null) continue;
      kommVorsTor(s, anzahl: 0);
      nebelAuf(s, s.plan.maze.torUnten!.y - reihen);
      s.paused = true;
      await rig.frames(tester, 80);
      s.paused = false;
      return g;
    }
    throw StateError('kein Seed');
  }

  Future<void> bisVersteckt(WidgetTester tester, DreamfallGame g) async {
    insTor(g.session);
    for (var i = 0; i < 60 && !g.session.versteck.aktiv; i++) {
      await tester.pump(_bild);
    }
    expect(g.session.versteck.aktiv, isTrue);
  }

  testWidgets('LA-41: Er taucht ab, wenn die Kante im Bild ist, sonst sitzt er '
      'gleich im Versteck; kein Ton, nur die Ansage', (tester) async {
    var g = await vorDemTor(tester);
    audio.played.clear();
    stimme.gesagt.clear();
    await bisVersteckt(tester, g);
    expect(g.session.versteck.tauchtAb, isTrue);
    await rig.frames(tester, 26);
    expect(g.session.versteck.lugt, isTrue);
    expect(audio.played, isEmpty);
    // Die Ansage zum Versteckspiel (LA-49).
    expect(stimme.gesagt.where((id) => !id.startsWith('level_')), [
      'name_grummel',
      'versteck_start',
    ]);

    g = await vorDemTor(tester, reihen: 7);
    await bisVersteckt(tester, g);
    expect(g.session.versteck.lugt, isTrue);
  });

  testWidgets('LA-50: „Eingeholt“ und Neustart: Grummel schläft an der '
      'Nebelkante, das Versteck ist frei', (tester) async {
    final g = await vorDemTor(tester);
    await bisVersteckt(tester, g);
    await rig.frames(tester, 40);
    expect(g.hud.value.versteck, isNotNull);
    nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
    await rig.frames(tester, 3);
    expect(g.session.status, LevelStatus.caught);
    final platz = g.session.plan.versteck;
    g.restartLevel();
    await rig.frames(tester, 3);
    final s = g.session;
    expect(s.plan.versteck, platz);
    expect((s.versteck.aktiv, s.started), (false, false));
    expect(g.hud.value.versteck, isNull);
    // Der nächste Durchgang versteckt ihn wieder.
    kommVorsTor(s, anzahl: 0);
    await bisVersteckt(tester, g);
  });

  testWidgets('LA-52: In Pause, Atemkarte und Minigame steht die Uhr', (
    tester,
  ) async {
    final g = await vorDemTor(tester);
    await bisVersteckt(tester, g);
    await rig.frames(tester, 40);
    final s = g.session;
    Future<void> steht(void Function() an, void Function() aus) async {
      an();
      await tester.pump(_bild);
      final ms = s.versteck.ms;
      await rig.frames(tester, 60);
      expect(s.versteck.ms, ms);
      aus();
      await rig.frames(tester, 5);
      expect(s.versteck.ms, greaterThan(ms));
    }

    await steht(g.pausieren, g.weiterTraeumen);
    await steht(g.startBreathPause, g.endBreathPause);
    await steht(() {
      s.activePuzzle = s.plan.crystals.first;
      g.puzzleOeffnen(s.plan.puzzleTypes.first);
    }, g.puzzleSolved);
  });

  testWidgets('LA-48: Tippen auf Grummel wirkt nicht, ein Wisch über ihm '
      'steuert die Figur', (tester) async {
    final g = await vorDemTor(tester);
    await bisVersteckt(tester, g);
    await rig.frames(tester, 40);
    final s = g.session, m = s.plan.maze, v = s.plan.versteck!;
    // In der Zelle vor ihm, damit er im Bild ist.
    final davor = gang(m, v).nachbar;
    stelle(s, davor);
    s.fog.elapsed = 0;
    await rig.frames(tester, 80);
    final mitte = g.layout.cellCenter(v.x + 0.0, v.y + 0.0);
    final p = g.camera.viewfinder.position, zoom = g.camera.viewfinder.zoom;
    final ort = Offset(
      (mitte.dx - p.x) * zoom + g.size.x / 2,
      (mitte.dy - p.y) * zoom + g.size.y / 2,
    );
    expect((Offset.zero & Size(g.size.x, g.size.y)).contains(ort), isTrue);
    audio.played.clear();
    await tester.tapAt(ort);
    await rig.frames(tester, 10);
    expect(s.mover.isMoving, isFalse);
    expect(s.mover.cell, davor);
    expect(s.versteck.lugt, isTrue);
    expect(audio.played, isEmpty);

    final weg = richtung(davor, v).opposite;
    final offen = m.isOpen(davor, weg)
        ? weg
        : [
            for (final d in Direction.values)
              if (m.isOpen(davor, d) && m.neighbor(davor, d) != v) d,
          ].first;
    await tester.dragFrom(ort, Offset(offen.dx * 60.0, -offen.dy * 60.0));
    expect(s.mover.moving, offen);
  });

  testWidgets('Semantik: „Da lugt jemand hervor“, ohne Neubau in jedem Bild, '
      'weg nach dem Ende', (tester) async {
    final halter = tester.ensureSemantics();
    final g = await vorDemTor(tester);
    expect(find.bySemanticsLabel('Da lugt jemand hervor'), findsNothing);
    await bisVersteckt(tester, g);
    await rig.frames(tester, 40);
    expect(find.bySemanticsLabel('Da lugt jemand hervor'), findsOneWidget);
    expect(find.byKey(const ValueKey('semantik-versteck-0')), findsOneWidget);
    final ansage = g.hud.value.versteck;
    expect(g.freierBereich.contains(ansage!.ort), isTrue);
    await rig.frames(tester, 40);
    expect(g.hud.value.versteck, same(ansage));
    final s = g.session;
    stelle(s, s.plan.maze.exit);
    nebelAuf(s, s.plan.versteck!.y + 0.01);
    await rig.frames(tester, 3);
    expect(find.bySemanticsLabel('Da lugt jemand hervor'), findsNothing);
    halter.dispose();
  });

  testWidgets('LA-45: Endet das Versteck, gibt es keinen Ton und keinen Satz', (
    tester,
  ) async {
    final g = await vorDemTor(tester);
    await bisVersteckt(tester, g);
    await rig.frames(tester, 40);
    final s = g.session;
    stelle(s, s.plan.maze.exit);
    await rig.frames(tester, 2);
    audio.played.clear();
    stimme.gesagt.clear();
    final sterne = g.hud.value.sterne;
    nebelAuf(s, s.plan.versteck!.y - 0.001);
    while (s.versteck.aktiv) {
      await tester.pump(_bild);
    }
    await rig.frames(tester, 10);
    expect(s.status, LevelStatus.playing);
    expect(audio.played, isEmpty);
    expect(stimme.gesagt, isEmpty);
    expect(g.hud.value.sterne, sterne);
    expect(g.hud.value.versteck, isNull);
  });
}
