import 'dart:async';

import 'package:dreamfall/audio/sprache.dart';
import 'package:flutter_test/flutter_test.dart';

/// Länge der Clips in ms (gemessen), alle übrigen dauern [_sonst].
const clipMs = {
  'level_laterne': 4320,
  'level_schaf_tor': 5304,
  'level_schaf_tuer': 5376,
  'level_schaf_bett': 4488,
  'versteck_start': 1296,
  'versteck_gefunden': 3864,
  'versteck_gefunden_kurz': 768,
  'name_grummel': 648,
  'lob_1': 1128,
  'lob_ohne_hilfe': 3960,
  'level_tor_auf': 3816,
  'level_tor_zu': 6192,
  'eingeholt_hihi': 672,
  'eingeholt': 4728,
};
const _sonst = 2000;

/// Ein gespielter Clip auf der Uhr des Tests.
class Clip {
  Clip(this.id, this.von);

  final String id;
  final DateTime von;

  /// Ende, `null` solange er läuft.
  DateTime? bis;

  /// Vor seinem Ende angehalten.
  bool abgebrochen = false;

  @override
  String toString() => abgebrochen ? '$id (abgebrochen)' : id;
}

/// Abspieler für die echte [GeraeteStimme], in dem jeder Clip so lange dauert
/// wie auf dem Gerät. Er schreibt mit, was wirklich zu hören war.
class SprechSpieler implements SprachSpieler {
  SprechSpieler(this._tester);

  final WidgetTester _tester;
  final List<Clip> clips = [];

  /// Ein Clip begann, während ein anderer noch lief.
  bool zugleich = false;
  Completer<void> _ende = Completer()..complete();
  Timer? _timer;

  DateTime get jetzt => _tester.binding.clock.now();
  List<String> get ids => [for (final c in clips) c.id];
  Clip clip(String id) => clips.singleWhere((c) => c.id == id);

  /// Pause in ms zwischen dem Ende von [a] und dem Anfang von [b].
  int pause(String a, String b) =>
      clip(b).von.difference(clip(a).bis!).inMilliseconds;

  void _fertig({required bool abgebrochen}) {
    _timer?.cancel();
    if (_ende.isCompleted) return;
    clips.last
      ..bis = jetzt
      ..abgebrochen = abgebrochen;
    _ende.complete();
  }

  @override
  Future<void> stop() async => _fertig(abgebrochen: true);

  @override
  Future<void> setVolume(double wert) async {}

  @override
  Future<void> play(String pfad) async {
    if (!_ende.isCompleted) zugleich = true;
    final id = pfad.split('/').last.split('.').first;
    clips.add(Clip(id, jetzt));
    _ende = Completer();
    _timer = Timer(
      Duration(milliseconds: clipMs[id] ?? _sonst),
      () => _fertig(abgebrochen: false),
    );
  }

  @override
  Future<void> ende() => _ende.future;
}
