import 'dart:math';

import 'package:dreamfall/audio/figuren_sounds.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/item_bestand.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/veraenderungen.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Strang C, Teil 2a: Item-Auswahl mit Symbol-Kacheln und die Animation
/// „Grummel setzt es auf“ (ux-spec 8.5.4).

DreamfallGame _game(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Profil, das in allen 7 Slots ein Item trägt: jedes Angebot ersetzt eins.
ItemBestand _volleSlots() {
  final erste = [for (final s in ItemSlot.values) itemsImSlot(s).first];
  return ItemBestand(
    items: [for (final i in erste) i.id],
    getragen: {for (final i in erste) i.slot: i.id},
  );
}

/// Speicher, der die Schreibvorgänge der Profildatei zählt.
class _ZaehlStore extends InMemoryStore {
  _ZaehlStore(super.start);

  int profilSchreibvorgaenge = 0;

  @override
  Future<bool> schreiben(String key, String value) {
    if (key == KeyValueProfilRepository.profileKey) profilSchreibvorgaenge++;
    return super.schreiben(key, value);
  }
}

/// Start bis zur Auswahl (Level 1 gewonnen).
Future<DreamfallGame> _bisAuswahl(
  WidgetTester tester, {
  ItemBestand? items,
}) async {
  final repo = repoMit([testProfil(name: 'Mira', items: items)]);
  await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
  await frames(tester, 20);
  await tapText(tester, 'Mira');
  await tapText(tester, 'Weiter träumen');
  await frames(tester, 25);
  final g = _game(tester);
  g.mutSterneLevel = 2;
  g.session.status = LevelStatus.won;
  await frames(tester, 15);
  expect(find.text('Ein Geschenk!'), findsOneWidget);
  return g;
}

/// Zufallsquelle mit festem Wurf (für die 50 % des Begleiters, 8.6.3).
class _FesterWurf implements Random {
  _FesterWurf(this.wert);
  final double wert;
  @override
  bool nextBool() => wert < 0.5;
  @override
  double nextDouble() => wert;
  @override
  int nextInt(int max) => (wert * max).floor();
}

void main() {
  late SilentAudio audio;
  late StilleStimme stimme;

  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    Sprache.einstellungen(const Einstellungen());
  });

  tearDown(() {
    Figuren.sounds.rng = Random();
    Sfx.einstellungen(const Einstellungen());
    Sprache.out = StilleStimme();
    Sprache.einstellungen(const Einstellungen());
    Sprache.zuruecksetzen();
    animationenAusOverride = null;
  });

  void ansicht(WidgetTester tester, double physB, double physH, double dpr) {
    tester.view.physicalSize = Size(physB, physH);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
  }

  for (final (name, physB, physH, dpr, sollS) in [
    ('s = 2 (360 × 640 dp)', 720.0, 1280.0, 2.0, 2.0),
    ('s = 3 (400 × 800 dp)', 1200.0, 2400.0, 3.0, 3.0),
  ]) {
    testWidgets('Kacheln: drei Symbol-Kacheln, ≥ 48 dp, ohne Überlappung — $name',
        (tester) async {
      ansicht(tester, physB, physH, dpr);
      final g = await _bisAuswahl(tester);
      final angebot = g.levelEnde!.angebot;
      expect(angebot, hasLength(3));
      final rects = <Rect>[];
      for (var i = 0; i < 3; i++) {
        final karte = find.byKey(ValueKey('ende-karte-$i'));
        expect(karte, findsOneWidget);
        // Symbol-Kachel mit dem Item-Sprite und Name
        expect(
          find.byKey(ValueKey('ende-kachel-${angebot[i].id}')),
          findsOneWidget,
        );
        expect(find.text(angebot[i].anzeigeText), findsOneWidget);
        final r = tester.getRect(karte);
        expect(r.width, greaterThanOrEqualTo(47.9));
        expect(r.height, greaterThanOrEqualTo(47.9));
        expect(r.width / 116, closeTo(sollS, 0.01), reason: 'Bühnen-s');
        rects.add(r);
      }
      for (var a = 0; a < 3; a++) {
        for (var b = a + 1; b < 3; b++) {
          expect(rects[a].overlaps(rects[b]), isFalse, reason: 'Karte $a/$b');
        }
      }
      // Grummel mit seinen Items unten, Vorlese-Knopf ≥ 48 dp
      expect(find.byKey(const ValueKey('ende-grummel')), findsOneWidget);
      final v = tester.getRect(find.byKey(const ValueKey('vorlesen')));
      expect(v.width, greaterThanOrEqualTo(47.9));
      expect(v.height, greaterThanOrEqualTo(47.9));
      for (final r in rects) {
        expect(r.overlaps(v), isFalse, reason: 'Vorlese-Knopf frei');
      }
    });
  }

  testWidgets(
    'Wahl mit Ersatz: Animation, Weiter erst danach, Kette und Sound',
    (tester) async {
      final repo = repoMit([testProfil(name: 'Mira', items: _volleSlots())]);
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = _game(tester);
      g.mutSterneLevel = 2;
      g.session.status = LevelStatus.won;
      await frames(tester, 15);

      final item = g.levelEnde!.angebot[1];
      final alt = _volleSlots().getragen[item.slot]!;
      expect(g.getragen[item.slot], alt);
      stimme.gesagt.clear();
      audio.played.clear();
      final karte0 = tester.getCenter(find.byKey(const ValueKey('ende-karte-0')));
      await tester.tap(find.byKey(const ValueKey('ende-karte-1')));
      await frames(tester, 5);
      // gespeichert wird beim Tipp aufs Geschenk (8.10, R4-01)
      final gleich = gespeicherteProfile(repo).single;
      expect(gleich.geschafft[0], isTrue);
      expect(gleich.getragen[item.slot], item.id);
      expect(gleich.itemLevel[0], item.id);
      expect(find.byKey(const ValueKey('ende-weiter')), findsNothing);
      expect(audio.played, contains(Sound.tap));
      expect(g.getragen[item.slot], item.id, reason: 'Spiel kennt die Wahl');
      expect(
        stimme.gesagt,
        isEmpty,
        reason: 'Stimme und Grummel-Laut erst nach dem Aufsetzen',
      );

      // Ein zweiter Tipp wird ignoriert.
      await tester.tapAt(karte0);
      await frames(tester, 3);
      expect(g.levelEnde!.gewaehlt, item);

      // Aufsetzen (0,9 s): Grummel-Laut; danach die Kette (1,0 s).
      await tester.pump(const Duration(milliseconds: 1100));
      expect(audio.played, contains(grummelItem(item.slot, g.levelGrummelStufe)));
      expect(
        stimme.gesagt,
        [VoiceLine.itemErsetzt, item.slot.sprechId],
        reason: 'erst „liegt im Schatzkästchen“, dann die Slot-Reaktion',
      );
      expect(find.byKey(const ValueKey('ende-weiter')), findsNothing);

      await tester.pump(const Duration(milliseconds: 1500));
      await frames(tester, 3);
      expect(find.byKey(const ValueKey('ende-weiter')), findsOneWidget);
      await tapKey(tester, 'ende-weiter', nach: 25);
      final p = gespeicherteProfile(repo).single;
      expect(p.geschafft[0], isTrue);
      expect(p.getragen[item.slot], item.id);
      expect(p.items, contains(alt), reason: 'nichts geht verloren');
    },
  );

  testWidgets(
    'R4-01: Geschenk tippen, Screen ohne „Weiter“ verlassen: alles gespeichert',
    (tester) async {
      final store = _ZaehlStore(repoMit([testProfil(name: 'Mira')]).store.daten);
      final repo = KeyValueProfilRepository(store);
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = _game(tester);
      g.mutSterneLevel = 3;
      g.session.status = LevelStatus.won;
      await frames(tester, 15);
      final item = g.levelEnde!.angebot[1];
      final vorherSchreiben = store.profilSchreibvorgaenge;

      await tester.tap(find.byKey(const ValueKey('ende-karte-1')));
      await frames(tester, 5);
      // Mitten in der Animation: Zurück → Pause → „Zum Start“.
      expect(find.byKey(const ValueKey('ende-weiter')), findsNothing);
      await tester.binding.handlePopRoute();
      await frames(tester, 15);
      await tapKey(tester, 'pause-zum-start', nach: 25);
      expect(
        store.profilSchreibvorgaenge - vorherSchreiben,
        1,
        reason: 'genau ein Speichervorgang',
      );

      // Wie nach einem App-Neustart: Profil frisch aus dem Speicher lesen.
      final neu = (await InMemoryProfilRepository(
        Map.of(store.daten),
      ).laden()).stand.profile.single;
      expect(neu.geschafft[0], isTrue);
      expect(neu.sterneLevel[0], 3);
      expect(neu.naechstesLevel, 2);
      expect(neu.itemLevel[0], item.id);
      expect(neu.items, [item.id]);
      expect(neu.getragen[item.slot], item.id, reason: 'Item wird getragen');
    },
  );

  testWidgets(
    'R4-01: „Weiter“ nach der Animation speichert nicht zum zweiten Mal',
    (tester) async {
      final store = _ZaehlStore(repoMit([testProfil(name: 'Mira')]).store.daten);
      final repo = KeyValueProfilRepository(store);
      await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen');
      await frames(tester, 25);
      final g = _game(tester);
      g.mutSterneLevel = 2;
      g.session.status = LevelStatus.won;
      await frames(tester, 15);
      final vorherSchreiben = store.profilSchreibvorgaenge;
      await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
      await frames(tester, 5);
      await tester.pump(const Duration(milliseconds: 2800));
      await frames(tester, 3);
      List<Profil> gespeichert() => KeyValueProfilRepository.profileAusText(
        store.daten[KeyValueProfilRepository.profileKey]!,
      );
      final nachTipp = gespeichert().single;
      await tapKey(tester, 'ende-weiter', nach: 25);
      final nachWeiter = gespeichert().single;
      expect(store.profilSchreibvorgaenge - vorherSchreiben, 1);
      expect(nachWeiter.toJson(), nachTipp.toJson(), reason: 'nichts doppelt');
      expect(nachWeiter.mutSterne, nachTipp.mutSterne);
      expect(nachWeiter.items, hasLength(1));
    },
  );

  testWidgets('Wahl ohne Ersatz: nur die Slot-Reaktion, Item getragen', (
    tester,
  ) async {
    final g = await _bisAuswahl(tester);
    final item = g.levelEnde!.angebot[0];
    expect(g.getragen, isEmpty);
    stimme.gesagt.clear();
    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(stimme.gesagt, [item.slot.sprechId]);
    expect(
      audio.played.where((s) => s == grummelItem(item.slot, g.levelGrummelStufe)),
      isNotEmpty,
    );
    // Reaktionstext steht auf der Karte.
    expect(find.text(storyText(item.slot.sprechId)), findsOneWidget);
    expect(find.text(storyText(VoiceLine.itemErsetzt)), findsNothing);
    await tester.pump(const Duration(milliseconds: 1600));
    await frames(tester, 3);
    expect(find.byKey(const ValueKey('ende-weiter')), findsOneWidget);
  });

  for (final (wurf, erklingt) in [(0.1, true), (0.9, false)]) {
    testWidgets(
      'R4-07: Begleiter reagiert auf das Geschenk nur mit 50 % '
      '(Wurf $wurf → ${erklingt ? "Laut" : "still"})',
      (tester) async {
        final g = await _bisAuswahl(tester);
        final item = g.levelEnde!.angebot[0];
        // Der Level-Start hat die Entprellung belegt: neu beginnen.
        Figuren.sounds
          ..zuruecksetzen()
          ..rng = _FesterWurf(wurf);
        audio.played.clear();
        await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
        await frames(tester, 5);
        await tester.pump(const Duration(milliseconds: 1100));
        final begleiterLaute = audio.played
            .where(begleiterGruppe(g.begleiter).contains)
            .toList();
        expect(begleiterLaute.length, erklingt ? 1 : 0);
        // Grummels Slot-Reaktion kommt in jedem Fall.
        expect(
          audio.played,
          contains(grummelItem(item.slot, g.levelGrummelStufe)),
        );
        await tester.pump(const Duration(milliseconds: 1500));
      },
    );
  }

  testWidgets('Die Erzählstimme hat Vorrang: Grummel-Laut wird verworfen', (
    tester,
  ) async {
    final g = await _bisAuswahl(tester);
    final item = g.levelEnde!.angebot[0];
    await tester.tap(find.byKey(const ValueKey('ende-karte-0')));
    await frames(tester, 5);
    audio.played.clear();
    Sfx.stimmeSpricht(true);
    await tester.pump(const Duration(milliseconds: 1100));
    Sfx.stimmeSpricht(false);
    expect(
      audio.played.where((s) => s == grummelItem(item.slot, g.levelGrummelStufe)),
      isEmpty,
    );
    await tester.pump(const Duration(milliseconds: 1500));
  });

  testWidgets('Animationen entfernen: Ergebnis steht sofort, Weiter bleibt', (
    tester,
  ) async {
    animationenAusOverride = true;
    final g = await _bisAuswahl(tester, items: _volleSlots());
    final item = g.levelEnde!.angebot[2];
    await tester.tap(find.byKey(const ValueKey('ende-karte-2')));
    await frames(tester, 3);
    // Kein Flug: Reaktionstext und Ersatz-Zeile stehen sofort da.
    expect(find.text(storyText(item.slot.sprechId)), findsOneWidget);
    expect(find.text(storyText(VoiceLine.itemErsetzt)), findsOneWidget);
    expect(find.byKey(const ValueKey('ende-weiter')), findsNothing);
    await tester.pump(const Duration(milliseconds: 2600));
    await frames(tester, 3);
    expect(find.byKey(const ValueKey('ende-weiter')), findsOneWidget);
  });
}
