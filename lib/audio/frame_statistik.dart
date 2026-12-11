import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flutter/scheduler.dart';

/// Frame-Statistik fürs Ton-Protokoll (D18): alle [fensterMs] eine Zeile mit
/// Zahl der Frames, längstem Frame und Zahl der Frames über [knappMs] und über [langsamMs].
/// Zeigt am Gerät, ob die Oberfläche unter Last (z. B. Plattform-Aufrufe der
/// Ton-Spieler) ruckelt. Nur Zahlen, nichts wird gespeichert oder gesendet.
abstract final class FrameStatistik {
  static const fensterMs = 10000;
  static const langsamMs = 32;

  /// Auf 120-Hz-Geräten schon ein verpasster Frame (R6-08).
  static const knappMs = 16;

  static bool _laeuft = false;
  static int? _fensterStart;
  static int _n = 0;
  static int _laengster = 0;
  static int _langsam = 0;
  static int _knapp = 0;

  /// Hängt sich einmal an die Frame-Zeiten der Engine.
  static void starten() {
    if (_laeuft) return;
    _laeuft = true;
    SchedulerBinding.instance.addTimingsCallback(_beiTimings);
  }

  static void _beiTimings(List<FrameTiming> timings) =>
      aufnehmen([for (final t in timings) t.totalSpan]);

  /// Nimmt Frame-Dauern auf; schreibt die Zeile, wenn das Fenster um ist.
  static void aufnehmen(Iterable<Duration> dauern) {
    final jetzt = TonProtokoll.jetztMs;
    _fensterStart ??= jetzt;
    for (final d in dauern) {
      final ms = d.inMilliseconds;
      _n++;
      if (ms > _laengster) _laengster = ms;
      if (ms > knappMs) _knapp++;
      if (ms > langsamMs) _langsam++;
    }
    if (jetzt - _fensterStart! >= fensterMs && _n > 0) {
      TonProtokoll.eintrag(
        'Frames',
        'n=$_n längster=$_laengster ms über${knappMs}ms=$_knapp '
            'über${langsamMs}ms=$_langsam '
            '(${((jetzt - _fensterStart!) / 1000).round()} s)',
      );
      _fensterStart = jetzt;
      _n = 0;
      _laengster = 0;
      _langsam = 0;
      _knapp = 0;
    }
  }

  /// Für Tests: Zähler und Fenster leeren.
  static void zuruecksetzen() {
    _fensterStart = null;
    _n = 0;
    _laengster = 0;
    _langsam = 0;
    _knapp = 0;
  }
}
