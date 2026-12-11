import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// R4-07 (UX-Spec 8.6.3): Antippen der Figuren erzeugt Laute — A2 Begleiter,
/// A2 Grummel, Mut-Buch „Reise fertig“ Grummel. Geprüft über
/// `SilentAudio.played` im echten Widgetbaum.
void main() {
  late SilentAudio audio;

  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
    Sprache.einstellungen(const Einstellungen());
  });

  tearDown(() {
    Sfx.einstellungen(const Einstellungen());
    Sprache.zuruecksetzen();
  });

  Future<void> hub(WidgetTester tester, Profil p) async {
    setView(tester);
    await tester.pumpWidget(DreamfallApp(seed: 3, repository: repoMit([p])));
    await frames(tester, 20);
    await tapText(tester, p.name);
    await frames(tester, 10);
    // Ein Level-Start-Laut wäre hier nicht zu hören (A2 hat kein Level); die
    // Entprellung beginnt trotzdem frisch.
    Figuren.sounds.zuruecksetzen();
    audio.played.clear();
  }

  group('A2: Figuren antippen', () {
    for (final b in Begleiter.values) {
      testWidgets('Begleiter ${b.name}: ein Laut aus seiner Gruppe', (
        tester,
      ) async {
        final basis = testProfil(name: 'Mira');
        await hub(
          tester,
          Profil.fromJson({...basis.toJson(), 'begleiter': b.name}),
        );
        await tester.tap(find.byKey(const ValueKey('hub-begleiter')));
        await frames(tester, 3);
        expect(audio.played, hasLength(1));
        expect(begleiterGruppe(b), contains(audio.played.single));
      });
    }

    testWidgets('Begleiter: zweiter Tipp innerhalb von 3 s bleibt still', (
      tester,
    ) async {
      await hub(tester, testProfil(name: 'Mira'));
      await tester.tap(find.byKey(const ValueKey('hub-begleiter')));
      await tester.tap(find.byKey(const ValueKey('hub-begleiter')));
      await frames(tester, 3);
      expect(audio.played, hasLength(1), reason: 'Entprellung 3 s');
    });

    for (final stufe in [0, 3, 8]) {
      testWidgets('Grummel (Stufe $stufe): ein Laut aus dem Stufenpool', (
        tester,
      ) async {
        await hub(tester, testProfil(name: 'Mira', grummelStufe: stufe));
        await tester.tap(find.byKey(const ValueKey('hub-grummel')));
        await frames(tester, 3);
        expect(audio.played, hasLength(1));
        expect(
          grummelPool(stufe).map((e) => e.sound),
          contains(audio.played.single),
        );
      });
    }

    testWidgets('Stumm: kein Laut', (tester) async {
      await hub(tester, testProfil(name: 'Mira'));
      Sfx.einstellungen(const Einstellungen(stumm: true));
      await tester.tap(find.byKey(const ValueKey('hub-begleiter')));
      await tester.tap(find.byKey(const ValueKey('hub-grummel')));
      await frames(tester, 3);
      expect(audio.played, isEmpty);
    });

    testWidgets('Erzählstimme spricht: Grummel schweigt, Begleiter nicht', (
      tester,
    ) async {
      await hub(tester, testProfil(name: 'Mira'));
      Sfx.stimmeSpricht(true);
      await tester.tap(find.byKey(const ValueKey('hub-grummel')));
      await tester.tap(find.byKey(const ValueKey('hub-begleiter')));
      Sfx.stimmeSpricht(false);
      await frames(tester, 3);
      expect(audio.played, hasLength(1));
      expect(
        begleiterGruppe(Begleiter.schnuffi) + begleiterGruppe(Begleiter.robi) +
            begleiterGruppe(Begleiter.baeri),
        contains(audio.played.single),
      );
    });
  });

  testWidgets('Mut-Buch „Reise fertig“: Grummel antippen spielt einen Laut', (
    tester,
  ) async {
    await hub(
      tester,
      testProfil(name: 'Mira', naechstesLevel: 16).copyWith(
        abspannGesehen: true,
        grummelStufe: 8,
        hoechsteGrummelStufe: 8,
        reisen: 1,
      ),
    );
    await tapKey(tester, 'mutbuch');
    Figuren.sounds.zuruecksetzen();
    audio.played.clear();
    await tester.tap(find.byKey(const ValueKey('mutbuch-grummel')));
    await frames(tester, 3);
    expect(audio.played, hasLength(1));
    expect(
      grummelPool(8).map((e) => e.sound),
      contains(audio.played.single),
    );
  });

  testWidgets('R4-07 (d): Rätsel gelöst spielt die Freude nur einmal', (
    tester,
  ) async {
    setView(tester);
    await tester.pumpWidget(
      DreamfallApp(seed: 3, repository: repoMit([testProfil(name: 'Mira')])),
    );
    await frames(tester, 20);
    await tapText(tester, 'Mira');
    await tapText(tester, 'Weiter träumen');
    await frames(tester, 25);
    final game = tester
        .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
        .game!;
    Figuren.sounds.zuruecksetzen();
    audio.played.clear();
    game.puzzleOeffnen(MinigameType.rechnen);
    game.puzzleSolved();
    await frames(tester, 3);
    final freude = begleiterFreude(game.begleiter);
    expect(audio.played.where((s) => s == freude), hasLength(1));
  });
}
