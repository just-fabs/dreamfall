import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ein Aufruf an das (nachgebildete) Android-Plugin `audioplayers`.
class KanalAufruf {
  KanalAufruf(this.nr, this.methode, this.spieler, this.args, this.fehler);

  /// Laufende Nummer (Reihenfolge der Aufrufe).
  final int nr;
  final String methode;
  final String? spieler;
  final Map<String, dynamic> args;

  /// Der Aufruf scheiterte (Spieler existiert nativ nicht mehr).
  final bool fehler;

  @override
  String toString() => '#$nr $methode($spieler${fehler ? ', FEHLER' : ''})';
}

/// Ersetzt die Plattform-Kanäle von `audioplayers`, damit die echten
/// Dart-Klassen (`AudioPlayer`, `FlameAudio`, …) ohne Gerät laufen und jeder
/// Aufruf an Android mitgeschrieben wird – so wie ihn das Plugin bekäme.
///
/// Nachgebildet ist genau das, was für diese Tests zählt:
/// * `setAudioContext` wird je Spieler mit seinem Audio-Fokus gemerkt
///   (`audioFocus` 0 = kein Fokus, 1 = `AUDIOFOCUS_GAIN`);
/// * ein Spieler, den Android verworfen hat ([nativeVerloren], `dispose`),
///   wirft bei jedem Aufruf, wie `getPlayer` im Plugin;
/// * `setSourceUrl` meldet danach „prepared“;
/// * **Quellwechsel wie im echten Plugin** (audioplayers_android 5.3.0,
///   `WrappedPlayer.kt:27-41`, `SoundPoolPlayer.kt:96-129`): Setzt man auf
///   einem bereits vorbereiteten Spieler eine **andere** Datei, bleibt die
///   alte Zuordnung stehen (`urlToPlayers` der alten URL räumt nur
///   `release`/`dispose` auf). Das Ergebnis im echten Plugin: falscher Ton,
///   30-s-Hänger, Dauerstille. Hier wird es in [quellwechsel] gezählt und
///   die alte Zuordnung in [zuordnung] belassen.
class AudioplayersKanal {
  AudioplayersKanal._();

  static const _methoden = MethodChannel('xyz.luan/audioplayers');
  static const _global = MethodChannel('xyz.luan/audioplayers.global');
  static const _globalEreignisse = EventChannel(
    'xyz.luan/audioplayers.global/events',
  );
  static const _pfade = MethodChannel('plugins.flutter.io/path_provider');

  final List<KanalAufruf> aufrufe = [];
  final List<String> angelegt = [];

  /// Antwort auf `getCurrentPosition` (null = keine Stelle bekannt).
  int? positionMs;
  final Set<String> _tot = {};

  /// Je Spieler alle Quellen, die das Plugin noch für ihn führt (wie
  /// `urlToPlayers`): `setSourceUrl` fügt hinzu und entfernt **nichts**,
  /// nur `release`/`dispose` leeren den Eintrag.
  final Map<String, List<String>> zuordnung = {};

  /// Jeder `setSourceUrl` mit anderer Datei auf einem schon vorbereiteten
  /// Spieler (`spieler: alt -> neu`). Im echten Plugin der Fehlerfall.
  final List<String> quellwechsel = [];

  /// Dateiname der aktuell gesetzten Quelle eines Spielers.
  String? quelleVon(String spieler) {
    final z = zuordnung[spieler];
    return z == null || z.isEmpty ? null : z.last.split('/').last;
  }

  final Map<String, MockStreamHandlerEventSink> _senken = {};

  /// Ein Ordner für alle Tests: der globale `AudioCache` merkt sich ihn.
  static final String _tempDir = Directory.systemTemp
      .createTempSync('df_kanal')
      .path;

