import 'dart:async';

import 'package:dreamfall/audio/audio_kontext.dart';
import 'package:dreamfall/audio/kurz_ton_spieler.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

/// Echte Tonausgabe über flame_audio (Dateien in assets/audio/).
class FlameAudioOut implements AudioOut {
  double _sfxVolume = 0.8;
  double _musicVolume = 0.35;

  /// Tatsächlich gesetzte Musik-Lautstärke während der Rampe (Ducking fährt
  /// in [Sfx.duckRampe] von A nach B statt zu springen).
  double _musikIst = 0.35;
  Timer? _rampe;

  Music? _current;

  /// Ein fester Satz Spieler je Ton (R6-01): jede Datei bekommt beim Start
  /// eigene Spieler (häufige 3, Effekte 2, seltene 1), ein Spieler wechselt
  /// nie die Datei. audioplayers_android 5.3.0 gibt beim Quellwechsel die
  /// alte Quelle nicht frei (falscher Ton, 30-s-Hänger, Dauerstille).
  late final KurzTonSpieler _toene = KurzTonSpieler(
    bauen: (sound) => RundlaufPool.anlegen(
      () => _neuerTon(sound),
      anzahl: KurzTonSpieler.spielerFuer(sound),
    ),
    ersatz: _verwirfTon,
  );

  /// Feste Obergrenze der Effekt-Spieler (ohne Musik und Stimme).
  static final int maxEffektSpieler = KurzTonSpieler.maxSpieler;

  /// Lebende Spieler dieser Ausgabe: Effekt-Spieler, Musik und Stimme.
  int get lebendeSpieler => _toene.anzahlSpieler + 1 + Sprache.anzahlSpieler;

  /// Zuletzt ins Protokoll geschriebener Stand (R6-02: nur bei Änderung).
  int? _gemeldeteSpieler;

  @override
  Future<void> preload() async {
    // Vorgabe für alle Spieler: kein Audio-Fokus, auch für einen künftig
    // vergessenen (R5-05).
    try {
      await AudioPlayer.global.setAudioContext(tonKontext());
    } catch (e) {
      debugPrint('Globaler Audio-Kontext: $e');
    }
    // Pausiert Musik, wenn die App im Hintergrund ist; kein Audio-Fokus.
    await FlameAudio.bgm.initialize(audioContext: tonKontext());
    try {
      await FlameAudio.audioCache.loadAll(vorladeDateien());
    } catch (e) {
      debugPrint('Sounds konnten nicht vorgeladen werden: $e');
    }
    // Erst nach dem Laden der Dateien; mehrfaches preload legt nichts doppelt an.
    await _spielerVorbereiten();
  }

  Future<void> _spielerVorbereiten() async {
    await _toene.vorbereiten();
  }

  Future<void> _spielerFreigeben() => _toene.freigeben();

  @override
  void play(Sound s, {double volume = 1}) {
    final lautstaerke = _sfxVolume * volume;
    final lebend = lebendeSpieler;
    if (lebend != _gemeldeteSpieler) {
      _gemeldeteSpieler = lebend;
      TonProtokoll.eintrag('Spieler', 'lebend=$lebend (${s.name})');
    }
    _toene.spiele(s, lautstaerke);
  }

  /// Ist für einen Ton gerade kein Spieler bereit (Neuaufbau, Fehler), wird
  /// er verworfen: nie ein Spieler zur Laufzeit, nie ein Quellwechsel.
  void _verwirfTon(Sound s, double lautstaerke) {}

  /// Gibt alle Effekt-Spieler frei (App beendet).
  @override
  Future<void> freigeben() => _spielerFreigeben();

  /// Zählt jeden Neuaufbau; ein überholter gibt sofort alles frei (R5-03).
  int _generation = 0;
  Future<void>? _aufbau;

  /// Musik-Stelle beim Gang in den Hintergrund (R5-04).
  Duration _musikStelle = Duration.zero;

  @override
  Future<void> vorHintergrund() async {
    try {
      final pos = await FlameAudio.bgm.audioPlayer.getCurrentPosition();
      if (pos != null) _musikStelle = pos;
      TonProtokoll.eintrag(
        'Lebenszyklus',
        'vorHintergrund: Musik-Stelle ${_musikStelle.inMilliseconds} ms'
            '${pos == null ? ' (pos null)' : ''}',
      );
    } catch (e) {
      debugPrint('Musik-Stelle merken: $e');
      TonProtokoll.eintrag('Lebenszyklus', 'vorHintergrund: Fehler $e');
    }
  }

