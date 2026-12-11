import 'dart:collection';

import 'package:flutter/foundation.dart';

/// Ein Eintrag im Ton-Protokoll.
@immutable
class TonEreignis {
  const TonEreignis(this.ms, this.art, this.text);

  /// Millisekunden seit dem App-Start.
  final int ms;

  /// Tipp, Wertung, Vorspiel, Ton, Ton-langsam, Ton-Ersatz, Stimme,
  /// Lebenszyklus, Musik, Pointer, Spieler, Frames oder Fehler.
  final String art;
  final String text;

  @override
  String toString() =>
      '${ms.toString().padLeft(8)} ms  ${art.padRight(12)} $text';
}

/// Ringpuffer der letzten [kapazitaet] Ton-Ereignisse für das Eltern-Menü
/// („Ton-Protokoll“, D17): Tipps und ihre Wertung, Töne, Lebenszyklus,
/// Fehler. Nur im Speicher: kein Netzwerk, keine Speicherung über den
/// Neustart, keine Namen oder Profildaten.
abstract final class TonProtokoll {
  static const kapazitaet = 600;

  static final Queue<TonEreignis> _puffer = Queue<TonEreignis>();
  static final Stopwatch _uhr = Stopwatch()..start();

  /// Zählt jeden neuen Eintrag, damit die Anzeige mithören kann.
  static final ValueNotifier<int> aenderungen = ValueNotifier<int>(0);

  /// Für Tests: eigene Uhr (ms).
  @visibleForTesting
  static int Function()? uhrFuerTest;

  static int get _jetzt => uhrFuerTest?.call() ?? _uhr.elapsedMilliseconds;

  /// Millisekunden seit dem App-Start (für die Frame-Statistik).
  static int get jetztMs => _jetzt;

  static void eintrag(String art, String text) {
    _puffer.addLast(TonEreignis(_jetzt, art, text));
    while (_puffer.length > kapazitaet) {
      _puffer.removeFirst();
    }
    aenderungen.value++;
  }

  static List<TonEreignis> get ereignisse => List.unmodifiable(_puffer);

  static void leeren() {
    _puffer.clear();
    aenderungen.value++;
  }

  /// Alles als Text zum Kopieren und Verschicken (älteste zuerst).
  static String alsText({String version = ''}) {
    final b = StringBuffer('Dreamfall Ton-Protokoll');
    if (version.isNotEmpty) b.write(' $version');
    b.writeln(' – ${_puffer.length} Einträge, Zeit in ms seit App-Start');
    for (final e in _puffer) {
      b.writeln(e);
    }
    return b.toString();
  }
}
