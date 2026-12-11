// Regeln, WANN gesprochen wird (ux-spec 6.2). Reine Logik ohne Flutter, damit
// sie sich ohne Gerät testen lässt.

import 'dart:math';

import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/level_session.dart' show LevelSession;

/// Lob am Rätsel-Ende: zufällig aus `lob_1…6`, nie zweimal dasselbe direkt
/// hintereinander (Spec 6.5.5).
class LobWaehler {
  LobWaehler([Random? rng]) : _rng = rng ?? Random();

  final Random _rng;
  int? _letztes;

  static const ids = [
    VoiceLine.lob1,
    VoiceLine.lob2,
    VoiceLine.lob3,
    VoiceLine.lob4,
    VoiceLine.lob5,
    VoiceLine.lob6,
  ];

  /// Gemeinsamer Wähler für die ganze App (damit die Folge über Rätsel
  /// hinweg gilt).
  static LobWaehler geteilt = LobWaehler();

  String naechstes() {
    var i = _rng.nextInt(ids.length);
    if (i == _letztes) i = (i + 1 + _rng.nextInt(ids.length - 1)) % ids.length;
    _letztes = i;
    return ids[i];
  }
}

/// Fehler-Feedback im Rätsel (Spec 6.2): Sprache erst ab dem 2. Fehler in
/// Folge, höchstens alle 8 s, reihum `fehler_1…3`, ab dem 3. Fehler in Folge
/// `fehler_4`. Der sanfte `wrong`-Effekt gehört nicht hierher: er kommt bei
/// jedem Fehler.
class FehlerRegel {
  /// Mindestabstand zwischen zwei gesprochenen Fehler-Sätzen (Sekunden).
  static const abstandSekunden = 8.0;

  /// Reihum-Zähler für `fehler_1…3`, über Rätsel hinweg.
  static int _reihum = 0;

  /// Für Tests.
  static void zuruecksetzen() => _reihum = 0;

  int _folge = 0;
  double? _zuletzt;

  /// Fehler in Folge (zählt seit dem letzten richtigen Tipp).
  int get folge => _folge;

  /// Ein richtiger Tipp beendet die Fehlerfolge.
  void richtig() => _folge = 0;

  /// Ein Fehler zur Zeit [jetzt] (Sekunden). Liefert die Zeile, die
  /// gesprochen werden soll, oder `null` (still bleiben).
  String? fehler(double jetzt) {
    _folge++;
    if (_folge < 2) return null;
    final zuletzt = _zuletzt;
    if (zuletzt != null && jetzt - zuletzt < abstandSekunden) return null;
    _zuletzt = jetzt;
    if (_folge >= 3) return VoiceLine.fehler4;
    const reihe = [VoiceLine.fehler1, VoiceLine.fehler2, VoiceLine.fehler3];
    return reihe[_reihum++ % reihe.length];
  }
}

/// Level-Hinweise (Spec 6.2/6.5.3).
enum LevelHinweis { start, nebel, tuer }

/// Wie viele Level pro Profil Hinweise bekommen (Zähler `hinweiseGesehen`).
const levelHinweiseMax = 3;

/// Darf [hinweis] in [level] gesprochen werden? Nur in den ersten
/// [levelHinweiseMax] Leveln des Profils; `level_start` und `level_nebel`
/// nur in Level 1–2, `level_tuer` in Level 1–3.
bool levelHinweisErlaubt(
  LevelHinweis hinweis, {
  required int level,
  required int hinweiseGesehen,
}) {
  if (hinweiseGesehen >= levelHinweiseMax) return false;
  return switch (hinweis) {
    LevelHinweis.start || LevelHinweis.nebel => level <= 2,
    LevelHinweis.tuer => level <= 3,
  };
}

/// Zeile zum Hinweis.
String levelHinweisId(LevelHinweis h) => switch (h) {
  LevelHinweis.start => VoiceLine.levelStart,
  LevelHinweis.nebel => VoiceLine.levelNebel,
  LevelHinweis.tuer => VoiceLine.levelTuer,
};

