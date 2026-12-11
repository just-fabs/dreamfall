import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flutter/widgets.dart';

/// Trefferfläche, die beim **Aufsetzen** des Fingers auslöst (Pointer-Down),
/// nicht beim Abheben (D18 / Fund A).
///
/// Ein `GestureDetector.onTap` feuert erst beim Abheben und verwirft den
/// Tipp ohne Rückmeldung, sobald der Finger weiter als der Touch-Slop
/// (Android: typisch 8 dp) rutscht; bei zwei Fingern entscheidet die
/// Reihenfolge des Abhebens. Für Tempo-Tasten (Spieluhr) ist das falsch:
/// Hier zählt jeder Pointer genau einmal, in der Reihenfolge des Aufsetzens,
/// und Rutschen verwirft nichts.
///
/// Das Ton-Protokoll bekommt je Pointer eine `down`- und eine `up`-Zeile
/// mit dem zurückgelegten Weg in dp (Ereignis-Positionen sind logische
/// Pixel), damit „Tipp verloren“ von „vertippt“ unterscheidbar ist.
class AufsetzFlaeche extends StatefulWidget {
  const AufsetzFlaeche({
    super.key,
    required this.name,
    required this.beimAufsetzen,
    this.semantikLabel,
    this.child,
  });

  /// Kurzname fürs Protokoll, z. B. `pad=2`.
  final String name;

  /// Genau einmal je Pointer, sofort beim Aufsetzen.
  final VoidCallback beimAufsetzen;

  /// Vorlese-Text der Taste für TalkBack (R6-05), z. B. `Ton 2 von 4`.
  final String? semantikLabel;
  final Widget? child;

  @override
  State<AufsetzFlaeche> createState() => _AufsetzFlaecheState();
}

class _AufsetzFlaecheState extends State<AufsetzFlaeche> {
  final Map<int, Offset> _start = {};

  double _weg(PointerEvent e) {
    final von = _start.remove(e.pointer);
    return von == null ? 0 : (e.position - von).distance;
  }

  void _ende(String art, PointerEvent e) {
    TonProtokoll.eintrag(
      'Pointer',
      '$art id=${e.pointer} ${widget.name} '
          'weg=${_weg(e).toStringAsFixed(1)} dp',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semantikLabel,
      onTap: widget.beimAufsetzen,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          _start[e.pointer] = e.position;
          TonProtokoll.eintrag(
            'Pointer',
            'down id=${e.pointer} ${widget.name}',
          );
          widget.beimAufsetzen();
        },
        onPointerUp: (e) => _ende('up', e),
        onPointerCancel: (e) => _ende('cancel', e),
        child: widget.child ?? const SizedBox.expand(),
      ),
    );
  }
}
