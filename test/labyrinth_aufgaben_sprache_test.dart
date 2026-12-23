import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_ende.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/level_wahl.dart';
import 'package:dreamfall/core/profil_repository.dart';
import 'package:dreamfall/core/schaefchen_stand.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show UniqueKey;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart' show nebelAuf, stelle, zugang;
import 'helpers/profile_rig.dart';
import 'helpers/schaefchen.dart';
import 'helpers/sprech_spieler.dart';
import 'helpers/versteck.dart' show insTor;
import 'helpers/versteck_fund.dart';

/// Die Stimme zu Laterne, Schäfchen und Versteck (UX-Spec 11.1, 11.5 bis 11.8).

const _bild = Duration(milliseconds: 16);

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

/// Die drei Zähler, gespeichert im Profil.
(int, int, int) _zaehler(InMemoryProfilRepository repo) {
  final p = gespeicherteProfile(repo).single;
  return (p.laterneHinweise, p.schafHinweise, p.versteckHinweise);
}

/// Treibt eine Regel Bild für Bild.
class _Lauf {
  _Lauf({int laterne = 0, int schaf = 0, int versteck = 0})
    : regel = AufgabenSprachRegel(
        laterneHinweise: laterne,
        schafHinweise: schaf,
        versteckHinweise: versteck,
      );

  final AufgabenSprachRegel regel;
  final List<AufgabenSatz> gesagt = [];
  bool versteckt = true;

  void lauf(
    double ms, {
    bool spricht = false,
    bool stumm = false,
    bool aktiv = true,
    bool tor = false,
  }) {
    for (var t = 0.0; t < ms; t += 10) {
      final s = regel.update(
        10,
        aktiv: aktiv,
        stumm: stumm,
        spricht: spricht,
        torSatzZuerst: tor,
        grummelVersteckt: versteckt,
      );
      if (s != null) gesagt.add(s);
    }
  }
}