/// Kleine Hilfsfunktion: Fehler-Zeile für ein gescheitertes Rätsel
/// (Wortraten: `fehler_wort`, Code-Knacker: `fehler_code`, sonst
/// `fehler_nochmal`).
String scheiternId(String minigameName) => switch (minigameName) {
  'wortraten' => VoiceLine.fehlerWort,
  'codeKnacker' => VoiceLine.fehlerCode,
  _ => VoiceLine.fehlerNochmal,
};

/// Wie oft `level_tor_auf` pro Profil erklärt wird: nur solange der
/// Profil-Zähler `torHinweise` darunter liegt (Spec 6.2, L3-13).
const torHinweiseMax = 3;

/// Sprach-Regeln am Tor (UX-Spec 9.5 „Sprach-Hinweise“, L3-12 und L3-13).
/// Reine Logik: Die Regel sagt, WANN welche Zeile gesprochen wird; Sprechen
/// und Uhr gehören dem Aufrufer.
///
/// - `level_tor_zu`: beim ersten Stupser eines Durchgangs. Spricht gerade
///   eine Stimme, wartet der Satz höchstens [zuWartenMs] und entfällt sonst.
///   Jeder weitere Stupser des Durchgangs bleibt stumm.
/// - `level_tor_auf`: nach dem Öffnen frühestens bei [aufFruehestensMs] und
///   erst [aufNachStilleMs] nach dem Ende der letzten Stimme (Lob-Kette),
///   höchstens einmal.
///
/// Beide Sätze unterbrechen nie eine laufende Stimme.
class TorSprachRegel {
  static const zuWartenMs = 2000.0;
  static const aufFruehestensMs = LevelSession.torOffenNormalMs;
  static const aufNachStilleMs = 300.0;

  bool _zuErledigt = false;
  double? _zuRest;
  double _torUhr = 0;
  double _stille = 0;
  bool _aufGesprochen = false;

  /// `level_tor_auf` wurde in diesem Durchgang gesprochen.
  bool get aufGesprochen => _aufGesprochen;

  /// `level_tor_zu` wartet auf eine freie Stimme.
  bool get zuWartet => _zuRest != null;

  /// Ein Stupser am geschlossenen Tor. [erster]: der erste des Durchgangs.
  void stupser({required bool erster}) {
    if (!erster || _zuErledigt) return;
    _zuErledigt = true;
    _zuRest = zuWartenMs;
  }

  /// Ein Bild weiterrechnen. Liefert die Zeile, die jetzt gesprochen werden
  /// soll (der Aufrufer sagt sie und hat sie damit „gespielt“), sonst `null`.
  ///
  /// [aktiv]: false bei Pause, Minigame und Karten (die Uhr steht).
  /// [stumm]: Ton aus – nichts wird gesprochen und nichts gezählt.
  /// [spricht]: Eine Stimme läuft gerade.
  /// [torOeffnet]: Rätsel 1 ist gelöst, das Tor öffnet sich oder ist offen.
  /// [aufErlaubt]: `torHinweise` < 3 und der Satz lief in diesem Level noch
  /// nicht.
  String? update(
    double dtMs, {
    required bool aktiv,
    required bool stumm,
    required bool spricht,
    required bool torOeffnet,
    required bool aufErlaubt,
  }) {
    if (!aktiv) return null;
    if (spricht) {
      _stille = 0;
    } else {
      _stille += dtMs;
    }
    if (torOeffnet) _torUhr += dtMs;

    final rest = _zuRest;
    if (rest != null) {
      if (stumm) {
        _zuRest = null;
      } else if (!spricht) {
        _zuRest = null;
        return VoiceLine.levelTorZu;
      } else if (rest - dtMs <= 0) {
        _zuRest = null; // entfällt
      } else {
        _zuRest = rest - dtMs;
      }
    }

    if (torOeffnet &&
        !stumm &&
        aufErlaubt &&
        !_aufGesprochen &&
        _torUhr >= aufFruehestensMs &&
        // Läuft eine Stimme, steht _stille auf 0: kein eigenes `!spricht`.
        _stille >= aufNachStilleMs) {
      _aufGesprochen = true;
      return VoiceLine.levelTorAuf;
    }
    return null;
  }
}
