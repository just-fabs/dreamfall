import 'dart:async';

import 'package:dreamfall/audio/kurz_ton_spieler.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flutter_test/flutter_test.dart';

/// R6b-01, R6b-02, R6b-05: Pool-Aufbau scheitert oder hängt, Neuversuch mit
/// Sperre, Obergrenze je Pool, nichts bleibt liegen.
class _Sp implements TonSpieler {
  _Sp(this.zaehler) {
    zaehler.lebend++;
  }
  final _Zaehler zaehler;
  bool frei = false;

  @override
  Future<void> neuStarten(double lautstaerke) async {
    zaehler.starts++;
  }

  @override
  Future<void> freigeben() async {
    if (!frei) zaehler.lebend--;
    frei = true;
  }
}

class _Zaehler {
  int lebend = 0;
  int starts = 0;
}

class _Pool implements KurzTonPool {
  final List<double> starts = [];
  bool freigegeben = false;

  @override
  Future<void> starte(double lautstaerke) async => starts.add(lautstaerke);

  @override
  Future<void> freigeben() async => freigegeben = true;
}

List<String> _protokoll() => [
  for (final e in TonProtokoll.ereignisse) '${e.art}|${e.text}',
];

Future<void> _pumpe() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late DateTime jetzt;
  late Map<Sound, int> gebaut;
  late Map<Sound, _Pool> pools;
  late Map<Sound, int> scheitern; // Anzahl der nächsten Fehlversuche
  late Map<Sound, Completer<KurzTonPool>> haengt;
  late List<_Pool> alle;
  late List<(Sound, double)> verworfen;

  KurzTonSpieler neu({Duration grenze = const Duration(seconds: 5)}) =>
      KurzTonSpieler(
        aufbauGrenze: grenze,
        jetzt: () => jetzt,
        bauen: (s) async {
          gebaut[s] = (gebaut[s] ?? 0) + 1;
          final c = haengt[s];
          if (c != null) {
            haengt.remove(s);
            return c.future;
          }
          final n = scheitern[s] ?? 0;
          if (n > 0) {
            scheitern[s] = n - 1;
            throw StateError('setSource Timeout');
          }
          final p = _Pool();
          alle.add(p);
          return pools[s] = p;
        },
        ersatz: (s, v) => verworfen.add((s, v)),
      );

  setUp(() {
    jetzt = DateTime(2026, 12, 4, 12);
    gebaut = {};
    pools = {};
    scheitern = {};
    haengt = {};
    alle = [];
    verworfen = [];
    TonProtokoll.leeren();
  });

  test('(1) Ton während des Neuaufbaus wird verworfen und protokolliert, '
      'ohne Neuversuch', () async {
    final offen = Completer<KurzTonPool>();
    haengt[Sound.note0] = offen;
    final sp = neu();
    unawaited(sp.vorbereiten());
    await _pumpe();
    sp.spiele(Sound.note0, 0.7);
    expect(verworfen, [(Sound.note0, 0.7)]);
    expect(_protokoll(), contains('Ton-Ersatz|note0: kein Pool bereit'));
    expect(_protokoll().where((z) => z.contains('Neuversuch')), isEmpty);
    expect(gebaut[Sound.note0], 1);
    offen.complete(_Pool());
    await sp.vorbereiten();
  });

  test('(2) bauen wirft beim ersten Mal → Protokollzeile, späterer Ton '
      'stößt Neuversuch an, danach kommen Töne an', () async {
    scheitern[Sound.note1] = 1;
    final sp = neu();
    await sp.vorbereiten();
    expect(
      _protokoll().any(
        (z) => z.startsWith('Ton-Fehler|Pool note1 nicht gebaut:'),
      ),
      isTrue,
    );
    expect(sp.anzahlPools, Sound.values.length - 1);
    sp.spiele(Sound.note1, 0.5); // verworfen, stößt Neuversuch an
    expect(verworfen, [(Sound.note1, 0.5)]);
    expect(_protokoll(), contains('Ton-Fehler|Pool note1: Neuversuch'));
    await _pumpe();
    expect(sp.anzahlPools, Sound.values.length);
    sp.spiele(Sound.note1, 0.6);
    await _pumpe();
    expect(pools[Sound.note1]!.starts, [0.6]);
    expect(verworfen.length, 1);
    expect(gebaut[Sound.note1], 2);
  });

  test('(3) Sperre: zehn Töne in 5 s → ein Neuversuch, nach 5 s der '
      'nächste', () async {
    scheitern[Sound.note2] = 100;
    final sp = neu();
    await sp.vorbereiten();
    expect(gebaut[Sound.note2], 1);
    for (var i = 0; i < 10; i++) {
      jetzt = jetzt.add(const Duration(milliseconds: 400));
      sp.spiele(Sound.note2, 0.5);
      await _pumpe();
    }
    expect(gebaut[Sound.note2], 2, reason: 'ein Neuversuch in 4 s');
    jetzt = jetzt.add(const Duration(seconds: 5));
    sp.spiele(Sound.note2, 0.5);
    await _pumpe();
    expect(gebaut[Sound.note2], 3);
    expect(
      _protokoll().where((z) => z == 'Ton-Fehler|Pool note2: Neuversuch'),
      hasLength(2),
    );
  });

  test('(4) hängender bauen → nach der Obergrenze laufen die späteren '
      'Gruppen, der spät zurückkommende Pool wird freigegeben', () async {
    final offen = Completer<KurzTonPool>();
    haengt[Sound.values.first] = offen;
    final sp = neu(grenze: const Duration(milliseconds: 40));
    await sp.vorbereiten();
    expect(sp.anzahlPools, Sound.values.length - 1);
    expect(sp.anzahlPools, greaterThan(KurzTonSpieler.aufbauGruppe));
    expect(
      _protokoll().any(
        (z) => z.startsWith(
          'Ton-Fehler|Pool ${Sound.values.first.name} nicht gebaut:',
        ),
      ),
      isTrue,
    );
    final spaet = _Pool();
    offen.complete(spaet);
    await _pumpe();
    expect(spaet.freigegeben, isTrue);
    expect(sp.anzahlPools, Sound.values.length - 1);
  });

  test('(5) Generationswechsel während des Neuversuchs lässt nichts '
      'liegen', () async {
    scheitern[Sound.note3] = 1;
    final sp = neu();
    await sp.vorbereiten();
    final offen = Completer<KurzTonPool>();
    haengt[Sound.note3] = offen;
    sp.spiele(Sound.note3, 0.5); // Neuversuch läuft, hängt
    await _pumpe();
    expect(gebaut[Sound.note3], 2);
    await sp.freigeben();
    final spaet = _Pool();
    offen.complete(spaet);
    await _pumpe();
    expect(spaet.freigegeben, isTrue);
    expect(sp.anzahlPools, 0);
    expect(alle.every((p) => p.freigegeben), isTrue);
  });

  test('(5b) nach freigeben kein Neuversuch', () async {
    scheitern[Sound.note3] = 100;
    final sp = neu();
    await sp.vorbereiten();
    await sp.freigeben();
    jetzt = jetzt.add(const Duration(minutes: 1));
    sp.spiele(Sound.note3, 0.5);
    await _pumpe();
    expect(gebaut[Sound.note3], 1);
  });

  test('(6) 500 Töne mit fehlendem Pool: Zahl der lebenden Spieler bleibt '
      'konstant', () async {
    final z = _Zaehler();
    final fehlt = Sound.note4;
    var versuche = 0;
    final sp = KurzTonSpieler(
      jetzt: () => jetzt,
      bauen: (s) async {
        if (s == fehlt) {
          versuche++;
          throw StateError('weg');
        }
        return RundlaufPool.anlegen(
          () async => _Sp(z),
          anzahl: KurzTonSpieler.spielerFuer(s),
        );
      },
      ersatz: (_, _) {},
    );
    await sp.vorbereiten();
    final vorher = z.lebend;
    expect(
      vorher,
      KurzTonSpieler.maxSpieler - KurzTonSpieler.spielerFuer(fehlt),
    );
    for (var i = 0; i < 500; i++) {
      jetzt = jetzt.add(const Duration(seconds: 1));
      sp.spiele(fehlt, 0.5);
      sp.spiele(Sound.tap, 0.5);
      if (i % 50 == 0) await _pumpe();
    }
    await _pumpe();
    expect(z.lebend, vorher);
    expect(sp.anzahlSpieler, vorher);
    expect(versuche, greaterThan(1));
    expect(z.lebend, lessThanOrEqualTo(KurzTonSpieler.maxSpieler));
  });

  int unfrei() => alle.where((p) => !p.freigegeben).length;

  test('(7) R8-01: App-Wechsel während des ersten Aufbaus → 44 von 44 '
      'Pools, später Pool der alten Generation wird freigegeben', () async {
    final erste = Sound.values.take(KurzTonSpieler.aufbauGruppe).toList();
    final offen = {for (final s in erste) s: Completer<KurzTonPool>()};
    haengt.addAll(offen);
    final sp = neu();
    unawaited(sp.vorbereiten());
    await _pumpe();
    await sp.freigeben();
    await sp.vorbereiten();
    expect(sp.anzahlPools, Sound.values.length);
    final spaete = [for (final _ in erste) _Pool()];
    alle.addAll(spaete);
    for (var i = 0; i < erste.length; i++) {
      offen[erste[i]]!.complete(spaete[i]);
    }
    await _pumpe();
    expect(spaete.every((p) => p.freigegeben), isTrue);
    expect(sp.anzahlPools, Sound.values.length);
    expect(unfrei(), Sound.values.length, reason: 'kein Leck');
    await sp.freigeben();
    expect(unfrei(), 0);
  });

  test('(8) R8-01: nie zurückkehrender Aufbau ist nach dem nächsten '
      'App-Wechsel wieder da', () async {
    haengt[Sound.tap] = Completer<KurzTonPool>();
    final sp = neu(grenze: const Duration(milliseconds: 40));
    await sp.vorbereiten();
    expect(sp.anzahlPools, Sound.values.length - 1);
    await sp.freigeben();
    await sp.vorbereiten();
    expect(sp.anzahlPools, Sound.values.length);
    expect(gebaut[Sound.tap], 2);
    sp.spiele(Sound.tap, 0.5);
    await _pumpe();
    expect(pools[Sound.tap]!.starts, [0.5]);
    expect(verworfen, isEmpty);
  });

  test('(9) R8-01: Neuaufbau schreibt seine Protokollzeile, auch wenn der '
      'Ton wieder hängt', () async {
    haengt[Sound.tap] = Completer<KurzTonPool>();
    final sp = neu(grenze: const Duration(milliseconds: 40));
    await sp.vorbereiten();
    await sp.freigeben();
    haengt[Sound.tap] = Completer<KurzTonPool>();
    await sp.vorbereiten();
    expect(
      _protokoll().where((z) => z.startsWith('Ton-Fehler|Pool tap nicht ')),
      hasLength(2),
    );
    expect(gebaut[Sound.tap], 2);
  });

  test('(10) R8-02: kein Neuversuch während des laufenden Aufbaus', () async {
    final offen = Completer<KurzTonPool>();
    haengt[Sound.values.first] = offen;
    final letzter = Sound.values.last;
    final sp = neu();
    unawaited(sp.vorbereiten());
    await _pumpe();
    sp.spiele(letzter, 0.5); // Gruppe 1 offen, letzter Ton noch ohne Pool
    await _pumpe();
    expect(_protokoll().where((z) => z.contains('Neuversuch')), isEmpty);
    expect(gebaut[letzter], isNull);
    final erster = _Pool();
    alle.add(erster);
    offen.complete(erster);
    await sp.vorbereiten();
    expect(gebaut[letzter], 1);
    expect(alle.length, Sound.values.length, reason: 'ein Pool je Ton');
    expect(sp.anzahlPools, Sound.values.length);
    await sp.freigeben();
  });

  test('(11) R8-03: Neuversuch hängt → weiterer Ton nach der Sperre baut '
      'nicht noch einmal', () async {
    scheitern[Sound.note3] = 1;
    final sp = neu();
    await sp.vorbereiten();
    final offen = Completer<KurzTonPool>();
    haengt[Sound.note3] = offen;
    sp.spiele(Sound.note3, 0.5);
    await _pumpe();
    expect(gebaut[Sound.note3], 2);
    jetzt = jetzt.add(const Duration(minutes: 1));
    sp.spiele(Sound.note3, 0.5);
    await _pumpe();
    expect(gebaut[Sound.note3], 2);
    expect(
      _protokoll().where((z) => z == 'Ton-Fehler|Pool note3: Neuversuch'),
      hasLength(1),
    );
    offen.complete(_Pool());
    await _pumpe();
  });

  test('(12) R8-03: bauen wirft synchron → Protokollzeile, Ton stumm, '
      'Neuversuch möglich, nichts bleibt gesperrt', () async {
    var versuche = 0;
    final sp = KurzTonSpieler(
      jetzt: () => jetzt,
      bauen: (s) {
        if (s == Sound.note4) {
          versuche++;
          throw StateError('sofort');
        }
        return Future<KurzTonPool>.value(_Pool());
      },
      ersatz: (s, v) => verworfen.add((s, v)),
    );
    await sp.vorbereiten();
    expect(sp.anzahlPools, Sound.values.length - 1);
    expect(
      _protokoll(),
      contains(startsWith('Ton-Fehler|Pool note4 nicht gebaut:')),
    );
    sp.spiele(Sound.note4, 0.5);
    await _pumpe();
    expect(versuche, 2);
    expect(verworfen, [(Sound.note4, 0.5)]);
  });

  test('(13) R8b-01: der alte Aufbau kehrt zurück, während ein Neuversuch '
      'läuft: er löst nur seine eigene Sperre, es gibt keinen dritten '
      'Aufbau', () async {
    final alt = Completer<KurzTonPool>();
    haengt[Sound.tap] = alt;
    final sp = neu(grenze: const Duration(milliseconds: 40));
    await sp.vorbereiten(); // tap hängt über die Obergrenze hinaus
    await sp.freigeben(); // App-Wechsel: die Sperre wird geleert
    scheitern[Sound.tap] = 1;
    await sp.vorbereiten(); // Neuaufbau: tap scheitert
    expect(gebaut[Sound.tap], 2);
    final neuversuch = Completer<KurzTonPool>();
    haengt[Sound.tap] = neuversuch;
    sp.spiele(Sound.tap, 0.5); // stößt den Neuversuch an, der hängt
    await _pumpe();
    expect(gebaut[Sound.tap], 3);
    final spaet = _Pool();
    alle.add(spaet);
    alt.complete(spaet); // der alte Aufbau kommt zurück
    await _pumpe();
    jetzt = jetzt.add(const Duration(minutes: 1)); // Sperre abgelaufen
    sp.spiele(Sound.tap, 0.5);
    await _pumpe();
    expect(gebaut[Sound.tap], 3, reason: 'Neuversuch läuft noch');
    expect(
      _protokoll().where((z) => z == 'Ton-Fehler|Pool tap: Neuversuch'),
      hasLength(1),
    );
    final letzter = _Pool();
    alle.add(letzter);
    neuversuch.complete(letzter);
    await _pumpe();
    await sp.freigeben();
    expect(unfrei(), 0);
  });

  test('(14) R8b-02: Obergrenze eines überholten Aufbaus schreibt kein '
      '„nicht gebaut“', () async {
    final alt = Completer<KurzTonPool>();
    haengt[Sound.tap] = alt;
    final sp = neu(grenze: const Duration(milliseconds: 40));
    unawaited(sp.vorbereiten());
    await _pumpe();
    await sp.freigeben(); // App-Wechsel überholt den hängenden Aufbau
    await sp.vorbereiten(); // Neuaufbau legt tap an
    expect(sp.anzahlPools, Sound.values.length);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(
      _protokoll().where((z) => z.startsWith('Ton-Fehler|Pool tap nicht ')),
      isEmpty,
    );
    expect(
      _protokoll(),
      contains('Ton-Fehler|Pool tap: alter Aufbau nach App-Wechsel abgelaufen'),
    );
    final spaet = _Pool();
    alle.add(spaet);
    alt.complete(spaet);
    await _pumpe();
    await sp.freigeben();
    expect(unfrei(), 0);
  });
}
