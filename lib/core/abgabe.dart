/// Was bei einem Schritt der Abgabe-Uhr fällig wurde.
typedef AbgabeSchritt = ({int sterne, bool licht});

/// Eine Abgabe am Tor (UX-Spec 11.2, Tabelle „Abgabe am Tor“): die Uhr und
/// ihr Zeitplan in ms. t = 0 ist der Moment, in dem die Figur das Tor-Feld
/// verlässt. Schäfchen und Sterne zählen ab 1.
class Abgabe {
  Abgabe(this.anzahl);

  /// So viele Schäfchen gehen ins Bett.
  final int anzahl;

  /// Spielzeit seit der Abgabe.
  double get ms => _ms;
  double _ms = 0;

  /// Schäfchen [k] hüpft von seinem Platz in der Kette ab.
  static double absprungMs(int k) => 120.0 * k;
  static const sprungMs = 300.0;

  /// Über Schäfchen [k] springt sein Stern hoch.
  static double sternMs(int k) => 400 + 150.0 * k;
  static const zzzMs = 700.0;

  /// Lichtstoß: Der Nebel weicht, die Sterne fliegen los.
  static const lichtMs = 900.0;
  static const lichtHalbMs = 1200.0;
  static const endeMs = 1500.0;

  /// Lässt die Uhr [ms] weiterlaufen. Jeder Stern und der Lichtstoß werden
  /// genau einmal gemeldet, auch bei großen Schritten.
  AbgabeSchritt weiter(double ms) {
    final vorher = _ms;
    _ms += ms;
    bool jetzt(double t) => vorher < t && _ms >= t;
    var sterne = 0;
    for (var k = 1; k <= anzahl; k++) {
      if (jetzt(sternMs(k))) sterne++;
    }
    return (sterne: sterne, licht: jetzt(lichtMs));
  }
}
