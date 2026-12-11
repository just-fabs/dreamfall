// Auto-Abspielen auf Kinder-Screens (ux-spec 6.2): einmal je Eintritt, 500 ms
// nach dem Erscheinen. Der Wrapper hält Timer und Aufräumen an einer Stelle,
// damit die Screens selbst zustandslos bleiben können.

import 'dart:async';

import 'package:dreamfall/audio/sprache.dart';
import 'package:flutter/widgets.dart';

/// Zählt, wann zuletzt **von Hand** gesprochen wurde (Vorlese-Knopf).
///
/// B18: Tippt das Kind in den ersten 500 ms auf den Lautsprecher, lief der
/// Auto-Timer trotzdem weiter und startete die Zeile ein zweites Mal. Ein
/// Auto-Timer merkt sich deshalb beim Anlegen den [stand] und verwirft sich,
/// wenn inzwischen von Hand gesprochen wurde (Spec 6.2: Doppeltipp innerhalb
/// 1 s startet nicht neu).
abstract final class AutoVorlesenTakt {
  static int _stand = 0;

  /// Stand beim Anlegen eines Auto-Timers.
  static int get stand => _stand;

  /// Der Vorlese-Knopf hat gerade selbst gesprochen.
  static void manuellGestartet() => _stand++;

  /// Nur für Tests: Zähler zurücksetzen.
  static void zuruecksetzen() => _stand = 0;
}

/// Spricht [sprechen] 500 ms nach dem Einbau von selbst.
///
/// - [einmalId]: Begrüßungstexte laufen nur einmal je App-Start von selbst
///   (`Sprache.einmalJeStart`); danach nur per Vorlese-Knopf.
/// - [stoppBeimVerlassen]: Beim Verlassen des Screens bricht die Stimme ab,
///   sofern dieser Screen sie gestartet hat.
/// - Ein neuer Schlüssel ([key]) lässt den Screen von vorn „eintreten“.
class AutoVorlesen extends StatefulWidget {
  const AutoVorlesen({
    super.key,
    required this.sprechen,
    required this.child,
    this.einmalId,
    this.stoppBeimVerlassen = true,
  });

  final VoidCallback sprechen;
  final Widget child;
  final String? einmalId;
  final bool stoppBeimVerlassen;

  @override
  State<AutoVorlesen> createState() => _AutoVorlesenState();
}

class _AutoVorlesenState extends State<AutoVorlesen> {
  Timer? _timer;
  bool _gesprochen = false;

  @override
  void initState() {
    super.initState();
    // B18: Stand beim Anlegen merken; ein manueller Tipp entwertet den Timer.
    final takt = AutoVorlesenTakt.stand;
    _timer = Timer(Sprache.autoVerzoegerung, () {
      if (!mounted) return;
      if (takt != AutoVorlesenTakt.stand) return; // schon von Hand gesprochen
      final id = widget.einmalId;
      if (Sprache.stumm) return;
      if (id != null && !Sprache.einmalJeStart(id)) return;
      _gesprochen = true;
      widget.sprechen();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_gesprochen && widget.stoppBeimVerlassen) Sprache.stopp();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Für Screens, die schon einen eigenen State haben (Bildfolgen, Karten):
/// [autoSprechen] spricht 500 ms später, ein neuer Aufruf ersetzt den
/// wartenden; [autoAbbrechen] verwirft ihn (z. B. wenn das Kind vorher tippt).
/// Beim Verlassen bricht die Stimme ab, sofern dieser Screen sie gestartet hat.
mixin AutoSprechen<T extends StatefulWidget> on State<T> {
  Timer? _autoTimer;
  bool _hatGesprochen = false;

  /// Soll die Stimme beim Verlassen des Screens abbrechen? (Bei Karten, deren
  /// letzter Satz über das Schließen hinaus laufen darf: `false`.)
  bool get stoppBeimVerlassen => true;

  void autoSprechen(VoidCallback sprechen) {
    _autoTimer?.cancel();
    // B18: ein Tipp auf den Vorlese-Knopf in den ersten 500 ms entwertet ihn.
    final takt = AutoVorlesenTakt.stand;
    _autoTimer = Timer(Sprache.autoVerzoegerung, () {
      if (!mounted) return;
      if (takt != AutoVorlesenTakt.stand) return;
      _hatGesprochen = true;
      sprechen();
    });
  }

  void autoAbbrechen() => _autoTimer?.cancel();

  /// Hat dieser Screen schon gesprochen? (Der Vorlese-Knopf zählt nicht.)
  void merkeGesprochen() => _hatGesprochen = true;

  @override
  void dispose() {
    _autoTimer?.cancel();
    if (_hatGesprochen && stoppBeimVerlassen) Sprache.stopp();
    super.dispose();
  }
}