  /// Nach `paused` → `resumed`: Effekt-Spieler und Stimme werden neu
  /// angelegt (alle mit [tonKontext]). Der Musik-Spieler nur, wenn er nicht
  /// mehr antwortet; sonst läuft die Musik einfach weiter (R5-04). Bis die
  /// Pools stehen, werden Effekte verworfen und protokolliert (kein
  /// Ersatzweg, R6-01).
  ///
  /// Neuaufbauten laufen nie gleichzeitig: Ein neuer Aufruf überholt den
  /// laufenden (dessen Spieler werden sofort freigegeben) und wartet auf
  /// dessen Ende (R5-03).
  @override
  Future<void> nachHintergrund() {
    final gen = ++_generation;
    // Ein laufendes Anlegen der Pools bricht damit ab und räumt auf.
    final pools = _spielerFreigeben();
    final vorher = _aufbau;
    final f = () async {
      await pools;
      if (vorher != null) {
        try {
          await vorher;
        } catch (_) {}
      }
      if (gen != _generation) return; // ein noch neuerer Aufruf macht es
      await _aufbauen(gen);
    }();
    return _aufbau = f;
  }

  Future<void> _aufbauen(int gen) async {
    // Erst die Lebenszyklus-Beobachter von flame_audio (Bgm) abwarten.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (gen != _generation) return;
    _rampe?.cancel();
    try {
      await _spielerVorbereiten();
    } catch (e) {
      debugPrint('Effekte neu aufbauen: $e');
    }
    if (gen != _generation) {
      await _spielerFreigeben();
      return;
    }
    try {
      await _musikPruefen(gen);
    } catch (e) {
      debugPrint('Musik neu aufbauen: $e');
    }
    TonProtokoll.eintrag(
      'Lebenszyklus',
      'nachHintergrund fertig: ${_toene.anzahlPools} Pools, '
          '${_toene.anzahlSpieler} Spieler neu gebaut',
    );
    _gemeldeteSpieler = lebendeSpieler;
    TonProtokoll.eintrag(
      'Spieler',
      'lebend=$lebendeSpieler (nach Neuaufbau; Obergrenze Effekte '
          '$maxEffektSpieler)',
    );
  }

  /// Antwortet der Musik-Spieler noch, läuft die Musik nur weiter. Sonst
  /// kommt ein neuer Spieler, und das Stück beginnt an der gemerkten Stelle.
  Future<void> _musikPruefen(int gen) async {
    final m = _current;
    final alt = FlameAudio.bgm.audioPlayer;
    final stelleMs = _musikStelle.inMilliseconds;
    String? grund;
    final status = alt.state;
    if (status == PlayerState.disposed) {
      grund = 'status disposed';
    } else {
      try {
        final pos = await alt.getCurrentPosition();
        // Android meldet für einen abgewürgten Spieler `null` statt eines
        // Fehlers (R5b-01). Ohne Stück ist `null` nichts Auffälliges.
        if (pos == null && m != null) grund = 'pos null';
      } catch (_) {
        grund = 'fehler';
      }
      final nachher = alt.state;
      if (grund == null &&
          m != null &&
          (nachher == PlayerState.stopped ||
              nachher == PlayerState.completed ||
              nachher == PlayerState.disposed)) {
        grund = 'status ${nachher.name}';
      }
    }
    if (gen != _generation) return;
    if (grund == null) {
      TonProtokoll.eintrag('Musik', 'musik: weiter (Stelle $stelleMs ms)');
      // Das Soll-Stück nach dem await erneut prüfen (R5b-03).
      if (m != null && _current == m && !_pausiert) {
        await FlameAudio.bgm.resume();
      }
      return;
    }
    TonProtokoll.eintrag(
      'Musik',
      'musik: neu (grund: $grund, Stelle $stelleMs ms)',
    );
    final neu = AudioPlayer()..audioCache = FlameAudio.audioCache;
    await neu.setAudioContext(tonKontext());
    if (gen != _generation || _current != m) {
      await neu.dispose();
      return;
    }
    FlameAudio.bgm.audioPlayer = neu;
    unawaited(alt.dispose().catchError((Object _) {}));
    if (m != null) {
      _musikIst = _pausiert ? 0 : _musicVolume;
      await FlameAudio.bgm.play('music_${m.name}.wav', volume: _musikIst);
      if (_musikStelle > Duration.zero) {
        try {
          await neu.seek(_musikStelle);
        } catch (e) {
          debugPrint('Musik-Stelle setzen: $e'); // dann eben von vorn
        }
      }
      if (_pausiert) await FlameAudio.bgm.pause();
    }
  }

  /// Minigame offen: Musik ist pausiert (nicht beendet).
  bool _pausiert = false;

