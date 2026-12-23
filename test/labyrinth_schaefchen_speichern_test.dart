import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show UniqueKey, ValueKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle;
import 'helpers/profile_rig.dart';
import 'helpers/schaefchen.dart';

/// Der Weg der Schäfchen vom Spiel bis ins gespeicherte Profil und zurück
/// (UX-Spec 11.8), in der echten App mit Fake-Speicher.

const _bild = Duration(milliseconds: 16);

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

void main() {
  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
  });

  /// Öffnet die App mit [profil] und startet sein nächstes Level. Gesucht wird
  /// ein Labyrinth mit [schafe] frei erreichbaren Schäfchen.
  Future<(DreamfallGame, InMemoryProfilRepository)> starte(
    WidgetTester tester,
    Profil profil, {
    int schafe = 2,
  }) async {
    setView(tester);
    for (var seed = 1; seed < 40; seed++) {
      final repo = repoMit([profil]);
      await tester.pumpWidget(
        DreamfallApp(key: UniqueKey(), seed: seed, repository: repo),
      );
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen', nach: 25);
      final g = _spiel(tester);
      expect(g.level, profil.naechstesLevel);
      if (freieSchafe(g.session.plan, schafe)) return (g, repo);
    }
    throw StateError('kein Seed');
  }

  Profil mira({int level = 7}) => testProfil(naechstesLevel: level);

  /// Bringt die ersten [anzahl] Schäfchen durchs Tor.
  Future<void> insBett(WidgetTester tester, DreamfallGame g, int anzahl) async {
    final s = g.session, m = s.plan.maze;
    kommVorsTor(s, anzahl: anzahl);
    s.steer(richtung(m.torUnten!, m.torOben!));
    while (s.herde.abgaben.isEmpty) {
      await tester.pump(_bild);
    }
    expect(s.schaefchenAbgegeben, anzahl);
  }

  /// Läuft durch die Tür, wer noch folgt, kommt mit. Danach das Geschenk.
  Future<void> durchDieTuer(WidgetTester tester, DreamfallGame g) async {
    final s = g.session, m = s.plan.maze;
    s.solved.addAll(s.plan.crystals);
    final n = m.neighbor(
      m.exit,
      Direction.values.firstWhere((d) => m.isOpen(m.exit, d)),
    );
    stelle(s, n);
    g.mutSterneLevel = 3;
    s.steer(richtung(n, m.exit));
    while (s.status == LevelStatus.playing) {
      await tester.pump(_bild);
    }
    expect(s.status, LevelStatus.won);
    await frames(tester, 15);
    final karte = find.byKey(const ValueKey('ende-karte-0'));
    if (karte.evaluate().isNotEmpty) {
      await tester.tap(karte);
      await frames(tester, 5);
    }
  }

  /// Was aus einem Durchgang ins Profil käme (ohne „zuletzt gespielt“ und den
  /// Zähler der Sprach-Hinweise, die nicht zum Durchgang gehören).
  Map<String, Object?> fortschritt(InMemoryProfilRepository repo) =>
      gespeicherteProfile(repo).single.toJson()
        ..remove('zuletztGespieltAm')
        ..remove('hinweiseGesehen');

  for (final (tor, tuer) in [(0, 0), (2, 0), (0, 2), (1, 1)]) {
    testWidgets('LA-68: $tor Schäfchen am Tor und $tuer an der Tür stehen im '
        'Profil und auf der Karte', (tester) async {
      final (g, repo) = await starte(tester, mira());
      final s = g.session;
      if (tor > 0) {
        await insBett(tester, g, tor);
      } else {
        loeseRaetsel1(s);
      }
      for (final c in s.plan.schaefchen.skip(tor).take(tuer)) {
        laufeZu(s, c);
        for (var i = 0; i < 50; i++) {
          bild(s, 0.016);
        }
      }
      expect(s.schaefchenAbgegeben, tor, reason: 'der Rest folgt noch');
      await durchDieTuer(tester, g);
      final p = gespeicherteProfile(repo).single;
      expect(p.geschafft[6], isTrue);
      expect(p.sterneLevel[6], 3);
      expect(p.fundeLevel[6], s.sternchenGefunden);
      expect(p.schaefchenLevel[6], tor + tuer);
      expect(
        p.schaefchenLevel.where((x) => x > 0).length,
        tor + tuer > 0 ? 1 : 0,
      );
      expect(p.mutSterne, 3 + s.sternchenGefunden + tor + tuer);

      // Die Geschafft-Karte zeigt dieselben Schäfchen (11.6).
      await tester.pump(const Duration(milliseconds: 2600));
      await frames(tester, 5);
      await tapKey(tester, 'ende-weiter', nach: 25);
      expect(find.text('Guten Morgen!'), findsOneWidget);
      expect(find.text('+${p.mutSterne} Mut-Sterne'), findsOneWidget);
      expect(
        find.text('${tor + tuer} Schäfchen im Bett'),
        tor + tuer > 0 ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('LA-68: bester Wert je Level: 2 gespeichert, mit 1 geschafft', (
    tester,
  ) async {
    final (g, repo) = await starte(
      tester,
      mira().copyWith(schaefchenLevel: [0, 0, 0, 0, 0, 0, 2]),
    );
    await insBett(tester, g, 1);
    await durchDieTuer(tester, g);
    final p = gespeicherteProfile(repo).single;
    expect(p.geschafft[6], isTrue);
    expect(p.schaefchenLevel[6], 2);
  });

  testWidgets('Level 16: Die Schäfchen werden mit dem Nachtlicht gespeichert', (
    tester,
  ) async {
    final (g, repo) = await starte(tester, mira(level: 16));
    await insBett(tester, g, 2);
    await durchDieTuer(tester, g);
    expect(gespeicherteProfile(repo).single.schaefchenLevel[15], 0);
    for (var i = 0; i < 3; i++) {
      g.finaleWeiter();
      await tester.pump(_bild);
    }
    final p = gespeicherteProfile(repo).single;
    expect(p.items, contains('nachtlicht'));
    expect(p.schaefchenLevel[15], 2);
  });

  testWidgets('Test für tester 4: „Eingeholt“ mit 2 Schäfchen, danach mit 0 '
      'geschafft: Es zählt nichts', (tester) async {
    final (g, repo) = await starte(tester, mira());
    final vorher = fortschritt(repo);
    await insBett(tester, g, 2);
    nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
    await frames(tester, 5);
    expect(g.session.status, LevelStatus.caught);
    expect(fortschritt(repo), vorher);
    g.restartLevel();
    await frames(tester, 5);
    expect(fortschritt(repo), vorher);
    await durchDieTuer(tester, g);
    final p = gespeicherteProfile(repo).single;
    expect(p.geschafft[6], isTrue);
    expect(p.schaefchenLevel, List.filled(16, 0));
    expect(p.mutSterne, 3);
  });

  testWidgets('„Zum Start“ mit 2 Schäfchen im Bett speichert nichts', (
    tester,
  ) async {
    final (g, repo) = await starte(tester, mira());
    final vorher = fortschritt(repo);
    await insBett(tester, g, 2);
    await tester.binding.handlePopRoute();
    await frames(tester, 5);
    await tapText(tester, 'Zum Start');
    expect(find.byType(GameWidget<DreamfallGame>), findsNothing);
    expect(fortschritt(repo), vorher);
  });

  testWidgets('Die drei Hinweis-Zähler: Profil → Spiel → Speichern', (
    tester,
  ) async {
    final (g, repo) = await starte(
      tester,
      mira().copyWith(
        laterneHinweise: 1,
        schafHinweise: 2,
        versteckHinweise: 3,
      ),
    );
    expect(g.laterneHinweise, 1);
    expect(g.schafHinweise, 2);
    expect(g.versteckHinweise, 3);
    g.onLaterneHinweisGezaehlt!(4);
    g.onSchafHinweisGezaehlt!(5);
    g.onVersteckHinweisGezaehlt!(6);
    await frames(tester, 3);
    final p = gespeicherteProfile(repo).single;
    expect(p.laterneHinweise, 4);
    expect(p.schafHinweise, 5);
    expect(p.versteckHinweise, 6);
    expect(p.torHinweise, 0);
  });
}
