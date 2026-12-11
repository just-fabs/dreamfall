// Stufe 3d: Wegweiser kennt das Tor, Sprach-Regeln am Tor (UX-Spec 9.4, 9.5,
// 9.6). Kriterien L3-08, L3-10 (Wegweiser), L3-12, L3-13, L3-14, L3-15.

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/core/wegweiser.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/wegweiser.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Start ohne Profil. Standard: Level 5, Seed 3, Bild 1080 × 2400 (3×).
Future<DreamfallGame> _starte(
  WidgetTester tester, {
  int level = 5,
  int seed = 3,
  Size groesse = const Size(1080, 2400),
  double dpr = 3,
}) async {
  tester.view.physicalSize = groesse;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DreamfallApp(seed: seed, startLevel: level, setup: _kid),
  );
  await frames(tester, 30);
  return _spiel(tester);
}

/// Start mit Profil Mira in Level 5 (Seed 3) und dem Zähler [torHinweise].
Future<(DreamfallGame, InMemoryProfilRepository)> _starteProfil(
  WidgetTester tester, {
  int torHinweise = 0,
}) async {
  setView(tester);
  final repo = repoMit([
    testProfil(
      name: 'Mira',
      naechstesLevel: 5,
    ).copyWith(torHinweise: torHinweise, hinweiseGesehen: 3),
  ]);
  await tester.pumpWidget(DreamfallApp(seed: 3, repository: repo));
  await frames(tester, 20);
  await tapText(tester, 'Mira');
  await tapText(tester, 'Weiter träumen');
  await frames(tester, 30);
  return (_spiel(tester), repo);
}

void _stelle(DreamfallGame g, Cell c) {
  g.session.mover
    ..cell = c
    ..moving = null;
}

/// Löst Rätsel 1 wie das Spiel (Tor beginnt zu öffnen, t = 0).
void _loese(DreamfallGame g) {
  g.session.activePuzzle = g.session.plan.crystals.first;
  g.session.solvePuzzle();
}

int _zaehle(StilleStimme s, String id) => s.gesagt.where((x) => x == id).length;

// ---------------------------------------------------------------- Ansicht

/// Ansicht ohne Flame: freier Bereich 180 × 320 ab (0, 30), Figur in der
/// Mitte, Ziel weit oben (außerhalb) oder in der Mitte (im Bild).
class _Rig {
  _Rig({this.ruhig = false});

  final bool ruhig;
  final a = WegweiserAnsicht();
  final frei = const Rect.fromLTWH(0, 30, 180, 320);

  void schritt(
    WegweiserZiel ziel, {
    bool aussen = true,
    double dt = 16,
    WegweiserSofort? sofort,
    bool torBlitz = false,
  }) {
    const figur = Offset(90, 190);
    final m = aussen ? const Offset(90, -300) : const Offset(90, 120);
    a.update(
      dt,
      aktiv: true,
      ruhig: ruhig,
      ziel: ziel,
      zielKachel: Rect.fromCenter(center: m, width: 16, height: 16),
      frei: frei,
      figur: figur,
      zielMitte: m,
      sofort: sofort,
      torBlitz: torBlitz,
    );
  }
}

const _zelle = Cell(1, 1);
const _tor = WegweiserZiel.tor(_zelle, offen: false);
const _torAuf = WegweiserZiel.tor(_zelle, offen: true);
const _k1 = WegweiserZiel.kristall(_zelle, 1);

// Farben des Wegweisers (Spec 9.4).
const _tinte = Color(0xff2b1c12);
const _gold = Color(0xffffd25e);
const _pergament = Color(0xfff7e9c6);
const _weiss = Color(0xffffffff);

