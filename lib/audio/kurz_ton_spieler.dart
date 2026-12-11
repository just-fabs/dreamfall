import 'dart:async';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flutter/foundation.dart';

/// Ein vorbereiteter Abspieler für genau einen kurzen Ton.
abstract class KurzTonPool {
  /// Startet den Ton sofort. Wirft nie; ist gerade kein Spieler frei, wird
  /// der Ton verworfen (siehe [RundlaufPool]).
  Future<void> starte(double lautstaerke);

  Future<void> freigeben();
}

/// Ein einzelner, fest angelegter Spieler (in der App ein `AudioPlayer` im
/// Low-Latency-Modus mit gesetzter Quelle, im Test eine Attrappe).
abstract class TonSpieler {
  /// Stoppt den Ton (falls er noch klingt) und startet ihn von vorn.
  Future<void> neuStarten(double lautstaerke);

  Future<void> freigeben();
}

/// Legt einen Spieler für einen Ton an. Wirft, wenn er nicht entstehen kann.
typedef TonSpielerBauer = Future<TonSpieler> Function();

/// Baut den Pool für einen Ton. Wirft, wenn er nicht entstehen kann.
typedef KurzTonPoolBauer = Future<KurzTonPool> Function(Sound sound);

/// Feste Zahl vorab angelegter Spieler für einen Ton, im Rundlauf benutzt.
///
/// Anders als der `AudioPool` aus audioplayers (1.3.0 / PR #43) legt dieser
/// Pool zur Laufzeit **nie** zusätzliche Spieler an und wartet nicht darauf,
/// dass ein Spieler „fertig“ meldet: Der nächste Ton nimmt den ältesten
/// Spieler, stoppt ihn und startet neu. Ist ein Spieler noch mit einem
/// Plattformaufruf beschäftigt, wird der nächste genommen; sind alle
/// beschäftigt, wird der Ton verworfen (kein Aufstauen). Ein Spieler, der
/// einen Fehler wirft, wird genau einmal ersetzt – die Gesamtzahl bleibt
/// gleich.
class RundlaufPool implements KurzTonPool {
  RundlaufPool._(this._bauer, this._spieler)
    : _belegt = List.filled(_spieler.length, false);

  /// Legt [anzahl] Spieler an. Scheitert einer, werden die bisherigen
  /// freigegeben und der Fehler weitergereicht.
  static Future<RundlaufPool> anlegen(
    TonSpielerBauer bauer, {
    int anzahl = KurzTonSpieler.spielerJeTon,
  }) async {
    final liste = <TonSpieler?>[];
    try {
      // Nacheinander: Spieler mit derselben Datei dürfen im Plugin nicht
      // gleichzeitig laden (der erste lädt, die weiteren übernehmen).
      for (var i = 0; i < anzahl; i++) {
        liste.add(await bauer());
      }
    } catch (_) {
      for (final sp in liste) {
        await _sicherFrei(sp);
      }
      rethrow;
    }
    return RundlaufPool._(bauer, liste);
  }

  final TonSpielerBauer _bauer;
  final List<TonSpieler?> _spieler;
  final List<bool> _belegt;
  int _weiter = 0;
  bool _frei = false;

  /// Für Tests: aktuell vorhandene Spieler (nie mehr als beim Anlegen).
  int get anzahlSpieler => _spieler.whereType<TonSpieler>().length;

  /// Für Tests: verworfene Töne, weil alle Spieler beschäftigt waren.
  int verworfen = 0;

  @override
  Future<void> starte(double lautstaerke) async {
    if (_frei) return;
    final n = _spieler.length;
    for (var k = 0; k < n; k++) {
      final i = (_weiter + k) % n;
      if (_belegt[i]) continue;
      _weiter = (i + 1) % n;
      await _spiele(i, lautstaerke);
      return;
    }
    verworfen++;
    TonProtokoll.eintrag('Ton-Fehler', 'verworfen: alle Spieler belegt');
  }

