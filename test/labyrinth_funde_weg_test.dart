// RS-04: Der Weg der Sternchen-Funde vom Spiel bis ins gespeicherte Profil
// (`DreamfallGame.onLevelEnde` → `main.dart` → `ProfilVerwaltung.levelEnde`).

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

void main() {
  setUp(() => Sfx.out = SilentAudio());

  testWidgets('Funde: Sternchen einsammeln, Level gewinnen, im Profil', (
    tester,
  ) async {
    setView(tester);
    final repo = repoMit([testProfil(name: 'Mira', naechstesLevel: 5)]);
    await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
    await frames(tester, 20);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 25);
    final g = _game(tester);
    expect(g.level, 5);
    final plan = g.session.plan;
    expect(plan.sternchen, isNotEmpty, reason: 'Level 5 hat Sternchen');
    for (final c in plan.sternchen) {
      expect(g.session.sammleSternchen(c), isTrue);
    }
    final funde = plan.sternchen.length;
    expect(g.session.sternchenGefunden, funde);
    g.mutSterneLevel = 2;
    g.session.status = LevelStatus.won;
    await frames(tester, 15);
    // Mit Geschenk speichert der Tipp aufs Geschenk, ohne gleich beim Ende.
    final karte = find.byKey(const ValueKey('ende-karte-0'));
    if (karte.evaluate().isNotEmpty) {
      await tester.tap(karte);
      await frames(tester, 5);
    }
    final p = gespeicherteProfile(repo).single;
    expect(p.geschafft[4], isTrue);
    expect(p.fundeLevel[4], funde, reason: 'fundeLevel wurde gespeichert');
  });

  test('„Nochmal träumen“ behält die Funde', () {
    final jetzt = DateTime.utc(2026, 12, 1);
    final p = testProfil(
      naechstesLevel: 17,
    ).mitLevelEnde(level: 5, sterne: 2, funde: 2, jetzt: jetzt);
    expect(p.fundeLevel[4], 2);
    final neu = p.nochmalTraeumen(jetzt: jetzt);
    expect(neu.fundeLevel[4], 2);
    expect(neu.fundeLevel, p.fundeLevel);
  });
}