  /// Setzt die Kanäle auf und baut sie am Testende wieder ab.
  static AudioplayersKanal installieren() {
    TestWidgetsFlutterBinding.ensureInitialized();
    final k = AudioplayersKanal._();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(_methoden, k._methode);
    m.setMockMethodCallHandler(_global, (_) async => 1);
    m.setMockStreamHandler(
      _globalEreignisse,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    m.setMockMethodCallHandler(_pfade, (_) async => _tempDir);
    addTearDown(() {
      m.setMockMethodCallHandler(_methoden, null);
      m.setMockMethodCallHandler(_global, null);
      m.setMockStreamHandler(_globalEreignisse, null);
      m.setMockMethodCallHandler(_pfade, null);
      for (final id in k.angelegt) {
        m.setMockStreamHandler(
          EventChannel('xyz.luan/audioplayers/events/$id'),
          null,
        );
      }
    });
    return k;
  }

  Future<Object?> _methode(MethodCall c) async {
    final args = Map<String, dynamic>.from((c.arguments as Map?) ?? const {});
    final id = args['playerId'] as String?;
    if (id == null) return null;
    final nr = aufrufe.length;
    if (c.method == 'create') {
      aufrufe.add(KanalAufruf(nr, c.method, id, args, false));
      angelegt.add(id);
      _tot.remove(id);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
            EventChannel('xyz.luan/audioplayers/events/$id'),
            MockStreamHandler.inline(onListen: (_, sink) => _senken[id] = sink),
          );
      return 1;
    }
    if (_tot.contains(id)) {
      aufrufe.add(KanalAufruf(nr, c.method, id, args, true));
      throw PlatformException(
        code: 'Unexpected AndroidAudioError',
        message:
            'Player has not yet been created or has already been '
            'disposed.',
      );
    }
    aufrufe.add(KanalAufruf(nr, c.method, id, args, false));
    switch (c.method) {
      case 'dispose':
        zuordnung.remove(id);
        _tot.add(id);
      case 'release':
        zuordnung.remove(id);
      case 'setSourceUrl':
        final url = args['url'] as String;
        final liste = zuordnung.putIfAbsent(id, () => []);
        if (liste.isNotEmpty && liste.last != url) {
          quellwechsel.add(
            '$id: ${liste.last.split('/').last} -> '
            '${url.split('/').last}',
          );
        }
        if (!liste.contains(url)) liste.add(url);
        Future<void>.delayed(const Duration(milliseconds: 3), () {
          _senken[id]?.success(<String, dynamic>{
            'event': 'audio.onPrepared',
            'value': true,
          });
        });
      case 'seek':
        Future<void>.delayed(const Duration(milliseconds: 3), () {
          _senken[id]?.success(<String, dynamic>{
            'event': 'audio.onSeekComplete',
            'value': true,
          });
        });
      case 'getCurrentPosition':
        return positionMs;
      case 'getDuration':
        return null;
    }
    return 1;
  }

  /// Android hat alle bisherigen nativen Spieler verworfen (z. B. nach dem
  /// Hintergrund). Neu angelegte Spieler funktionieren wieder.
  void nativeVerloren() => _tot.addAll(angelegt);

  /// Aufrufe der Methode [name] (optional nur eines Spielers).
  Iterable<KanalAufruf> von(String name, {String? spieler}) => aufrufe.where(
    (a) => a.methode == name && (spieler == null || a.spieler == spieler),
  );

  /// `audioFocus`-Werte aller `setAudioContext`-Aufrufe eines Spielers, in
  /// der Reihenfolge der Aufrufe.
  List<int> fokusWerte(String spieler) => [
    for (final a in von('setAudioContext', spieler: spieler))
      (a.args['audioFocus'] as num).toInt(),
  ];

  /// Gelungene `resume`-Aufrufe (= ein Ton wurde wirklich gestartet) nach
  /// Aufruf-Nummer [ab].
  List<KanalAufruf> gestartetNach(int ab) => [
    for (final a in von('resume'))
      if (a.nr >= ab && !a.fehler) a,
  ];

  /// Spieler, für die `dispose` aufgerufen wurde (auch wenn er schon tot war).
  Set<String> get freigegeben => {for (final a in von('dispose')) a.spieler!};

  /// Angelegte Spieler, die nie freigegeben wurden.
  List<String> get unfreigegeben => [
    for (final id in angelegt)
      if (!freigegeben.contains(id)) id,
  ];

  /// Nummer, die der nächste Aufruf bekommt.
  int get jetzt => aufrufe.length;
}
