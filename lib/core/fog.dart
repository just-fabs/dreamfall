import 'dart:math';

/// Ein Halt des Nebels: Steht seine Uhr auf [zeit], bleibt sie dort, bis
/// [rest] verbraucht ist.
class NebelHalt {
  NebelHalt._(this.zeit, this.dauer) : _rest = dauer;

  /// Stand von [Fog.elapsed], an dem der Nebel stehen bleibt.
  final double zeit;

  /// Ganze Haltezeit in Sekunden.
  final double dauer;

  /// Was davon noch übrig ist.
  double get rest => _rest;
  double _rest;
}

/// Traumnebel: kriecht linear von unten nach oben. Erreicht er nach
/// [timeLimit] Sekunden die oberste Reihe, ist die Zeit um. An jedem
/// [NebelHalt] bleibt er einmal stehen.
class Fog {
  Fog({required this.timeLimit, required this.height});

  final double timeLimit;
  final int height;
  double elapsed = 0;

  final List<NebelHalt> _halte = [];

  /// Vorderkante in Zellen-Einheiten. Startet unter Reihe 0 (bei -1).
  double get edge => height * elapsed / timeLimit - 1;

  double get remainingSeconds => max(0, timeLimit - elapsed);

  /// So lange braucht der Nebel für eine Zellreihe, in Sekunden.
  double get reihenzeit => timeLimit / height;

  /// Lässt den Nebel [dauer] Sekunden stehen, sobald seine Kante [kante]
  /// erreicht. Ist er schon weiter, steht er ab sofort.
  NebelHalt halteBei(double kante, double dauer) {
    final neu = NebelHalt._(
      max(elapsed, (kante + 1) * timeLimit / height),
      dauer,
    );
    _halte.add(neu);
    return neu;
  }

  /// Der Halt, an dem der Nebel gerade steht, sonst `null`.
  NebelHalt? get halt {
    final h = _naechster;
    return h != null && h.zeit == elapsed ? h : null;
  }

  /// Der nächste offene Halt vor dem Nebel. Nach einem Lichtstoß kann das
  /// einer sein, der erst zum Teil verbraucht ist.
  NebelHalt? get _naechster {
    NebelHalt? erster;
    for (final h in _halte) {
      if (h._rest <= 0 || h.zeit < elapsed) continue;
      if (erster == null || h.zeit < erster.zeit) erster = h;
    }
    return erster;
  }

  /// Lässt [dt] Sekunden vergehen. Auch ein großer Schritt überspringt
  /// keinen Halt: Der Nebel läuft bis dorthin, wartet und läuft weiter.
  void update(double dt) {
    var offen = dt;
    while (offen > 0) {
      final h = _naechster;
      if (h == null || elapsed + offen < h.zeit) {
        elapsed += offen;
        return;
      }
      offen -= h.zeit - elapsed;
      elapsed = h.zeit;
      final verbraucht = min(max(0.0, offen), h._rest);
      offen -= verbraucht;
      h._rest -= verbraucht;
      // Rundungsrest vieler kleiner Schritte.
      if (h._rest < 1e-9) h._rest = 0;
    }
  }

  /// Lichtstoß der Mut-Taschenlampe. Offene Halte behalten ihren Rest.
  void pushBack(double seconds) => elapsed = max(0, elapsed - seconds);

  /// Hat der Nebel die Höhe [y] (Zellen-Einheiten) erreicht?
  bool covers(double y) => edge >= y;
}