void main() {
  setUp(() {
    Sfx.out = SilentAudio();
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });
  tearDown(Sprache.zuruecksetzen);

  group('Regel (rein)', () {
    test('wartet bis 2 s auf eine Stimme, danach entfällt der Satz', () {
      final a = _Lauf()..regel.laterneAn();
      a.lauf(1980, spricht: true);
      expect(a.gesagt, isEmpty);
      a.lauf(10);
      expect(a.gesagt, [AufgabenSatz.laterne]);
      expect(a.regel.laterneGehoert, isTrue);

      final b = _Lauf()..regel.laterneAn();
      b.lauf(2000, spricht: true);
      b.lauf(5000);
      expect(b.gesagt, isEmpty);
      expect(b.regel.laterneGehoert, isFalse);
      b.regel.laterneAn();
      b.lauf(100);
      expect(b.gesagt, isEmpty, reason: 'nur die erste Laterne');
      b.regel
        ..neuerDurchgang()
        ..laterneAn();
      b.lauf(100);
      expect(b.gesagt, [AufgabenSatz.laterne], reason: 'neue Gelegenheit');
    });

    test('ein gehörter Hinweis kommt nach dem Neustart nicht wieder', () {
      final a = _Lauf();
      for (var i = 0; i < 2; i++) {
        a.regel
          ..neuerDurchgang()
          ..laterneAn()
          ..schafWach(untererRaum: i == 0)
          ..schafImBett()
          ..versteckBeginnt();
        a.lauf(3000);
      }
      expect(a.gesagt, [
        AufgabenSatz.laterne,
        AufgabenSatz.schafTor,
        AufgabenSatz.schafBett,
        AufgabenSatz.versteckStart,
      ]);
    });

    test('11.5: Ein Satz am Tor geht vor, die Wartezeit läuft weiter', () {
      final a = _Lauf()..regel.laterneAn();
      a.lauf(1000, tor: true);
      expect(a.gesagt, isEmpty);
      a.lauf(10);
      expect(a.gesagt, [AufgabenSatz.laterne]);
      final b = _Lauf()..regel.laterneAn();
      b.lauf(2000, tor: true);
      b.lauf(1000);
      expect(b.gesagt, isEmpty);
    });

    test('11.5: erst das Bett, 300 ms nach dessen Ende das Versteck', () {
      final a = _Lauf();
      a.regel
        ..schafImBett()
        ..versteckBeginnt();
      a.lauf(10);
      expect(a.gesagt, [AufgabenSatz.schafBett]);
      a.lauf(4500, spricht: true);
      a.lauf(290);
      expect(a.gesagt, hasLength(1));
      a.lauf(10);
      expect(a.gesagt.last, AufgabenSatz.versteckStart);
    });

    test('Bett entfällt nach 2 s, dann auch das Versteck', () {
      final a = _Lauf();
      a.regel
        ..schafImBett()
        ..versteckBeginnt();
      a.lauf(2000, spricht: true);
      a.lauf(3000);
      expect(a.gesagt, isEmpty);
      expect((a.regel.schafGehoert, a.regel.versteckGehoert), (false, false));
    });

    test('nach dem Bett spricht jemand anders: höchstens 2 s Wartezeit', () {
      final a = _Lauf();
      a.regel
        ..schafImBett()
        ..versteckBeginnt();
      a.lauf(4500, spricht: true); // wartet, noch nichts gesagt
      expect(a.gesagt, isEmpty);
      final b = _Lauf();
      b.regel
        ..schafImBett()
        ..versteckBeginnt();
      b.lauf(10);
      b.lauf(4500, spricht: true); // das Bett
      b.lauf(100);
      b.lauf(2500, spricht: true); // jemand anders
      b.lauf(3000);
      expect(b.gesagt, [AufgabenSatz.schafBett]);
    });

    test('Versteck vorbei: Die Ansage kommt nicht mehr', () {
      final a = _Lauf()..regel.versteckBeginnt();
      a.lauf(500, spricht: true);
      a.versteckt = false;
      a.lauf(1000);
      expect(a.gesagt, isEmpty);
      expect(a.regel.versteckGehoert, isFalse);
    });

    test('Gefunden: ab 700 ms, dann bis zu 2 s, in jedem Durchgang', () {
      final a = _Lauf()..regel.grummelGefunden();
      a.lauf(690);
      expect(a.gesagt, isEmpty);
      a.lauf(10);
      expect(a.gesagt, [AufgabenSatz.versteckGefunden]);
      a.regel
        ..neuerDurchgang()
        ..grummelGefunden();
      a.lauf(700 + 1980, spricht: true);
      a.lauf(10);
      expect(a.gesagt, hasLength(2));
      expect(a.regel.versteckGehoert, isFalse, reason: 'zählt nur die Ansage');
      a.regel
        ..neuerDurchgang()
        ..grummelGefunden();
      a.lauf(2750, spricht: true);
      a.lauf(1000);
      expect(a.gesagt, hasLength(2));
    });

    test('stumm: nichts wird gesagt, gezählt oder nachgeholt', () {
      final a = _Lauf();
      a.regel
        ..laterneAn()
        ..schafWach(untererRaum: true)
        ..schafImBett()
        ..versteckBeginnt()
        ..grummelGefunden();
      a.lauf(100, stumm: true);
      a.lauf(3000);
      expect(a.gesagt, isEmpty);
      expect(a.regel.laterneGehoert, isFalse);
      expect(a.regel.schafGehoert, isFalse);
      expect(a.regel.versteckGehoert, isFalse);
    });

    test('Pause: Die Uhr steht. Rätsel: Wartendes ist veraltet', () {
      final a = _Lauf()..regel.laterneAn();
      a.lauf(1500, spricht: true);
      a.lauf(9000, aktiv: false);
      expect(a.gesagt, isEmpty);
      a.lauf(10);
      expect(a.gesagt, [AufgabenSatz.laterne]);
      final b = _Lauf()..regel.laterneAn();
      b.regel.verwerfe();
      b.lauf(100);
      expect(b.gesagt, isEmpty);
    });

    test('Zufall: nie über eine Stimme, nie später als erlaubt', () {
      var gesprochen = 0, entfallen = 0;
      for (var seed = 0; seed < 400; seed++) {
        final z = Random(seed);
        final regel = AufgabenSprachRegel(
          laterneHinweise: 0,
          schafHinweise: 0,
          versteckHinweise: 0,
        );
        // Ereignis → Zeitpunkt, dazu fremde Stimmen.
        final wann = {
          for (final s in [
            AufgabenSatz.laterne,
            AufgabenSatz.schafTor,
            AufgabenSatz.schafBett,
          ])
            s: z.nextInt(600) * 10,
        };
        wann[AufgabenSatz.versteckStart] = z.nextBool()
            ? wann[AufgabenSatz.schafBett]!
            : z.nextInt(600) * 10;
        final fremd = {for (var i = 0; i < 2; i++) z.nextInt(800) * 10};
        var stimmeBis = 0;
        int? bettVon;
        final gesagt = <AufgabenSatz>{};
        for (var t = 0; t < 30000; t += 10) {
          if (t == wann[AufgabenSatz.laterne]) regel.laterneAn();
          if (t == wann[AufgabenSatz.schafTor]) {
            regel.schafWach(untererRaum: true);
          }
          if (t == wann[AufgabenSatz.schafBett]) regel.schafImBett();
          if (t == wann[AufgabenSatz.versteckStart]) regel.versteckBeginnt();
          if (fremd.contains(t) && t >= stimmeBis) stimmeBis = t + 3000;
          final spricht = t < stimmeBis;
          final s = regel.update(
            10,
            aktiv: true,
            stumm: false,
            spricht: spricht,
            torSatzZuerst: false,
            grummelVersteckt: true,
          );
          if (s == null) continue;
          expect(spricht, isFalse, reason: 'Seed $seed');
          expect(gesagt.add(s), isTrue, reason: 'Seed $seed: doppelt');
          final gewartet = t - wann[s]!;
          final hinterBett = s == AufgabenSatz.versteckStart && bettVon != null;
          expect(
            gewartet,
            lessThan(hinterBett ? 2000 + clipMs[s.id]! + 4488 : 2000),
            reason: 'Seed $seed: $s',
          );
          if (s == AufgabenSatz.schafBett) bettVon = t;
          stimmeBis = t + clipMs[s.id]!;
        }
        gesprochen += gesagt.length;
        entfallen += 4 - gesagt.length;
        expect(regel.laterneGehoert, gesagt.contains(AufgabenSatz.laterne));
        expect(
          regel.versteckGehoert,
          gesagt.contains(AufgabenSatz.versteckStart),
        );
      }
      expect(gesprochen, greaterThan(400));
      expect(entfallen, greaterThan(400));
    });
  });

  // ------------------------------------------------------------ im Spiel

  /// Öffnet die App mit Miras Profil in [level] mit Laterne, [schafe]
  /// Schäfchen im unteren Raum und Versteck. Jeder Clip dauert so lange wie
  /// auf dem Gerät.
  Future<(DreamfallGame, InMemoryProfilRepository, SprechSpieler)> starte(
    WidgetTester tester, {
    int level = 7,
    int laterne = 0,
    int schaf = 0,
    int versteck = 0,
    int torHinweise = 3,
    bool stumm = false,
    bool Function(LevelPlan p)? passt,
    int abSeed = 1,
  }) async {
    setView(tester);
    final spieler = SprechSpieler(tester);
    for (var seed = abSeed; seed < abSeed + 60; seed++) {
      final repo = repoMit([
        testProfil(naechstesLevel: level).copyWith(
          hinweiseGesehen: 3,
          torHinweise: torHinweise,
          laterneHinweise: laterne,
          schafHinweise: schaf,
          versteckHinweise: versteck,
        ),
      ], einstellungen: Einstellungen(stumm: stumm));
      Sprache.out = StilleStimme();
      await tester.pumpWidget(
        DreamfallApp(key: UniqueKey(), seed: seed, repository: repo),
      );
      await frames(tester, 20);
      await tapText(tester, 'Mira');
      await tapText(tester, 'Weiter träumen', nach: 25);
      final g = _spiel(tester);
      final p = g.session.plan;
      if (p.laternen.isEmpty || p.versteck == null) continue;
      if (!(passt ?? (p) => freieSchafe(p, 2))(p)) continue;
      Sprache.out = GeraeteStimme(spieler: spieler);
      return (g, repo, spieler);
    }
    throw StateError('kein Seed');
  }

  /// Bilder bis [fertig], der Nebel bleibt unten.
  Future<void> bis(
    WidgetTester tester,
    DreamfallGame g,
    bool Function() fertig, {
    String? was,
  }) async {
    for (var i = 0; i < 3000 && !fertig(); i++) {
      g.session.fog.elapsed = 0;
      await tester.pump(_bild);
    }
    expect(fertig(), isTrue, reason: was);
  }

  Future<void> warte(WidgetTester tester, DreamfallGame g, int ms) async {
    for (var t = 0; t < ms; t += 16) {
      g.session.fog.elapsed = 0;
      await tester.pump(_bild);
    }
  }

  Future<void> zuendeLaterneAn(
    WidgetTester tester,
    DreamfallGame g, [
    int nr = 0,
  ]) async {
    final s = g.session, l = s.laternen[nr];
    final (von, d) = zugang(s, l);
    stelle(s, von);
    s.steer(d);
    await bis(
      tester,
      g,
      () => l.zustand != LaternenZustand.aus,
      was: 'Laterne',
    );
  }

  Future<void> wecke(WidgetTester tester, DreamfallGame g, Cell c) async {
    final s = g.session;
    final schaf = s.herde.staende.singleWhere((x) => x.platz == c);
    stelle(s, gang(s.plan.maze, c).nachbar);
    s.steer(richtung(s.mover.cell, c));
    await bis(
      tester,
      g,
      () => schaf.zustand != SchafZustand.schlaeft,
      was: 'Schäfchen',
    );
  }

  /// Rätsel 1 ist gelöst, das Tor offen.
  Future<void> oeffneTor(WidgetTester tester, DreamfallGame g) async {
    loeseRaetsel1(g.session);
    await bis(tester, g, () => g.session.torOffen, was: 'Tor');
  }

  /// Durchs offene Tor bis auf das Feld darüber.
  Future<void> durchsTor(WidgetTester tester, DreamfallGame g) async {
    final s = g.session;
    stelle(s, s.plan.maze.torUnten!);
    insTor(s);
    await bis(tester, g, () => s.versteck.begonnen, was: 'Versteck');
  }

  Future<void> findeGrummel(WidgetTester tester, DreamfallGame g) async {
    final s = g.session;
    final von = anlauf(s);
    s
      ..steer(richtung(von, davor(s.plan)))
      ..steer(zuGrummel(s.plan));
    await bis(tester, g, () => s.versteck.gefunden, was: 'gefunden');
  }

  /// Durch die Tür, das Level ist geschafft.
  Future<void> durchDieTuer(WidgetTester tester, DreamfallGame g) async {
    final s = g.session, m = s.plan.maze;
    s.solved.addAll(s.plan.crystals);
    final n = m.neighbor(
      m.exit,
      Direction.values.firstWhere((d) => m.isOpen(m.exit, d)),
    );
    stelle(s, n);
    g.mutSterneLevel = 4;
    s.steer(richtung(n, m.exit));
    await bis(tester, g, () => s.status == LevelStatus.won, was: 'Tür');
    await frames(tester, 3);
  }

  /// Vom Geschenk bis zum nächsten Level.
  Future<void> naechstesLevel(WidgetTester tester, DreamfallGame g) async {
    g
      ..waehleItem(g.levelEnde!.angebot.first.id)
      ..endeFertig();
    while (g.levelEnde!.station == EndeStation.veraenderung) {
      g.zwischensequenzWeiter();
    }
    g.nextLevel();
    await frames(tester, 5);
  }

  const ruhe = 7000;

  /// Nie zwei Stimmen zugleich, keine unterbrochen.
  void nieUnterbrochen(SprechSpieler sp) {
    expect(sp.zugleich, isFalse);
    expect(
      sp.clips.where((c) => c.abgebrochen),
      isEmpty,
      reason: '${sp.clips}',
    );
  }

  for (final z in [0, 2, 3]) {
    testWidgets('LA-31: level_laterne nur bei der ersten Laterne, Zähler $z', (
      tester,
    ) async {
      final (g, repo, sp) = await starte(
        tester,
        laterne: z,
        passt: (p) => p.laternen.length > 1,
      );
      await zuendeLaterneAn(tester, g);
      await warte(tester, g, ruhe);
      await zuendeLaterneAn(tester, g, 1);
      await warte(tester, g, ruhe);
      expect(sp.ids, [if (z < 3) 'level_laterne']);
      expect(_zaehler(repo), (z, 0, 0), reason: 'erst am Levelende');
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (min(3, z + 1), 0, 0));
    });

    testWidgets('LA-16: Aufwachen unten und Bett, Zähler $z', (tester) async {
      final (g, repo, sp) = await starte(tester, schaf: z, versteck: 3);
      for (final c in g.session.plan.schaefchen) {
        await wecke(tester, g, c);
        await warte(tester, g, ruhe);
      }
      expect(sp.ids, [if (z < 3) 'level_schaf_tor']);
      await oeffneTor(tester, g);
      await durchsTor(tester, g);
      await warte(tester, g, ruhe);
      expect(sp.ids, [
        if (z < 3) ...['level_schaf_tor', 'level_schaf_bett'],
      ]);
      expect(_zaehler(repo), (0, z, 3));
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (0, min(3, z + 1), 3), reason: 'einmal je Level');
    });

    testWidgets('LA-49: Name, Versteck-Ansage und Gefunden, Zähler $z', (
      tester,
    ) async {
      final (g, repo, sp) = await starte(tester, versteck: z);
      await oeffneTor(tester, g);
      await durchsTor(tester, g);
      await warte(tester, g, ruhe);
      expect(sp.ids, [
        if (z < 3) ...['name_grummel', 'versteck_start'],
      ]);
      if (z < 3) {
        expect(sp.pause('name_grummel', 'versteck_start'), closeTo(150, 16));
      }
      final n = sp.clips.length;
      await findeGrummel(tester, g);
      final t0 = sp.jetzt;
      await warte(tester, g, ruhe);
      expect(sp.ids.skip(n), [
        z < 3 ? 'versteck_gefunden' : 'versteck_gefunden_kurz',
      ]);
      expect(sp.clips.last.von.difference(t0).inMilliseconds, closeTo(700, 20));
      nieUnterbrochen(sp);
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (0, 0, min(3, z + 1)));
    });
  }

  testWidgets('LA-16: Im oberen Raum heißt es „durch die Tür“', (tester) async {
    // Nur wenn unten kein Platz ist, also selten: erst den Seed suchen.
    bool oben(LevelPlan p) =>
        p.versteck != null &&
        p.laternen.isNotEmpty &&
        p.schaefchen.any((c) => !p.imUnterenRaum(c));
    var seed = 1;
    while (!oben(
      waehleLevelPlan(
        ersterSeed: Random(seed).nextInt(1 << 31),
        erzeuge: (s) => LevelPlan.generate(level: 13, seed: s),
      ),
    )) {
      seed++;
    }
    final (g, repo, sp) = await starte(
      tester,
      level: 13,
      versteck: 3,
      passt: oben,
      abSeed: seed,
    );
    final p = g.session.plan;
    await oeffneTor(tester, g);
    await durchsTor(tester, g);
    await wecke(tester, g, p.schaefchen.firstWhere((c) => !p.imUnterenRaum(c)));
    await warte(tester, g, ruhe);
    expect(sp.ids, ['level_schaf_tuer']);
    await durchDieTuer(tester, g);
    expect(_zaehler(repo), (0, 1, 3));
  });

  testWidgets('LA-49: gefunden ohne Ansage zählt nicht', (tester) async {
    final (g, repo, sp) = await starte(tester);
    await oeffneTor(tester, g);
    Sprache.sageLob('lob_1', ohneHilfe: true);
    await durchsTor(tester, g);
    await warte(tester, g, 4500);
    await findeGrummel(tester, g);
    await warte(tester, g, ruhe);
    expect(sp.ids, isNot(contains('versteck_start')));
    expect(sp.ids.last, startsWith('versteck_gefunden'));
    await durchDieTuer(tester, g);
    expect(_zaehler(repo), (0, 0, 0));
  });

  group('Alles kurz nacheinander', () {
    testWidgets('Laterne, Aufwachen, Abgabe, Versteck: Was nach 2 s nicht dran '
        'war, entfällt und zählt nicht', (tester) async {
      final (g, repo, sp) = await starte(tester);
      await oeffneTor(tester, g);
      await zuendeLaterneAn(tester, g);
      await wecke(tester, g, g.session.plan.schaefchen.first);
      await durchsTor(tester, g);
      await warte(tester, g, 12000);
      // Laterne läuft 4,3 s. Aufwachen kam gleich danach, Abgabe und Versteck
      // kurz darauf: Alle drei hätten länger als 2 s gewartet.
      expect(sp.ids, ['level_laterne']);
      nieUnterbrochen(sp);
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (1, 0, 0));
    });

    testWidgets('11.5: Abgabe und Ansage zusammen: Bett → 300 ms → Name → '
        '150 ms → Versteck', (tester) async {
      final (g, repo, sp) = await starte(tester);
      await wecke(tester, g, g.session.plan.schaefchen.first);
      await warte(tester, g, ruhe);
      await oeffneTor(tester, g);
      await durchsTor(tester, g);
      await warte(tester, g, 12000);
      expect(sp.ids, [
        'level_schaf_tor',
        'level_schaf_bett',
        'name_grummel',
        'versteck_start',
      ]);
      expect(sp.pause('level_schaf_bett', 'name_grummel'), closeTo(300, 32));
      nieUnterbrochen(sp);
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (0, 1, 1));
    });

    testWidgets('Rätsel 2 geht auf, bevor die Ansage dran war: zählt nicht', (
      tester,
    ) async {
      final (g, repo, sp) = await starte(tester);
      await wecke(tester, g, g.session.plan.schaefchen.first);
      await warte(tester, g, ruhe);
      await oeffneTor(tester, g);
      await durchsTor(tester, g);
      await warte(tester, g, 1000);
      g.session.onPuzzleReached!(g.session.plan.crystals.last);
      await frames(tester, 5);
      g.puzzleSolved();
      await warte(tester, g, 15000);
      expect(sp.ids, contains('level_schaf_bett'));
      expect(sp.ids, isNot(contains('versteck_start')));
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (0, 1, 0));
    });

    testWidgets('Das Lob wird nie unterbrochen', (tester) async {
      final (g, _, sp) = await starte(tester);
      await oeffneTor(tester, g);
      Sprache.sageLob('lob_1', ohneHilfe: true);
      await zuendeLaterneAn(tester, g);
      await wecke(tester, g, g.session.plan.schaefchen.first);
      await durchsTor(tester, g);
      await warte(tester, g, 15000);
      expect(sp.ids.take(2), ['lob_1', 'lob_ohne_hilfe']);
      nieUnterbrochen(sp);
    });

    testWidgets('11.5: level_tor_auf geht vor, auch wenn es noch aussteht', (
      tester,
    ) async {
      final (g, repo, sp) = await starte(tester, torHinweise: 0);
      loeseRaetsel1(g.session);
      await warte(tester, g, 300);
      await zuendeLaterneAn(tester, g);
      await warte(tester, g, 200);
      expect(sp.ids, isEmpty, reason: 'der Satz am Tor steht noch aus');
      await warte(tester, g, 2000);
      expect(sp.ids, ['level_tor_auf']);
      await wecke(tester, g, g.session.plan.schaefchen.first);
      await warte(tester, g, 10000);
      expect(sp.ids.first, 'level_tor_auf');
      expect(sp.ids, isNot(contains('level_laterne')));
      nieUnterbrochen(sp);
      await durchDieTuer(tester, g);
      expect(_zaehler(repo).$1, 0);
      expect(gespeicherteProfile(repo).single.torHinweise, 1);
    });

    testWidgets('level_tor_zu läuft zu Ende', (tester) async {
      final (g, _, sp) = await starte(tester);
      final s = g.session;
      stelle(s, s.plan.maze.torUnten!);
      insTor(s);
      await warte(tester, g, 100);
      expect(sp.ids, ['level_tor_zu']);
      await zuendeLaterneAn(tester, g);
      await wecke(tester, g, s.plan.schaefchen.first);
      await warte(tester, g, 15000);
      expect(sp.ids, ['level_tor_zu']);
      nieUnterbrochen(sp);
    });

    testWidgets('„Eingeholt“ läuft zu Ende, Wartendes kommt nicht mehr', (
      tester,
    ) async {
      final (g, repo, sp) = await starte(tester);
      Sprache.sageLob('lob_1', ohneHilfe: false);
      await zuendeLaterneAn(tester, g);
      nebelAuf(g.session, g.session.plan.maze.exit.y + 0.0);
      await frames(tester, 700);
      expect(g.session.status, LevelStatus.caught);
      expect(sp.ids, ['lob_1', 'eingeholt_hihi', 'name_grummel', 'eingeholt']);
      // Das Lob bricht die Karte ab, wie bisher.
      expect(sp.clips.skip(1).any((c) => c.abgebrochen), isFalse);

      // Neuer Durchgang: Die Laterne bekommt eine neue Gelegenheit.
      g.restartLevel();
      await warte(tester, g, 3000);
      expect(sp.ids, hasLength(4), reason: 'nichts aus dem alten Durchgang');
      await zuendeLaterneAn(tester, g);
      await warte(tester, g, ruhe);
      expect(sp.ids.last, 'level_laterne');
      expect(_zaehler(repo), (0, 0, 0));
      await durchDieTuer(tester, g);
      expect(_zaehler(repo), (1, 0, 0));
    });
  });

  testWidgets('Stummgeschaltet: kein Satz, kein Zähler steigt', (tester) async {
    final (g, repo, sp) = await starte(tester, stumm: true);
    await zuendeLaterneAn(tester, g);
    await warte(tester, g, 2500);
    await wecke(tester, g, g.session.plan.schaefchen.first);
    await warte(tester, g, 2500);
    await oeffneTor(tester, g);
    await durchsTor(tester, g);
    await warte(tester, g, 2500);
    await findeGrummel(tester, g);
    await warte(tester, g, 2500);
    await durchDieTuer(tester, g);
    g.waehleItem(g.levelEnde!.angebot.first.id);
    await frames(tester, 3);
    expect(sp.ids, isEmpty);
    expect(gespeicherteProfile(repo).single.geschafft[6], isTrue);
    expect(_zaehler(repo), (0, 0, 0));
  });

  for (final (l, s, v) in [(0, 0, 0), (0, 1, 2), (3, 0, 1)]) {
    testWidgets('Vier Level hintereinander, Zähler am Anfang $l, $s, $v', (
      tester,
    ) async {
      var (laterne, schaf, versteck) = (l, s, v);
      final (g, repo, sp) = await starte(
        tester,
        laterne: l,
        schaf: s,
        versteck: v,
        passt: (_) => true,
      );
      for (var n = 0; n < 4; n++) {
        final p = g.session.plan;
        expect(g.level, 7 + n);
        expect(p.laternen, isNotEmpty);
        expect(p.versteck, isNotNull);
        sp.clips.clear();
        await zuendeLaterneAn(tester, g);
        await warte(tester, g, ruhe);
        expect(sp.ids, [if (laterne < 3) 'level_laterne'], reason: 'Level $n');

        sp.clips.clear();
        final c = p.schaefchen.first;
        final unten = p.imUnterenRaum(c);
        if (unten) await wecke(tester, g, c);
        await warte(tester, g, ruhe);
        await oeffneTor(tester, g);
        await durchsTor(tester, g);
        await warte(tester, g, 9000);
        if (!unten) await wecke(tester, g, c);
        await warte(tester, g, ruhe);
        expect(sp.ids, [
          if (schaf < 3 && unten) ...['level_schaf_tor', 'level_schaf_bett'],
          if (versteck < 3) ...['name_grummel', 'versteck_start'],
          if (schaf < 3 && !unten) 'level_schaf_tuer',
        ], reason: 'Level $n');

        sp.clips.clear();
        await findeGrummel(tester, g);
        await warte(tester, g, ruhe);
        expect(sp.ids, [
          versteck < 3 ? 'versteck_gefunden' : 'versteck_gefunden_kurz',
        ], reason: 'Level $n');

        nieUnterbrochen(sp);
        expect(_zaehler(repo), (laterne, schaf, versteck));
        await durchDieTuer(tester, g);
        laterne = min(3, laterne + 1);
        schaf = min(3, schaf + 1);
        versteck = min(3, versteck + 1);
        expect(_zaehler(repo), (laterne, schaf, versteck), reason: 'Level $n');
        await naechstesLevel(tester, g);
      }
    });
  }

  group('LA-67: Kette der Geschafft-Karte', () {
    test('alle Kombinationen, je 300 ms Pause', () {
      for (var r = 1; r <= 4; r++) {
        for (var f = 0; f <= 2; f++) {
          for (var s = 0; s <= 2; s++) {
            for (final hilfe in [false, true]) {
              final stimme = StilleStimme();
              Sprache.out = stimme;
              Sprache.sageGeschafft(
                r + f + s,
                funde: f,
                schaefchen: s,
                hilfeZurueck: hilfe,
              );
              expect(stimme.gesagt, [
                'level_geschafft',
                'sterne_${r + f + s}',
                if (f > 0) 'sterne_gefunden_$f',
                if (s > 0) 'schaefchen_bett_$s',
                if (hilfe) 'hilfe_zurueck',
              ]);
              expect(
                stimme.pausen.single,
                List.filled(stimme.gesagt.length - 1, 300),
              );
            }
          }
        }
      }
    });

    /// Mit 4 + 2 + 2 Sternen auf der Karte.
    Future<(DreamfallGame, SprechSpieler)> aufDerKarte(
      WidgetTester tester,
    ) async {
      final (g, _, sp) = await starte(
        tester,
        laterne: 3,
        schaf: 3,
        versteck: 3,
        passt: (p) => freieSchafe(p, 2) && p.sternchen.length == 2,
      );
      final s = g.session;
      s.plan.sternchen.forEach(s.sammleSternchen);
      for (final c in s.plan.schaefchen) {
        await wecke(tester, g, c);
        await warte(tester, g, 800);
      }
      await durchDieTuer(tester, g);
      g
        ..waehleItem(g.levelEnde!.angebot.first.id)
        ..endeFertig();
      while (g.levelEnde!.station == EndeStation.veraenderung) {
        g.zwischensequenzWeiter();
      }
      Sprache.stopp();
      sp.clips.clear();
      await frames(tester, 40);
      expect(find.text('+8 Mut-Sterne'), findsOneWidget);
      return (g, sp);
    }

    testWidgets('in der App mit 8 Sternen und 2 Schäfchen', (tester) async {
      final (_, sp) = await aufDerKarte(tester);
      await frames(tester, 900);
      expect(sp.ids, [
        'level_geschafft',
        'sterne_8',
        'sterne_gefunden_2',
        'schaefchen_bett_2',
      ]);
      expect(
        sp.pause('sterne_gefunden_2', 'schaefchen_bett_2'),
        closeTo(300, 16),
      );
      nieUnterbrochen(sp);
    });

    testWidgets('ein Tipp auf „Nächste Nacht“ bricht sie ab', (tester) async {
      final (_, sp) = await aufDerKarte(tester);
      expect(sp.ids, ['level_geschafft']);
      await tapText(tester, 'Nächste Nacht');
      await frames(tester, 900);
      expect(sp.clips.single.abgebrochen, isTrue);
    });
  });
}
