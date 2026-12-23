import 'package:dreamfall/core/aufgaben_plaetze.dart';
import 'package:dreamfall/core/fog.dart';

/// Zustand einer Wege-Laterne (UX-Spec 11.3).
enum LaternenZustand {
  aus,

  /// Angezündet, der Nebel ist noch nicht da.
  brennt,

  /// Der Nebel steht an der Haltelinie.
  haelt,

  /// Die letzten 600 ms des Halts. Der Nebel steht noch.
  gluehtAus,

  /// Der Halt ist verbraucht. Die Laterne wirkt nicht mehr.
  glimmt,
}

/// Eine Laterne in einem laufenden Level, mit allen Uhren. Die Zeichnung
/// liest hier nur ab.
class LaternenStand {
  LaternenStand._(this.laterne, this._fog);

  final Laterne laterne;
  final Fog _fog;
  NebelHalt? _halt;

  /// Dauer von „glüht aus“ in Sekunden.
  static const gluehenSekunden = 0.6;

  /// Spielzeit seit dem Anzünden in ms, `null` solange die Laterne aus ist.
  /// Steht bei Pause, Atemkarte, Erklärung und im Rätsel.
  double? get anMs => _anMs;
  double? _anMs;

  /// Spielzeit seit Beginn des laufenden Halts in ms, für die Animation.
  /// Steht wie [anMs] auch im Rätsel, [haltRest] läuft dort weiter.
  double get haltMs => _haltMs;
  double _haltMs = 0;

  /// Rest der Haltezeit in Sekunden (0, solange die Laterne aus ist).
  double get haltRest => _halt?.rest ?? 0;

  LaternenZustand get zustand {
    final h = _halt;
    if (h == null) return LaternenZustand.aus;
    if (h.rest <= 0) return LaternenZustand.glimmt;
    if (!identical(_fog.halt, h)) return LaternenZustand.brennt;
    return h.rest <= gluehenSekunden
        ? LaternenZustand.gluehtAus
        : LaternenZustand.haelt;
  }

  /// Steht der Nebel gerade an dieser Laterne?
  bool get haeltNebel => switch (zustand) {
    LaternenZustand.haelt || LaternenZustand.gluehtAus => true,
    _ => false,
  };
}

/// Alle Laternen eines Durchgangs: anzünden und Uhren stellen.
class LaternenWache {
  LaternenWache(List<Laterne> laternen, this._fog)
    : staende = List.unmodifiable([
        for (final l in laternen) LaternenStand._(l, _fog),
      ]);

  /// So nah muss die Figurmitte der Kreuzungsmitte kommen, in Feldern (6 px).
  static const reichweite = 6 / 32;

  /// So weit liegt die Haltelinie unter der Kreuzungsmitte, in Feldern. Mit
  /// den 4 px, um die der Nebel tiefer gezeichnet wird, sind das 24 px.
  static const haltAbstand = 0.625;

  /// Von unten nach oben, wie im Plan.
  final List<LaternenStand> staende;
  final Fog _fog;

  /// Haltezeit je Laterne in Sekunden.
  double get haltDauer => 0.5 * _fog.reihenzeit;

  /// Zündet jede dunkle Laterne an, deren Kreuzung die Figur in ([x], [y])
  /// erreicht hat, und gibt sie zurück. Unter dem Nebel geht es nicht.
  List<LaternenStand> anzuenden(double x, double y) {
    final neu = <LaternenStand>[];
    for (final s in staende) {
      final k = s.laterne.kreuzung;
      final dx = x - k.x, dy = y - k.y;
      if (s._halt != null ||
          dx * dx + dy * dy > reichweite * reichweite + 1e-9 ||
          _fog.covers(k.y.toDouble())) {
        continue;
      }
      // Steht der Nebel schon über der Haltelinie, hält er sofort.
      s._halt = _fog.halteBei(k.y - haltAbstand, haltDauer);
      s._anMs = 0;
      neu.add(s);
    }
    return neu;
  }

  /// Lässt die Uhren der Animationen [ms] weiterlaufen.
  void uhrenWeiter(double ms) {
    for (final s in staende) {
      final an = s._anMs;
      if (an != null) s._anMs = an + ms;
      s._haltMs = s.haeltNebel ? s._haltMs + ms : 0;
    }
  }
}
