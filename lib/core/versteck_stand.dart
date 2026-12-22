import 'package:dreamfall/maze/maze.dart';

/// Was bei einem Schritt der Versteck-Uhr fällig wurde.
typedef VersteckSchritt = ({bool licht});

/// Grummels Versteck in einem laufenden Level (UX-Spec 11.4), mit seiner Uhr.
/// Die Zeichnung liest hier nur ab: Grummel sitzt immer an genau einer
/// Stelle, an der Nebelkante oder im Versteck.
class VersteckStand {
  VersteckStand(this.platz);

  /// Zelle des Verstecks, `null`, wenn das Level keines hat.
  final Cell? platz;

  /// So lange taucht er an der Nebelkante ab, wenn das Kind sie sieht.
  static const tauchMs = 400.0;

  /// Finden: Er schrumpft, der Nebel weicht.
  static const lichtMs = 500.0;

  /// Er ist nur noch ein Wölkchen.
  static const wolkeMs = 1100.0;

  /// Er sitzt wieder an der Nebelkante.
  static const fundEndeMs = 1700.0;

  double? _ms;
  double? _fundMs;
  bool _taucht = false;
  bool _vorbei = false;
  bool _geschrumpft = false;

  /// Spielzeit seit Beginn in ms. Steht bei Pause, Atemkarte und im Rätsel.
  double get ms => _ms ?? 0;

  /// Spielzeit seit dem Finden in ms.
  double get fundMs => _fundMs ?? 0;

  /// Das Versteckspiel hat in diesem Durchgang schon begonnen.
  bool get begonnen => _ms != null;

  /// Er versteckt sich gerade oder wird gefunden, das Abtauchen zählt mit.
  /// So lange ist seine Zelle nicht begehbar.
  bool get aktiv => begonnen && !_vorbei;

  /// Er sinkt an der Nebelkante in den Nebel. Im Versteck ist noch niemand.
  bool get tauchtAb => aktiv && _taucht && ms < tauchMs;

  /// An der Nebelkante ist nur Nebel.
  bool get wegVonDerKante => aktiv && !tauchtAb;

  /// Er lugt aus dem Versteck und ist noch nicht gefunden.
  bool get lugt => wegVonDerKante && !gefunden;

  /// Das Kind hat ihn gefunden. Bleibt bis zum Ende des Durchgangs.
  bool get gefunden => _fundMs != null;

  /// Die Phasen nach dem Finden laufen.
  bool get fundLaeuft => aktiv && gefunden;

  /// Er ist nach dem Finden kleiner, bis zum Ende des Durchgangs.
  bool get geschrumpft => _geschrumpft;

  /// Beginnt das Versteckspiel, höchstens einmal je Durchgang. Ohne
  /// [abtauchen] sitzt er sofort im Versteck.
  void beginne({required bool abtauchen}) {
    if (platz == null || begonnen) return;
    _ms = 0;
    _taucht = abtauchen;
  }

  /// Das Kind findet ihn. Gibt `true` zurück, wenn das neu ist. Taucht er
  /// noch ab, ist er sofort im Versteck.
  bool finde() {
    if (!aktiv || gefunden) return false;
    _fundMs = 0;
    _taucht = false;
    return true;
  }

  /// Lässt die Uhr [ms] weiterlaufen. `licht` kommt genau einmal, auch bei
  /// großen Schritten. [ruhig]: „Animationen entfernen“, dann sitzt er nach
  /// Phase 1 sofort wieder an der Nebelkante.
  VersteckSchritt weiter(double ms, {bool ruhig = false}) {
    if (!aktiv) return (licht: false);
    _ms = this.ms + ms;
    if (!gefunden) return (licht: false);
    final fund = _fundMs = fundMs + ms;
    if (fund >= (ruhig ? lichtMs : fundEndeMs)) _vorbei = true;
    return (licht: fund >= lichtMs && _schrumpfe());
  }

  /// Er sitzt sofort wieder an der Nebelkante. Hat das Kind ihn schon
  /// gefunden, ist er dort auch schon kleiner; `licht` ist dann `true`, wenn
  /// der Nebel dafür noch nicht gewichen ist.
  VersteckSchritt beende() {
    final laeuft = fundLaeuft;
    _vorbei = begonnen;
    return (licht: laeuft && _schrumpfe());
  }

  bool _schrumpfe() {
    if (_geschrumpft) return false;
    return _geschrumpft = true;
  }
}
