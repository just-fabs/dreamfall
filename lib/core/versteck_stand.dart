import 'package:dreamfall/maze/maze.dart';

/// Grummels Versteck in einem laufenden Level (UX-Spec 11.4), mit seiner Uhr.
/// Die Zeichnung liest hier nur ab: Grummel sitzt immer an genau einer
/// Stelle, an der Nebelkante oder im Versteck.
class VersteckStand {
  VersteckStand(this.platz);

  /// Zelle des Verstecks, `null`, wenn das Level keines hat.
  final Cell? platz;

  /// So lange taucht er an der Nebelkante ab, wenn das Kind sie sieht.
  static const tauchMs = 400.0;

  double? _ms;
  bool _taucht = false;
  bool _vorbei = false;

  /// Spielzeit seit Beginn in ms. Steht bei Pause, Atemkarte und im Rätsel.
  double get ms => _ms ?? 0;

  /// Er versteckt sich gerade, das Abtauchen zählt mit.
  bool get aktiv => _ms != null && !_vorbei;

  /// Er sinkt an der Nebelkante in den Nebel. Im Versteck ist noch niemand.
  bool get tauchtAb => aktiv && _taucht && ms < tauchMs;

  /// Er sitzt im Versteck, an der Nebelkante ist nur Nebel.
  bool get lugt => aktiv && !tauchtAb;

  /// Beginnt das Versteckspiel, höchstens einmal je Durchgang. Ohne
  /// [abtauchen] sitzt er sofort im Versteck.
  void beginne({required bool abtauchen}) {
    if (platz == null || _ms != null) return;
    _ms = 0;
    _taucht = abtauchen;
  }

  void weiter(double ms) {
    if (aktiv) _ms = this.ms + ms;
  }

  /// Er sitzt wieder an der Nebelkante.
  void beende() => _vorbei = _ms != null;
}