  Future<void> _spiele(int i, double lautstaerke) async {
    _belegt[i] = true;
    try {
      final sp = _spieler[i] ?? await _bauer();
      _spieler[i] = sp;
      try {
        await sp.neuStarten(lautstaerke);
      } catch (e) {
        debugPrint('Ton-Spieler $i: $e – wird ersetzt');
        TonProtokoll.eintrag('Ton-Fehler', 'Spieler $i wird ersetzt: $e');
        _spieler[i] = null;
        await _sicherFrei(sp);
        // Genau ein Versuch, kein Wiederholen: der nächste Ton versucht es
        // wieder, höchstens so oft, wie Töne gespielt werden.
        if (!_frei) _spieler[i] = await _bauer();
      }
    } catch (e) {
      debugPrint('Ton-Spieler $i nicht bereit: $e');
      TonProtokoll.eintrag('Ton-Fehler', 'Spieler $i nicht bereit: $e');
    } finally {
      _belegt[i] = false;
    }
  }

  @override
  Future<void> freigeben() async {
    _frei = true;
    final alle = _spieler.whereType<TonSpieler>().toList();
    _spieler.fillRange(0, _spieler.length, null);
    for (final sp in alle) {
      await _sicherFrei(sp);
    }
  }

  static Future<void> _sicherFrei(TonSpieler? sp) async {
    try {
      await sp?.freigeben();
    } catch (e) {
      debugPrint('Ton-Spieler freigeben: $e');
    }
  }
}

/// Alle kurzen Töne (Tipp, Spieluhr-Noten, Effekte, Figuren) über vorab
/// angelegte, streng begrenzte [RundlaufPool]s statt je Aufruf einen neuen
/// `AudioPlayer`.
///
/// Reine Dart-Logik ohne Plattform, damit sie testbar ist. Ist kein Pool
/// da (nicht angelegt oder noch nicht bereit), wird der Ton **verworfen**
/// und protokolliert ([ersatz] meldet ihn nur); es gibt keinen Ersatzweg
/// mit einem Spieler je Ton. Fehlt ein Pool nach abgeschlossenem Aufbau,
/// stößt der nächste Ton (höchstens alle [neuversuchSperre]) einen
/// Neuversuch an. Ein laufender Pool verwirft im Zweifel lieber einen Ton,
/// als zu wachsen oder zu blockieren.
class KurzTonSpieler {
  KurzTonSpieler({
    required this.bauen,
    required this.ersatz,
    this.toene = alleToene,
    this.aufbauGrenze = const Duration(seconds: 5),
    this.neuversuchSperre = const Duration(seconds: 5),
    DateTime Function()? jetzt,
  }) : _jetzt = jetzt ?? DateTime.now;

  /// Obergrenze für den Aufbau eines einzelnen Pools (R6b-02). Danach gilt
  /// der Pool als nicht gebaut und die Gruppe geht weiter; kommt er doch
  /// noch, wird er freigegeben.
  final Duration aufbauGrenze;

  /// Mindestabstand zwischen zwei Neuversuchen desselben Tons (R6b-01).
  final Duration neuversuchSperre;

  final DateTime Function() _jetzt;

  /// Töne, die dieser Spieler mit je einem Pool bedient.
  final List<Sound> toene;

  final KurzTonPoolBauer bauen;

  /// Wird gerufen, wenn für den Ton gerade kein Pool bereit ist (Neuaufbau,
  /// Fehler). In der App wird der Ton dann verworfen: nie ein Spieler zur
  /// Laufzeit, nie ein Quellwechsel (R6-01).
  final void Function(Sound sound, double lautstaerke) ersatz;

  /// Diese Töne bekommen einen Pool: der Tipp-Ton und die Spieluhr-Noten.
  static const poolToene = [
    Sound.tap,
    Sound.note0,
    Sound.note1,
    Sound.note2,
    Sound.note3,
    Sound.note4,
  ];

  /// Häufige Effekte (D18): je [spielerJeEffekt] Spieler.
  static const effektToene = [
    Sound.correct,
    Sound.wrong,
    Sound.pling,
    Sound.open,
    Sound.start,
    Sound.crystal,
    Sound.solved,
    Sound.gem,
    Sound.pop,
    Sound.light,
  ];

