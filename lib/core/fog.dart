import 'dart:math';

/// Traumnebel: kriecht linear von unten nach oben. Erreicht er nach
/// [timeLimit] Sekunden die oberste Reihe, ist die Zeit um.
class Fog {
  Fog({required this.timeLimit, required this.height});

  final double timeLimit;
  final int height;
  double elapsed = 0;

  /// Vorderkante in Zellen-Einheiten. Startet unter Reihe 0 (bei -1).
  double get edge => height * elapsed / timeLimit - 1;

  double get remainingSeconds => max(0, timeLimit - elapsed);

  void update(double dt) => elapsed += dt;

  /// Lichtstoß der Mut-Taschenlampe.
  void pushBack(double seconds) => elapsed = max(0, elapsed - seconds);

  /// Hat der Nebel die Höhe [y] (Zellen-Einheiten) erreicht?
  bool covers(double y) => edge >= y;
}
