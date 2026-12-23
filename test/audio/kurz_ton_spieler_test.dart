import 'dart:async';

import 'package:dreamfall/audio/kurz_ton_spieler.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:flutter_test/flutter_test.dart';

class _AttrappePool implements KurzTonPool {
  _AttrappePool(this.sound);
  final Sound sound;
  final List<double> starts = [];
  bool freigegeben = false;
  Object? fehler;

  @override
  Future<void> starte(double lautstaerke) async {
    if (fehler != null) throw fehler!;
    starts.add(lautstaerke);
  }

  @override
  Future<void> freigeben() async => freigegeben = true;
}

void main() {
  late Map<Sound, int> gebaut;
  late Map<Sound, _AttrappePool> pools;
  late List<(Sound, double)> ersatz;
  late Set<Sound> baufehler;
  late KurzTonSpieler spieler;

  setUp(() {
    gebaut = {};
    pools = {};
    ersatz = [];
    baufehler = {};
    spieler = KurzTonSpieler(
      bauen: (s) async {
        gebaut[s] = (gebaut[s] ?? 0) + 1;
        if (baufehler.contains(s)) throw StateError('kein Pool');
        return pools[s] = _AttrappePool(s);
      },
      ersatz: (s, v) => ersatz.add((s, v)),
    );
  });

  test(
    'Pool wird je Ton genau einmal angelegt, auch bei mehrfachem vorbereiten',
    () async {
      await spieler.vorbereiten();
      await spieler.vorbereiten();
      await Future.wait([spieler.vorbereiten(), spieler.vorbereiten()]);
      expect(gebaut.keys.toSet(), KurzTonSpieler.alleToene.toSet());
      expect(gebaut.values.every((n) => n == 1), isTrue);
      expect(spieler.anzahlPools, KurzTonSpieler.alleToene.length);
    },
  );

  test('alle fünf Noten und der Tipp-Ton haben einen Pool', () {
    for (final s in [
      Sound.tap,
      Sound.note0,
      Sound.note1,
      Sound.note2,
      Sound.note3,
      Sound.note4,
    ]) {
      expect(KurzTonSpieler.poolToene, contains(s));
    }
  });

  test(
    '10 schnelle Aufrufe (auch derselbe Ton) → 10 Starts, kein Ersatz',
    () async {
      await spieler.vorbereiten();
      const folge = [
        Sound.note0,
        Sound.note0,
        Sound.note2,
        Sound.note2,
        Sound.note2,
        Sound.note4,
        Sound.note1,
        Sound.note1,
        Sound.note3,
        Sound.note0,
      ];
      for (final s in folge) {
        spieler.spiele(s, 0.8);
      }
      await Future<void>.delayed(Duration.zero);
      expect(pools[Sound.note0]!.starts.length, 3);
      expect(pools[Sound.note1]!.starts.length, 2);
      expect(pools[Sound.note2]!.starts.length, 3);
      expect(pools[Sound.note3]!.starts.length, 1);
      expect(pools[Sound.note4]!.starts.length, 1);
      final summe = pools.values.fold<int>(0, (a, p) => a + p.starts.length);
      expect(summe, 10);
      expect(ersatz, isEmpty);
    },
  );

  test('Lautstärke wird weitergereicht', () async {
    await spieler.vorbereiten();
    spieler.spiele(Sound.tap, 0.4);
    await Future<void>.delayed(Duration.zero);
    expect(pools[Sound.tap]!.starts, [0.4]);
  });

  test('Stumm / Lautstärke 0 → kein Start, auch kein Ersatz', () async {
    await spieler.vorbereiten();
    spieler.spiele(Sound.note1, 0);
    await Future<void>.delayed(Duration.zero);
    expect(pools[Sound.note1]!.starts, isEmpty);
    expect(ersatz, isEmpty);
    // ohne Pool ebenfalls still
    final leer = KurzTonSpieler(
      bauen: (s) async => throw StateError('x'),
      ersatz: (s, v) => ersatz.add((s, v)),
    );
    leer.spiele(Sound.note1, 0);
    expect(ersatz, isEmpty);
  });

  test('Pool nicht bereit (vor vorbereiten) → Ersatzweg', () {
    spieler.spiele(Sound.note3, 0.8);
    expect(ersatz, [(Sound.note3, 0.8)]);
  });

  test(
    'Pool konnte nicht angelegt werden → nur dieser Ton nutzt den Ersatz',
    () async {
      baufehler = {Sound.note2};
      await spieler.vorbereiten();
      spieler.spiele(Sound.note2, 0.5);
      spieler.spiele(Sound.note1, 0.5);
      await Future<void>.delayed(Duration.zero);
      expect(ersatz, [(Sound.note2, 0.5)]);
      expect(pools[Sound.note1]!.starts, [0.5]);
    },
  );

  test(
    'Fehler beim Start: kein Absturz, kein Ersatzspieler (Leck-Gefahr)',
    () async {
      await spieler.vorbereiten();
      pools[Sound.note0]!.fehler = StateError('Player weg');
      spieler.spiele(Sound.note0, 0.7);
      await Future<void>.delayed(Duration.zero);
      expect(ersatz, isEmpty);
      // nächster Ton geht normal weiter
      spieler.spiele(Sound.note1, 0.7);
      await Future<void>.delayed(Duration.zero);
      expect(pools[Sound.note1]!.starts, [0.7]);
    },
  );

  test(
    'freigeben gibt alle Pools frei; danach neu vorbereiten ohne Leck',
    () async {
      await spieler.vorbereiten();
      final alt = pools.values.toList();
      await spieler.freigeben();
      expect(alt.every((p) => p.freigegeben), isTrue);
      expect(spieler.anzahlPools, 0);
      await spieler.freigeben(); // idempotent
      await spieler.vorbereiten();
      expect(spieler.anzahlPools, KurzTonSpieler.alleToene.length);
    },
  );

  test('R5-03: freigeben + neu vorbereiten mitten im Anlegen → alte Pools '
      'frei, nur ein Satz bleibt', () async {
    final alle = <_AttrappePool>[];
    final s2 = KurzTonSpieler(
      bauen: (s) async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        final p = _AttrappePool(s);
        alle.add(p);
        return p;
      },
      ersatz: (_, _) {},
    );
    final erstes = s2.vorbereiten();
    await Future<void>.delayed(const Duration(milliseconds: 12));
    await s2.freigeben();
    final zweites = s2.vorbereiten();
    await Future.wait([erstes, zweites]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(s2.anzahlPools, KurzTonSpieler.alleToene.length);
    final lebend = alle.where((p) => !p.freigegeben).toList();
    expect(lebend.length, KurzTonSpieler.alleToene.length);
  });

  test(
    'R6-01: Obergrenze 68 = 6 × 3 + 10 × 2 + 30 × 1, jeder Ton hat Spieler',
    () {
      expect(KurzTonSpieler.alleToene, Sound.values);
      expect(KurzTonSpieler.maxSpieler, 68);
      expect(
        [for (final s in Sound.values) KurzTonSpieler.spielerFuer(s)]
            .where((n) => n == 3)
            .length,
        6,
      );
      expect(
        Sound.values.where((s) => KurzTonSpieler.spielerFuer(s) == 1).length,
        30,
      );
      expect(
        Sound.values.every((s) => KurzTonSpieler.spielerFuer(s) >= 1),
        isTrue,
      );
    },
  );

  test(
    'R6-07: Aufbau läuft in Gruppen parallel, nicht Pool für Pool',
    () async {
      var gleichzeitig = 0;
      var hoechstens = 0;
      final s2 = KurzTonSpieler(
        bauen: (s) async {
          gleichzeitig++;
          if (gleichzeitig > hoechstens) hoechstens = gleichzeitig;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          gleichzeitig--;
          return _AttrappePool(s);
        },
        ersatz: (_, _) {},
      );
      await s2.vorbereiten();
      expect(s2.anzahlPools, Sound.values.length);
      expect(hoechstens, KurzTonSpieler.aufbauGruppe);
    },
  );

  group('RundlaufPool', () {
    late List<_AttrappeSpieler> alle;
    late int gebaut;

    Future<TonSpieler> bauer() async {
      gebaut++;
      final sp = _AttrappeSpieler();
      alle.add(sp);
      return sp;
    }

    setUp(() {
      alle = [];
      gebaut = 0;
    });

    test('legt genau 3 Spieler an und spielt im Rundlauf', () async {
      final pool = await RundlaufPool.anlegen(bauer);
      expect(gebaut, 3);
      for (var i = 0; i < 7; i++) {
        await pool.starte(0.5);
      }
      expect(alle.map((a) => a.starts).toList(), [3, 2, 2]);
      expect(gebaut, 3);
      expect(pool.anzahlSpieler, 3);
    });

    test(
      'Spieler melden nie „fertig“ und Starts hängen: 5000 Töne legen keinen '
      'neuen Spieler an',
      () async {
        final pool = await RundlaufPool.anlegen(bauer);
        for (final a in alle) {
          a.haengt = true; // Plattformaufruf kehrt nie zurück
        }
        for (var i = 0; i < 5000; i++) {
          unawaited(pool.starte(0.8));
        }
        await Future<void>.delayed(Duration.zero);
        expect(gebaut, 3, reason: 'AudioPool hätte hier ~5000 Player gebaut');
        expect(alle.length, 3);
        expect(alle.map((a) => a.starts).reduce((a, b) => a + b), 3);
        expect(pool.verworfen, 4997);
        // Danach, wenn die Aufrufe zurückkehren, geht es normal weiter.
        for (final a in alle) {
          a.haengt = false;
          a.freigabe.complete();
        }
        await Future<void>.delayed(Duration.zero);
        await pool.starte(0.8);
        expect(gebaut, 3);
      },
    );

    test(
      'Fehler: Spieler wird genau einmal ersetzt, Anzahl bleibt 3',
      () async {
        final pool = await RundlaufPool.anlegen(bauer);
        alle[0].fehler = StateError('MediaPlayer weg');
        await pool.starte(0.5); // trifft Spieler 0 → Fehler → Ersatz
        expect(gebaut, 4);
        expect(alle[0].freigegeben, isTrue);
        expect(pool.anzahlSpieler, 3);
        // Der Ersatz funktioniert; kein weiteres Nachbauen.
        for (var i = 0; i < 30; i++) {
          await pool.starte(0.5);
        }
        expect(gebaut, 4);
      },
    );

    test(
      'Dauerfehler: je Fehler höchstens ein Ersatz, nie mehr als 3 lebend',
      () async {
        final pool = await RundlaufPool.anlegen(bauer);
        for (final a in alle) {
          a.fehler = StateError('kaputt');
        }
        var lebend = 0;
        for (var i = 0; i < 20; i++) {
          // Jeder neue Spieler ist ebenfalls kaputt.
          await pool.starte(0.5);
          lebend = alle.where((a) => !a.freigegeben).length;
          for (final a in alle) {
            a.fehler = StateError('kaputt');
          }
        }
        expect(lebend, lessThanOrEqualTo(3));
        expect(gebaut, lessThanOrEqualTo(3 + 20));
      },
    );

    test(
      'Ersatz scheitert: Spieler fehlt, nächster Ton versucht es wieder',
      () async {
        var baufehler = false;
        final pool = await RundlaufPool.anlegen(() {
          if (baufehler) throw StateError('kein Player');
          return bauer();
        });
        alle[0].fehler = StateError('weg');
        baufehler = true;
        await pool.starte(0.5);
        expect(pool.anzahlSpieler, 2);
        baufehler = false;
        await pool.starte(0.5); // Spieler 1
        await pool.starte(0.5); // Spieler 2
        await pool.starte(0.5); // Slot 0 wird neu gebaut
        expect(pool.anzahlSpieler, 3);
      },
    );

    test(
      'Anlegen scheitert: bereits gebaute Spieler werden freigegeben',
      () async {
        var n = 0;
        await expectLater(
          RundlaufPool.anlegen(() {
            if (++n == 3) throw StateError('x');
            return bauer();
          }),
          throwsStateError,
        );
        expect(alle.every((a) => a.freigegeben), isTrue);
      },
    );

    test('freigeben: alle frei, danach kein Start mehr', () async {
      final pool = await RundlaufPool.anlegen(bauer);
      await pool.freigeben();
      expect(alle.every((a) => a.freigegeben), isTrue);
      await pool.starte(0.5);
      expect(alle.every((a) => a.starts == 0), isTrue);
    });
  });
}

class _AttrappeSpieler implements TonSpieler {
  int starts = 0;
  bool freigegeben = false;
  bool haengt = false;
  Object? fehler;
  final Completer<void> freigabe = Completer<void>();

  @override
  Future<void> neuStarten(double lautstaerke) async {
    starts++;
    if (haengt) await freigabe.future;
    if (fehler != null) throw fehler!;
  }

  @override
  Future<void> freigeben() async => freigegeben = true;
}