  /// Alle Töne: jede Datei bekommt eigene, beim Start angelegte Spieler
  /// (R6-01). Ein Spieler wechselt nie die Datei.
  static const alleToene = Sound.values;

  /// Fest angelegte Spieler je häufigem Effekt.
  static const spielerJeEffekt = 2;

  /// Fest angelegte Spieler je Tipp-/Noten-Ton; so viele dürfen sich selbst
  /// überlappen. Es kommen zur Laufzeit nie weitere dazu.
  static const spielerJeTon = 3;

  /// Fest angelegte Spieler je seltenem oder langem Ton.
  static const spielerJeSeltenemTon = 1;

  /// Spieler für [s]: häufige 3, Effekte 2, seltene 1.
  static int spielerFuer(Sound s) {
    if (poolToene.contains(s)) return spielerJeTon;
    if (effektToene.contains(s)) return spielerJeEffekt;
    return spielerJeSeltenemTon;
  }

  /// Feste Obergrenze aller Ton-Spieler (ohne Musik und Stimme), unabhängig
  /// davon, wie viele Töne gespielt werden.
  static final int maxSpieler = [for (final s in alleToene) spielerFuer(s)]
      .fold(0, (a, b) => a + b);

  /// So viele Pools werden beim Aufbau gleichzeitig angelegt (R6-07).
  static const aufbauGruppe = 8;

  final Map<Sound, KurzTonPool> _pools = {};

  /// Töne, deren `bauen` gerade läuft (auch nach Ablauf der Obergrenze,
  /// bis es zurückkommt): nie zwei Aufbauten desselben Tons innerhalb einer
  /// Generation. Je Aufbau eine Marke; [freigeben] leert die Sperre, damit
  /// ein nie zurückkehrender oder noch ladender alter Aufbau den Neuaufbau
  /// nicht blockiert (R8-01). Preis: alter und neuer Aufbau können dieselbe
  /// Datei gleichzeitig laden, wie auf 92033b2.
  final Map<Sound, Object> _bauend = {};
  final Map<Sound, DateTime> _neuversuchAb = {};

  /// Generation, deren Aufbau vollständig durchgelaufen ist.
  int _fertigGen = -1;
  Future<void>? _vorbereitung;

  /// Zählt jedes [freigeben]: Ein Anlegen, das davon überholt wurde, gibt
  /// alles sofort wieder frei (R5-03) und stört ein neueres nicht.
  int _generation = 0;

  /// Anzahl angelegter Pools (für Tests).
  int get anzahlPools => _pools.length;

  /// Lebende Spieler in allen Pools (Ton-Protokoll, Tests).
  int get anzahlSpieler => _pools.values.whereType<RundlaufPool>().fold(
    0,
    (summe, p) => summe + p.anzahlSpieler,
  );

  /// Legt die Pools an. Mehrfaches Aufrufen legt nichts doppelt an.
  Future<void> vorbereiten() => _vorbereitung ??= _anlegen();

  Future<void> _anlegen() async {
    final gen = _generation;
    // R6-07: in Gruppen parallel statt Pool für Pool.
    for (var i = 0; i < toene.length; i += aufbauGruppe) {
      if (gen != _generation) return;
      final gruppe = toene.skip(i).take(aufbauGruppe);
      await Future.wait([for (final s in gruppe) _poolAnlegen(s, gen)]);
    }
    if (gen == _generation) _fertigGen = gen;
  }