  @override
  void music(Music? m) {
    if (m == _current && !_pausiert) return;
    // Eine laufende Ein-/Ausblendung gehört zum alten Stück (R4-08).
    _rampe?.cancel();
    if (m != _current) _musikStelle = Duration.zero;
    _current = m;
    _pausiert = false;
    if (m == null) {
      unawaited(FlameAudio.bgm.stop());
      return;
    }
    _musikIst = _musicVolume;
    unawaited(
      FlameAudio.bgm
          .play('music_${m.name}.wav', volume: _musicVolume)
          .catchError((Object e) {
            debugPrint('Musik ${m.name}: $e');
            TonProtokoll.eintrag('Ton-Fehler', 'Musik ${m.name}: $e');
          }),
    );
  }

  @override
  void musikPause() {
    if (_pausiert || _current == null) return;
    _pausiert = true;
    // 300 ms linear ausblenden, danach pausieren (Position bleibt).
    _rampeStarten(
      0,
      danach: () {
        if (_pausiert) unawaited(FlameAudio.bgm.pause());
      },
    );
  }

  @override
  void musikWeiter() {
    if (!_pausiert) return;
    _pausiert = false;
    if (_current == null) return;
    // Dort weiterspielen, wo das Lied stand, und 300 ms einblenden.
    unawaited(
      FlameAudio.bgm.resume().catchError(
        (Object e) => debugPrint('Musik fortsetzen: $e'),
      ),
    );
    _rampeStarten(_musicVolume);
  }

  @override
  void lautstaerke({required double musik, required double effekte}) {
    _musicVolume = musik;
    _sfxVolume = effekte;
    // Im Minigame bleibt die Musik bei 0, bis sie wieder eingeblendet wird.
    if (!_pausiert) _rampeStarten(musik);
  }

  /// Fährt die laufende Musik in 300 ms linear auf [ziel] (ux-spec 6.2/8.2).
  void _rampeStarten(double ziel, {VoidCallback? danach}) {
    _rampe?.cancel();
    final start = _musikIst;
    if ((ziel - start).abs() < 0.001) {
      _setzeMusik(ziel);
      danach?.call();
      return;
    }
    final rampe = MusikRampe(von: start, nach: ziel);
    final uhr = Stopwatch()..start();
    _rampe = Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (uhr.elapsed >= rampe.dauer) {
        t.cancel();
        _setzeMusik(ziel);
        danach?.call();
      } else {
        _setzeMusik(rampe.wert(uhr.elapsed));
      }
    });
  }

  void _setzeMusik(double wert) {
    _musikIst = wert;
    // Laufende Musik sofort anpassen.
    unawaited(
      FlameAudio.bgm.audioPlayer
          .setVolume(wert)
          .catchError((Object e) => debugPrint('Lautstärke: $e')),
    );
  }
}

/// Low-Latency-Spieler melden kein Ende (SoundPool): Mit dem Standard-
/// Positionsabfrager würde jeder einmal gestartete Spieler bei jedem Frame
/// für immer die Position über den Plattformkanal erfragen (Fund B). Die
/// Position wird für Effekte nie gebraucht.
AudioPlayer _neuerEffektSpieler() {
  final player = AudioPlayer()..audioCache = FlameAudio.audioCache;
  player.positionUpdater = null;
  return player;
}

/// Legt einen Low-Latency-Spieler mit fest gesetzter Quelle an.
Future<TonSpieler> _neuerTon(Sound sound) async {
  final player = _neuerEffektSpieler();
  try {
    // Zuerst: kein Audio-Fokus (siehe audio_kontext.dart).
    await player.setAudioContext(tonKontext());
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setSource(AssetSource(sound.datei));
  } catch (_) {
    await player.dispose();
    rethrow;
  }
  return _AudioTon(player, sound.name);
}

class _AudioTon implements TonSpieler {
  _AudioTon(this._player, this._name);

  final AudioPlayer _player;
  final String _name;

  /// Ab dieser Dauer der drei Plattformaufrufe (stop, setVolume, resume)
  /// kommt ein Eintrag ins Ton-Protokoll: Android braucht dann auffällig
  /// lange (Hauptthread belegt).
  static const langsamMs = 40;

  @override
  Future<void> neuStarten(double lautstaerke) async {
    final uhr = Stopwatch()..start();
    await _player.stop();
    await _player.setVolume(lautstaerke);
    await _player.resume();
    if (uhr.elapsedMilliseconds >= langsamMs) {
      TonProtokoll.eintrag(
        'Ton-langsam',
        '$_name: Start brauchte ${uhr.elapsedMilliseconds} ms',
      );
    }
  }

  @override
  Future<void> freigeben() => _player.dispose();
}
