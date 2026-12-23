import 'dart:math';

/// Der zuletzt gelaufene Weg der Figur als Folge von Punkten. Wer ihr folgt,
/// steht in einem festen Abstand, gemessen entlang dieses Wegs. Die Einheit
/// (Felder oder Pixel) bestimmt, wer die Punkte einträgt.
///
/// Zwischen zwei Punkten gilt die gerade Linie. Damit keine Ecke geschnitten
/// wird, müssen die Zellmitten eigens eingetragen werden.
class SpurVerlauf {
  SpurVerlauf({required this.behalten, this.mindestSchritt = 0});

  /// So viel Weg bleibt mindestens erhalten.
  final double behalten;

  /// Kürzere Schritte werden nicht eingetragen.
  final double mindestSchritt;

  /// Punkt und Weglänge seit dem ersten Punkt.
  final List<(Point<double>, double)> _punkte = [];

  /// Gesamter Weg bis zum letzten Punkt.
  double get laenge => _punkte.isEmpty ? 0 : _punkte.last.$2;

  /// Trägt den nächsten Punkt ein.
  void weiter(Point<double> p) {
    if (_punkte.isEmpty) {
      _punkte.add((p, 0));
      return;
    }
    final d = p.distanceTo(_punkte.last.$1);
    if (d == 0 || d < mindestSchritt) return;
    _punkte.add((p, laenge + d));
    while (laenge - _punkte[1].$2 >= behalten) {
      _punkte.removeAt(0);
    }
  }

  /// Die Stelle [abstand] hinter dem letzten Punkt, `null`, wenn der Weg noch
  /// nicht so lang ist.
  Point<double>? hinter(double abstand) {
    if (_punkte.isEmpty) return null;
    if (abstand <= 0) return _punkte.last.$1;
    var rest = abstand;
    for (var i = _punkte.length - 1; i > 0; i--) {
      final von = _punkte[i].$1;
      final strecke = von - _punkte[i - 1].$1;
      final laenge = strecke.magnitude;
      if (laenge >= rest) return von - strecke * (rest / laenge);
      rest -= laenge;
    }
    return null;
  }

  /// Der größte Abstand bis [hoechstens], bei dem die Spur mindestens auf der
  /// Höhe [y] liegt, 0, wenn es keinen gibt.
  double abstandAbHoehe(double hoechstens, double y) {
    var best = 0.0, bis = 0.0;
    for (var i = _punkte.length - 1; i > 0 && bis < hoechstens; i--) {
      final von = _punkte[i].$1, strecke = von - _punkte[i - 1].$1;
      final laenge = strecke.magnitude;
      final stueck = min(laenge, hoechstens - bis);
      final ende = von.y - strecke.y * stueck / laenge;
      if (ende >= y - 1e-9) {
        best = bis + stueck;
      } else if (von.y >= y) {
        best = bis + laenge * (von.y - y) / strecke.y;
      }
      bis += laenge;
    }
    return best;
  }
}