  Future<void> _poolAnlegen(Sound s, int gen) async {
    // Rückfallsicherung (R8b-03): Heute ruft `_anlegen` jeden Ton je
    // Generation einmal und `_neuversuch` prüft dasselbe schon selbst.
    if (_bauend.containsKey(s)) return;
    final marke = Object();
    _bauend[s] = marke;
    void zurueck() {
      if (identical(_bauend[s], marke)) _bauend.remove(s);
    }

    final Future<KurzTonPool> bau;
    try {
      bau = bauen(s);
    } catch (e) {
      zurueck();
      _bauFehler(s, e);
      return;
    }
    // Läuft die Obergrenze ab, kommt der Aufbau später vielleicht doch noch
    // zurück: dann wird sein Pool freigegeben und nicht eingetragen.
    var abgelaufen = false;
    unawaited(
      bau.then<void>((pool) {
        zurueck();
        if (abgelaufen) unawaited(_sicherFreigeben(pool));
      }, onError: (Object _) => zurueck()),
    );
    try {
      final pool = await bau.timeout(
        aufbauGrenze,
        onTimeout: () {
          abgelaufen = true;
          throw TimeoutException('Aufbau länger als $aufbauGrenze');
        },
      );
      if (gen != _generation) {
        // Beenden kam während des Anlegens: nichts liegen lassen.
        unawaited(_sicherFreigeben(pool));
        return;
      }
      _pools[s] = pool;
    } catch (e) {
      if (gen != _generation) {
        // R8b-02: Die Obergrenze lief erst nach einem App-Wechsel ab. Der
        // Neuaufbau hat den Ton längst angelegt: keine Zeile „nicht gebaut“.
        TonProtokoll.eintrag(
          'Ton-Fehler',
          'Pool ${s.name}: alter Aufbau nach App-Wechsel abgelaufen',
        );
        return;
      }
      // Dieser Ton bleibt stumm, bis ein Neuversuch (siehe [spiele]) oder
      // der nächste Neuaufbau ihn anlegt.
      _bauFehler(s, e);
    }
  }

  void _bauFehler(Sound s, Object e) {
    debugPrint('Pool für ${s.name} nicht bereit: $e');
    TonProtokoll.eintrag('Ton-Fehler', 'Pool ${s.name} nicht gebaut: $e');
  }

  /// Fehlt der Pool nach abgeschlossenem Aufbau, einmal neu anlegen (mit
  /// Sperre je Ton). Nie während eines laufenden Aufbaus.
  void _neuversuch(Sound s) {
    // `freigeben` erhöht [_generation], daher genügt der Vergleich.
    if (_fertigGen != _generation) return;
    if (_bauend.containsKey(s)) return;
    final jetzt = _jetzt();
    final ab = _neuversuchAb[s];
    if (ab != null && jetzt.isBefore(ab)) return;
    _neuversuchAb[s] = jetzt.add(neuversuchSperre);
    TonProtokoll.eintrag('Ton-Fehler', 'Pool ${s.name}: Neuversuch');
    unawaited(_poolAnlegen(s, _generation));
  }

  /// Spielt [s] mit [lautstaerke] (0–1, schon mit Effekt-Lautstärke
  /// multipliziert). Bei 0 (stumm) passiert nichts.
  void spiele(Sound s, double lautstaerke) {
    if (lautstaerke <= 0) return;
    final pool = _pools[s];
    if (pool == null) {
      TonProtokoll.eintrag('Ton-Ersatz', '${s.name}: kein Pool bereit');
      ersatz(s, lautstaerke);
      _neuversuch(s);
      return;
    }
    // Kein Ersatzweg bei Fehlern: der würde wieder je Ton einen Spieler
    // anlegen und das Leck zurückbringen. Der Pool ersetzt Spieler selbst.
    try {
      unawaited(
        pool.starte(lautstaerke).catchError((Object e) {
          debugPrint('Pool-Ton ${s.name}: $e');
          TonProtokoll.eintrag('Ton-Fehler', 'Pool ${s.name}: $e');
        }),
      );
    } catch (e) {
      debugPrint('Pool-Ton ${s.name}: $e');
    }
  }

  /// Gibt alle Pools frei (App wird beendet). Danach ist [vorbereiten]
  /// wieder möglich.
  Future<void> freigeben() async {
    _generation++;
    final alle = _pools.values.toList();
    _pools.clear();
    _bauend.clear();
    _vorbereitung = null;
    await Future.wait([for (final p in alle) _sicherFreigeben(p)]);
  }

  Future<void> _sicherFreigeben(KurzTonPool p) async {
    try {
      await p.freigeben();
    } catch (e) {
      debugPrint('Pool freigeben: $e');
    }
  }
}