void main() {
  late SilentAudio audio;
  late StilleStimme stimme;
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    animationenAusOverride = null;
  });
  tearDown(() {
    animationenAusOverride = null;
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });

  group('L3-15 (Darstellung): Symbol Tor 7 × 7 im Wegweiser', () {
    test('Raster zu und offen laut Spec 9.5', () {
      expect(wegweiserTor, [
        'ooooooo',
        'oyoyoyo',
        'oyoyoyo',
        'ooooooo',
        'oyoyoyo',
        'oyoyoyo',
        'ooooooo',
      ]);
      expect(wegweiserTorOffen.length, 7);
      expect(wegweiserTorOffen.first, 'ooooooo');
      expect(wegweiserTorOffen.last, 'ooooooo');
      for (var z = 1; z <= 5; z++) {
        expect(wegweiserTorOffen[z], 'o.....o', reason: 'Zeile ${z + 1}');
      }
    });

    test('Pixel im Schild: mittig (4, 4), Gold nur im geschlossenen Tor', () {
      final zu = wegweiserPixel(
        art: WegweiserArt.tor,
        richtung: Himmelsrichtung.nord,
      );
      final auf = wegweiserPixel(
        art: WegweiserArt.tor,
        richtung: Himmelsrichtung.nord,
        torOffen: true,
      );
      // Schild 15 × 15, Symbol 7 × 7 → obere linke Ecke bei (4, 4).
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < 7; x++) {
          final z = wegweiserTor[y][x];
          expect(
            zu[(4 + x, 4 + y)],
            z == 'o' ? _tinte : _gold,
            reason: 'zu ($x, $y)',
          );
          final o = wegweiserTorOffen[y][x];
          expect(
            auf[(4 + x, 4 + y)],
            o == 'o' ? _tinte : _pergament,
            reason: 'offen ($x, $y)',
          );
        }
      }
      // Beide haben denselben Rahmen aus Tinte.
      expect(zu[(4, 4)], _tinte);
      expect(auf[(10, 10)], _tinte);
    });

    test('Blitz: Schild weiß, auch hinter dem offenen Tor', () {
      final b = wegweiserPixel(
        art: WegweiserArt.tor,
        richtung: Himmelsrichtung.nord,
        blitz: true,
        torOffen: true,
      );
      expect(b[(5, 5)], _weiss);
      expect(b[(4, 4)], _tinte);
    });
  });

  group('L3-08, L3-10: Sofort einschalten (Ansicht)', () {
    test('ohne Ausnahme erst nach 1000 ms ganz außerhalb', () {
      final r = _Rig();
      for (var t = 0; t < 900; t += 16) {
        r.schritt(_tor);
      }
      expect(r.a.stufe, 0);
      for (var t = 0; t < 200; t += 16) {
        r.schritt(_tor);
      }
      expect(r.a.an, isTrue);
    });

    test('Tor öffnet außerhalb: sofort an, Blende 50 % → 100 %', () {
      final r = _Rig();
      r.schritt(_tor, sofort: WegweiserSofort.torOeffnet);
      expect(r.a.an, isTrue);
      expect(r.a.stufe, 1, reason: 'erster Blendenschritt im selben Bild');
      for (var t = 0; t < 112; t += 16) {
        r.schritt(_tor);
      }
      expect(r.a.stufe, 2);
      expect(r.a.ziel!.art, WegweiserArt.tor);
    });

    test('Ausnahme gilt nur außerhalb: im Bild bleibt er aus', () {
      final r = _Rig();
      r.schritt(_tor, aussen: false, sofort: WegweiserSofort.torOeffnet);
      r.schritt(_k1, aussen: false, sofort: WegweiserSofort.stupser);
      expect(r.a.an, isFalse);
      expect(r.a.stufe, 0);
    });

    test('Stupser: sofort an, Pfeil stupst genau zweimal', () {
      final r = _Rig();
      r.schritt(_k1, sofort: WegweiserSofort.stupser);
      expect(r.a.an, isTrue);
      final folge = <int>[r.a.pfeilVersatz];
      while (r.a.stupstZweimal) {
        r.schritt(_k1, dt: 10);
        folge.add(r.a.pfeilVersatz);
      }
      var stuepse = 0;
      for (var i = 0; i < folge.length; i++) {
        if (folge[i] == 1 && (i == 0 || folge[i - 1] == 0)) stuepse++;
      }
      expect(stuepse, 2, reason: '$folge');
      // Danach beginnt der ruhige Takt (500 ms) von vorn: Pfeil zuerst aus.
      expect(r.a.pfeilVersatz, 0);
      for (var t = 0; t < 40; t++) {
        r.schritt(_k1, dt: 10);
      }
      expect(r.a.pfeilVersatz, 0);
      for (var t = 0; t < 20; t++) {
        r.schritt(_k1, dt: 10);
      }
      expect(r.a.pfeilVersatz, 1);
    });

    test('Stupser bei „Animationen entfernen“: an, aber ohne Stupsen', () {
      final r = _Rig(ruhig: true);
      r.schritt(_k1, sofort: WegweiserSofort.stupser);
      expect(r.a.an, isTrue);
      for (var t = 0; t < 700; t += 16) {
        r.schritt(_k1);
        expect(r.a.pfeilVersatz, 0);
      }
    });

    test('Blitz bei 750 ms genau 1 Bild; Öffnen selbst blitzt nicht', () {
      final r = _Rig();
      r.schritt(_tor, sofort: WegweiserSofort.torOeffnet);
      expect(r.a.blitz, isFalse);
      r.schritt(_tor, torBlitz: true);
      expect(r.a.blitz, isTrue);
      r.schritt(_tor);
      expect(r.a.blitz, isFalse);
      // Das Symbol wechselt auf „offen“, ohne dass das Schild blitzt.
      r.schritt(_torAuf);
      expect(r.a.blitz, isFalse);
      expect(r.a.ziel!.torOffen, isTrue);
      // Zielwechsel blitzt weiter (9.4).
      r.schritt(_k1);
      expect(r.a.blitz, isTrue);
    });

    test('„Animationen entfernen“: kein Zwischenblitz bei 750 ms', () {
      final r = _Rig(ruhig: true);
      r.schritt(_tor, sofort: WegweiserSofort.torOeffnet);
      r.schritt(_tor, torBlitz: true);
      expect(r.a.blitz, isFalse);
    });
  });

  group('L3-12, L3-13: Sprach-Regel (rein)', () {
    String? lauf(
      TorSprachRegel r, {
      required double ms,
      bool spricht = false,
      bool stumm = false,
      bool tor = false,
      bool auf = true,
      double dt = 16,
    }) {
      String? erste;
      for (var t = 0.0; t < ms; t += dt) {
        final id = r.update(
          dt,
          aktiv: true,
          stumm: stumm,
          spricht: spricht,
          torOeffnet: tor,
          aufErlaubt: auf,
        );
        erste ??= id;
      }
      return erste;
    }

    test('zu: erster Stupser spricht sofort, wenn keine Stimme läuft', () {
      final r = TorSprachRegel()..stupser(erster: true);
      expect(lauf(r, ms: 32), VoiceLine.levelTorZu);
    });

    test('zu: zweiter Stupser und weiterer „erster“ bleiben stumm', () {
      final r = TorSprachRegel()..stupser(erster: true);
      expect(lauf(r, ms: 32), VoiceLine.levelTorZu);
      r.stupser(erster: false);
      expect(lauf(r, ms: 500), isNull);
      r.stupser(erster: true); // höchstens einmal je Durchgang
      expect(lauf(r, ms: 500), isNull);
    });

    test('zu: ohne erster-Flag nie', () {
      final r = TorSprachRegel()..stupser(erster: false);
      expect(lauf(r, ms: 3000), isNull);
    });

    test('zu: wartet höchstens 2 s auf eine laufende Stimme', () {
      final r = TorSprachRegel()..stupser(erster: true);
      expect(lauf(r, ms: 1500, spricht: true), isNull);
      expect(r.zuWartet, isTrue);
      expect(lauf(r, ms: 32), VoiceLine.levelTorZu);
    });

    test('zu: entfällt, wenn die Stimme länger als 2 s läuft', () {
      final r = TorSprachRegel()..stupser(erster: true);
      expect(lauf(r, ms: 2100, spricht: true), isNull);
      expect(r.zuWartet, isFalse);
      expect(lauf(r, ms: 1000), isNull);
    });

    test('zu: stumm spricht nicht und merkt sich nichts', () {
      final r = TorSprachRegel()..stupser(erster: true);
      expect(lauf(r, ms: 100, stumm: true), isNull);
      expect(lauf(r, ms: 100), isNull);
    });

    test('auf: frühestens bei 1400 ms', () {
      final r = TorSprachRegel();
      expect(lauf(r, ms: 1380, tor: true), isNull);
      expect(lauf(r, ms: 48, tor: true), VoiceLine.levelTorAuf);
    });

    test('auf: nach der Lob-Kette plus 300 ms', () {
      final r = TorSprachRegel();
      expect(lauf(r, ms: 2000, tor: true, spricht: true), isNull);
      expect(lauf(r, ms: 280, tor: true), isNull);
      expect(lauf(r, ms: 48, tor: true), VoiceLine.levelTorAuf);
    });

    test('auf: nur einmal, nur wenn erlaubt, nie bei Stumm', () {
      final r = TorSprachRegel();
      expect(lauf(r, ms: 1500, tor: true), VoiceLine.levelTorAuf);
      expect(r.aufGesprochen, isTrue);
      expect(lauf(r, ms: 3000, tor: true), isNull);
      expect(lauf(TorSprachRegel(), ms: 3000, tor: true, auf: false), isNull);
      expect(lauf(TorSprachRegel(), ms: 3000, tor: true, stumm: true), isNull);
      expect(lauf(TorSprachRegel(), ms: 3000, tor: false), isNull);
    });

    test('auf unterbricht nie: spricht eine Stimme, kommt er nicht', () {
      final r = TorSprachRegel();
      expect(lauf(r, ms: 10000, tor: true, spricht: true), isNull);
    });

    test('Pause: die Uhr steht', () {
      final r = TorSprachRegel();
      for (var t = 0; t < 2000; t += 16) {
        final id = r.update(
          16,
          aktiv: false,
          stumm: false,
          spricht: false,
          torOeffnet: true,
          aufErlaubt: true,
        );
        expect(id, isNull);
      }
      expect(lauf(r, ms: 1380, tor: true), isNull);
    });
  });

  group('L3-08: Tor öffnet außerhalb des Bildes (im Spiel)', () {
    testWidgets(
      'Wegweiser sofort mit Tor-Symbol, Blitz bei 750, „offen“ bei 1400; '
      'Faden zum Wegweiser; Kamera ruht',
      (tester) async {
        // Level 14 (Seed 3) auf 720 × 1280: Steht die Figur am Kristall 1,
        // liegt die Tor-Kachel oberhalb des freien Bereichs.
        final g = await _starte(
          tester,
          level: 14,
          groesse: const Size(720, 1280),
          dpr: 2,
        );
        final plan = g.session.plan;
        _stelle(g, plan.crystals.first);
        g.session.started = true;
        await frames(tester, 80);
        expect(g.wegweiser.stufe, 0, reason: 'Kristall 1 im Bild');
        final kamera = g.camera.viewfinder.position.clone();

        _loese(g);
        await frames(tester, 2);
        // Ohne die 1000 ms: schon nach zwei Bildern an, mit dem Tor.
        expect(g.wegweiser.an, isTrue);
        expect(g.wegweiser.stufe, greaterThan(0));
        expect(g.wegweiser.ziel!.art, WegweiserArt.tor);
        expect(g.wegweiser.ziel!.torOffen, isFalse);

        final blitze = <double>[];
        double? offenAb;
        var faden = false;
        for (var i = 0; i < 110; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final ms = g.session.torOeffnenMs!;
          if (g.wegweiser.blitz) blitze.add(ms);
          if (g.wegweiser.ziel!.torOffen) offenAb ??= ms;
          if (ms > 400 && ms < 500 && !faden) {
            // Der Lichtfaden endet an der Stelle des Wegweisers.
            faden = true;
            final f = g.world.children.whereType<TorFadenComponent>().single;
            final ende = f.linie()!.$2;
            final z = g.camera.viewfinder.zoom;
            final pos = g.camera.viewfinder.position;
            final soll = Offset(
              g.wegweiser.ort.dx + 7.5 + pos.x - g.size.x / (2 * z),
              g.wegweiser.ort.dy + 7.5 + pos.y - g.size.y / (2 * z),
            );
            expect((ende - soll).distance, lessThan(1.0));
          }
        }
        expect(faden, isTrue);
        expect(blitze.length, 1, reason: '$blitze');
        expect(blitze.single, inInclusiveRange(750, 770));
        expect(offenAb, inInclusiveRange(1400, 1420));
        expect(g.session.torOffen, isTrue);
        expect(g.wegweiser.ziel!.torOffen, isTrue);
        expect(g.wegweiser.ziel!.art, WegweiserArt.tor);
        expect(g.wegweiser.stufe, 2);
        expect(
          g.camera.viewfinder.position,
          kamera,
          reason: 'Die Kamera bewegt sich nicht (9.10, Punkt 3)',
        );
      },
    );

    testWidgets('Symbol im Bild: zu bis 1400 ms, dann offen (Pixel)', (
      tester,
    ) async {
      final g = await _starte(
        tester,
        level: 14,
        groesse: const Size(720, 1280),
        dpr: 2,
      );
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      await frames(tester, 80);
      _loese(g);
      await frames(tester, 40); // 640 ms
      var p = g.wegweiser.pixel()!;
      final o = g.wegweiser.ort;
      final ox = o.dx.round() + 4 + 1, oy = o.dy.round() + 4 + 1;
      expect(p[(ox, oy)], _gold, reason: 'Tor zu: Gold im Gatter');
      await frames(tester, 70); // > 1400 ms
      p = g.wegweiser.pixel()!;
      expect(p[(ox, oy)], _pergament, reason: 'Tor offen: nur der Rahmen');
    });
  });

  group('L3-10: Stupser am geschlossenen Tor, Kristall 1 nicht im Bild', () {
    Future<void> frei(WidgetTester tester, DreamfallGame g, int n) async {
      for (var i = 0; i < n; i++) {
        // Ein Gerät mit großem unteren Rand: Kristall 1 (unter der Figur)
        // liegt außerhalb des freien Bereichs.
        g.sicherheitsRand = const EdgeInsets.only(bottom: 220);
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('Wegweiser sofort, Pfeil stupst zweimal', (tester) async {
      final g = await _starte(tester);
      final plan = g.session.plan;
      _stelle(g, plan.torUnten);
      g.session.started = true;
      await frei(tester, g, 40); // 640 ms, kein Stupser (b) vor 800 ms
      expect(g.session.stupserAnzahl, 0);
      expect(g.wegweiser.stufe, 0, reason: 'ohne Stupser erst nach 1000 ms');

      g.steer(Direction.up);
      await frei(tester, g, 2);
      expect(g.session.stupserAnzahl, 1);
      expect(g.wegweiser.an, isTrue);
      expect(g.wegweiser.stufe, greaterThan(0));
      expect(g.wegweiser.ziel!.art, WegweiserArt.kristall);
      expect(g.wegweiser.ziel!.kristallNr, 1);

      // Pfeil: zwei Stupser in den ersten 600 ms.
      var stuepse = g.wegweiser.pfeilVersatz == 1 ? 1 : 0;
      var vorher = g.wegweiser.pfeilVersatz;
      for (var i = 0; i < 60 && g.wegweiser.stupstZweimal; i++) {
        await frei(tester, g, 1);
        final v = g.wegweiser.pfeilVersatz;
        if (g.wegweiser.stupstZweimal && v == 1 && vorher == 0) stuepse++;
        vorher = v;
      }
      expect(stuepse, 2);
      expect(g.wegweiser.stupstZweimal, isFalse);
    });

    testWidgets('Stupser mit Kristall 1 im Bild: Wegweiser bleibt aus', (
      tester,
    ) async {
      final g = await _starte(tester);
      _stelle(g, g.session.plan.torUnten);
      g.session.started = true;
      await frames(tester, 40);
      g.steer(Direction.up);
      await frames(tester, 4);
      expect(g.session.stupserAnzahl, 1);
      expect(g.wegweiser.stufe, 0);
    });
  });

  group('L3-12: level_tor_zu im Spiel', () {
    for (final level in [1, 5, 12, 16]) {
      testWidgets('Level $level: erster Stupser spricht, zweiter nicht', (
        tester,
      ) async {
        final g = await _starte(tester, level: level);
        _stelle(g, g.session.plan.torUnten);
        g.session.started = true;
        await frames(tester, 20);
        g.steer(Direction.up);
        await frames(tester, 4);
        expect(_zaehle(stimme, VoiceLine.levelTorZu), 1);
        expect(g.session.stupserAnzahl, 1);

        // Zweiter Stupser (a) per Wisch; die Stehzeit (b) feuert danach nicht
        // noch einmal (RG-03). Beide ohne Sprache.
        await frames(tester, 20);
        g.steer(Direction.up);
        await frames(tester, 4);
        expect(g.session.stupserAnzahl, 2);
        await frames(tester, 80);
        expect(g.session.stupserAnzahl, 2);
        expect(_zaehle(stimme, VoiceLine.levelTorZu), 1);
        expect(stimme.gesagt.any((x) => x == VoiceLine.levelTorAuf), isFalse);
      });
    }

    testWidgets('spricht gerade eine Stimme: wartet, spricht danach nicht '
        'dazwischen', (tester) async {
      final g = await _starte(tester);
      _stelle(g, g.session.plan.torUnten);
      g.session.started = true;
      await frames(tester, 20);
      stimme.spricht = true;
      g.steer(Direction.up);
      await frames(tester, 60); // ~ 1 s
      expect(_zaehle(stimme, VoiceLine.levelTorZu), 0);
      stimme.spricht = false;
      await frames(tester, 4);
      expect(_zaehle(stimme, VoiceLine.levelTorZu), 1);
    });

    testWidgets('Stimme länger als 2 s: der Satz entfällt', (tester) async {
      final g = await _starte(tester);
      _stelle(g, g.session.plan.torUnten);
      g.session.started = true;
      await frames(tester, 20);
      stimme.spricht = true;
      g.steer(Direction.up);
      await frames(tester, 140); // ~ 2,2 s
      stimme.spricht = false;
      await frames(tester, 60);
      expect(_zaehle(stimme, VoiceLine.levelTorZu), 0);
    });

    testWidgets('neuer Durchgang (Neustart): erster Stupser spricht wieder', (
      tester,
    ) async {
      final g = await _starte(tester);
      _stelle(g, g.session.plan.torUnten);
      g.session.started = true;
      await frames(tester, 20);
      g.steer(Direction.up);
      await frames(tester, 4);
      expect(_zaehle(stimme, VoiceLine.levelTorZu), 1);
      g.restartLevel();
      await frames(tester, 10);
      _stelle(g, g.session.plan.torUnten);
      g.session.started = true;
      await frames(tester, 20);
      g.steer(Direction.up);
      await frames(tester, 4);
      expect(_zaehle(stimme, VoiceLine.levelTorZu), 2);
    });

    testWidgets('Ton aus: nichts', (tester) async {
      Sprache.einstellungen(const Einstellungen(stumm: true));
      final g = await _starte(tester);
      _stelle(g, g.session.plan.torUnten);
      g.session.started = true;
      await frames(tester, 20);
      g.steer(Direction.up);
      await frames(tester, 20);
      expect(stimme.gesagt, isEmpty);
    });
  });

  group('L3-13: level_tor_auf im Spiel', () {
    testWidgets('nicht vor 1400 ms, dann einmal', (tester) async {
      final g = await _starte(tester);
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      await frames(tester, 20);
      _loese(g);
      await frames(tester, 80); // 1280 ms
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
      await frames(tester, 12); // 1472 ms
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 1);
      await frames(tester, 200);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 1);
    });

    testWidgets('nach der Lob-Kette plus 300 ms', (tester) async {
      final g = await _starte(tester);
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      await frames(tester, 20);
      stimme.spricht = true; // Lob-Kette läuft
      _loese(g);
      await frames(tester, 140); // 2,2 s
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
      stimme.spricht = false;
      await frames(tester, 17); // 272 ms
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
      await frames(tester, 4);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 1);
    });

    testWidgets(
      'RG-06: Figur schon im oberen Raum: Satz entfällt, kein Zählen',
      (tester) async {
        final (g, repo) = await _starteProfil(tester);
        final plan = g.session.plan;
        _stelle(g, plan.crystals.first);
        g.session.started = true;
        await frames(tester, 20);
        stimme.spricht = true; // Lob-Kette läuft, der Satz wartet
        _loese(g);
        await frames(tester, 30);
        // Das Tor ist noch nicht offen; Figur wird oben abgestellt, wie nach
        // dem Durchlaufen (offen ab 1400 ms).
        await frames(tester, 70);
        expect(g.session.torOffen, isTrue);
        _stelle(g, plan.torOben);
        await frames(tester, 4);
        stimme.spricht = false;
        await frames(tester, 200);
        expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
        g.session.status = LevelStatus.won;
        await frames(tester, 4);
        expect(
          gespeicherteProfile(repo).single.torHinweise,
          0,
          reason: 'Der Satz lief nicht: kein Zählen',
        );
      },
    );

    testWidgets(
      'RH-04: Figur war oben, Neustart, Figur unten: der Satz kommt wieder',
      (tester) async {
        final g = await _starte(tester);
        final plan = g.session.plan;
        _stelle(g, plan.crystals.first);
        g.session.started = true;
        await frames(tester, 20);
        stimme.spricht = true; // Lob-Kette läuft, der Satz wartet
        _loese(g);
        await frames(tester, 100); // Tor offen (1400 ms)
        _stelle(g, plan.torOben); // Figur oben: der Satz entfällt
        await frames(tester, 4);
        stimme.spricht = false;
        await frames(tester, 200);
        expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
        g.restartLevel();
        await frames(tester, 10);
        final neu = g.session.plan;
        _stelle(g, neu.crystals.first);
        g.session.started = true;
        await frames(tester, 20);
        _loese(g);
        await frames(tester, 200); // Figur bleibt unten
        expect(
          _zaehle(stimme, VoiceLine.levelTorAuf),
          1,
          reason: 'das Merkmal „Satz entfällt“ gilt nur für einen Durchgang',
        );
      },
    );

    testWidgets('RH-04: Figur auf dem Feld vor dem Tor: der Satz kommt', (
      tester,
    ) async {
      final g = await _starte(tester);
      final plan = g.session.plan;
      _stelle(g, plan.crystals.first);
      g.session.started = true;
      await frames(tester, 20);
      _loese(g);
      _stelle(g, plan.torUnten); // letzte Zelle des unteren Raums
      await frames(tester, 200);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 1);
    });

    testWidgets('Profil mit torHinweise 3: nie', (tester) async {
      final (g, repo) = await _starteProfil(tester, torHinweise: 3);
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      _loese(g);
      await frames(tester, 200);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
      g.session.status = LevelStatus.won;
      await frames(tester, 4);
      expect(
        gespeicherteProfile(repo).single.torHinweise,
        3,
        reason: 'Der Satz lief nicht: kein Zählen',
      );
    });

    testWidgets('Zähler: +1 am Levelende, nicht nach „eingeholt“', (
      tester,
    ) async {
      final (g, repo) = await _starteProfil(tester);
      expect(gespeicherteProfile(repo).single.torHinweise, 0);
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      _loese(g);
      await frames(tester, 120);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 1);
      expect(gespeicherteProfile(repo).single.torHinweise, 0, reason: 'läuft');

      // Eingeholt: Das Level ist nicht zu Ende, der Zähler bleibt.
      g.session.status = LevelStatus.caught;
      await frames(tester, 4);
      expect(gespeicherteProfile(repo).single.torHinweise, 0);

      // Neustart: der Satz wird im selben Level nicht noch einmal gesprochen.
      g.restartLevel();
      await frames(tester, 10);
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      _loese(g);
      await frames(tester, 120);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 1);
      expect(gespeicherteProfile(repo).single.torHinweise, 0);

      g.session.status = LevelStatus.won;
      await frames(tester, 4);
      expect(gespeicherteProfile(repo).single.torHinweise, 1);
    });

    testWidgets('Level ohne gesprochenen Satz zählt nicht', (tester) async {
      final (g, repo) = await _starteProfil(tester);
      _stelle(g, g.session.plan.crystals.first);
      g.session.started = true;
      _loese(g);
      await frames(tester, 30); // 480 ms: noch nicht gesprochen
      g.session.status = LevelStatus.won;
      await frames(tester, 4);
      expect(_zaehle(stimme, VoiceLine.levelTorAuf), 0);
      expect(gespeicherteProfile(repo).single.torHinweise, 0);
    });

    testWidgets('vierter Level ohne level_tor_auf; Zähler 1, 2, 3, 3', (
      tester,
    ) async {
      final (g, repo) = await _starteProfil(tester);
      final gesprochen = <int>[];
      final zaehler = <int>[];
      for (var i = 0; i < 4; i++) {
        stimme.gesagt.clear();
        _stelle(g, g.session.plan.crystals.first);
        g.session.started = true;
        _loese(g);
        await frames(tester, 130);
        gesprochen.add(_zaehle(stimme, VoiceLine.levelTorAuf));
        g.session.status = LevelStatus.won;
        await frames(tester, 4);
        zaehler.add(gespeicherteProfile(repo).single.torHinweise);
        g.nextLevel();
        await frames(tester, 20);
      }
      expect(gesprochen, [1, 1, 1, 0]);
      expect(zaehler, [1, 2, 3, 3]);
    });
  });

  group('L3-14: level_tuer unverändert', () {
    test('Regel: Level 1–3, Zähler < 3, Zeile level_tuer', () {
      bool ok(int level, [int gesehen = 0]) => levelHinweisErlaubt(
        LevelHinweis.tuer,
        level: level,
        hinweiseGesehen: gesehen,
      );
      expect(ok(1), isTrue);
      expect(ok(3), isTrue);
      expect(ok(4), isFalse);
      expect(ok(2, 3), isFalse);
      expect(levelHinweisId(LevelHinweis.tuer), VoiceLine.levelTuer);
    });

    testWidgets('Level 3: nach Rätsel 2 (Tür offen) kommt level_tuer, '
        'unabhängig vom Tor-Zähler', (tester) async {
      final g = await _starte(tester, level: 3);
      final plan = g.session.plan;
      g.session.started = true;
      await frames(tester, 20);
      _stelle(g, plan.crystals.first);
      _loese(g);
      await frames(tester, 100);
      expect(_zaehle(stimme, VoiceLine.levelTuer), 0);
      g.session.solved.addAll(plan.crystals);
      await frames(tester, 100);
      expect(_zaehle(stimme, VoiceLine.levelTuer), 1);
      expect(
        stimme.gesagt.where((x) => x == VoiceLine.levelTorAuf).length,
        1,
        reason: 'der Tor-Satz kam davor',
      );
    });

    testWidgets('Level 4: kein level_tuer', (tester) async {
      final g = await _starte(tester, level: 4);
      g.session.started = true;
      await frames(tester, 20);
      g.session.solved.addAll(g.session.plan.crystals);
      await frames(tester, 100);
      expect(_zaehle(stimme, VoiceLine.levelTuer), 0);
    });
  });
}
