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

/// Hinweissätze zu Laterne, Schäfchen und Versteck (UX-Spec 11.7).
enum AufgabenSatz {
  laterne(VoiceLine.levelLaterne),
  schafTor(VoiceLine.levelSchafTor),
  schafTuer(VoiceLine.levelSchafTuer),
  schafBett(VoiceLine.levelSchafBett),

  /// Davor spricht der Aufrufer den Namen.
  versteckStart(VoiceLine.versteckStart),
  versteckGefunden(VoiceLine.versteckGefunden),
  versteckGefundenKurz(VoiceLine.versteckGefundenKurz);

  const AufgabenSatz(this.id);

  final String id;
}

/// In wie vielen Leveln je Profil ein Hinweis zu Laterne, Schäfchen oder
/// Versteck läuft (je ein eigener Zähler, UX-Spec 11.8).
const aufgabenHinweiseMax = 3;

class _Wartend {
  _Wartend(this.satz, this.nach);

  final AufgabenSatz satz;

  /// Frühestens in so vielen ms, erst danach läuft [rest].
  double nach;
  double rest = AufgabenSprachRegel.wartenMs;
}

/// Sprach-Regeln zu Laterne, Schäfchen und Versteck (UX-Spec 11.1, 11.5), für
/// ein Level mit allen Durchgängen. Reine Logik wie [TorSprachRegel].
///
/// - Kein Satz unterbricht eine laufende Stimme. Er wartet höchstens
///   [wartenMs] und entfällt sonst.
/// - Jeder Hinweis läuft höchstens einmal je Level und nur, solange sein
///   Zähler am Levelanfang unter [aufgabenHinweiseMax] lag. War er im
///   abgebrochenen Durchgang nicht zu hören, bekommt er im nächsten eine neue
///   Gelegenheit.
/// - Nach der Abgabe am Tor kommt `versteck_start` [pauseNachBettMs] nach dem
///   Ende von `level_schaf_bett`. Solange dieser Satz läuft, steht die
///   Wartezeit, sonst käme die Ansage nie.
class AufgabenSprachRegel {
  AufgabenSprachRegel({
    required int laterneHinweise,
    required int schafHinweise,
    required int versteckHinweise,
  }) : _laterne = laterneHinweise < aufgabenHinweiseMax,
       _schaf = schafHinweise < aufgabenHinweiseMax,
       _versteck = versteckHinweise < aufgabenHinweiseMax;

  static const wartenMs = 2000.0;
  static const pauseNachBettMs = 300.0;

  /// So lange nach dem Finden kichert Grummel erst (11.4, Phase 2).
  static const gefundenNachMs = 700.0;

  final bool _laterne;
  final bool _schaf;
  final bool _versteck;

  final Set<AufgabenSatz> _gehoert = {};
  final Set<AufgabenSatz> _angemeldet = {};
  final List<_Wartend> _wartend = [];
  double _stille = 0;
  bool _bettSpricht = false;
  bool _nachBett = false;

  /// Welche Zähler am Levelende um 1 steigen.
  bool get laterneGehoert => _gehoert.contains(AufgabenSatz.laterne);
  bool get schafGehoert =>
      _wachGehoert || _gehoert.contains(AufgabenSatz.schafBett);
  bool get versteckGehoert => _gehoert.contains(AufgabenSatz.versteckStart);

  bool get _wachGehoert =>
      _gehoert.contains(AufgabenSatz.schafTor) ||
      _gehoert.contains(AufgabenSatz.schafTuer);

  /// Neustart: Alles kann noch einmal zum ersten Mal passieren.
  void neuerDurchgang() {
    _angemeldet.clear();
    _bettSpricht = _nachBett = false;
    verwerfe();
  }

  /// Ein Rätsel geht auf: Was noch wartet, wäre danach veraltet.
  void verwerfe() => _wartend.clear();

  void laterneAn() {
    if (_laterne && !laterneGehoert) _melde(AufgabenSatz.laterne);
  }

  void schafWach({required bool untererRaum}) {
    // Nur das erste Schäfchen des Durchgangs, egal in welchem Raum.
    if (!_schaf ||
        _wachGehoert ||
        _angemeldet.contains(AufgabenSatz.schafTor) ||
        _angemeldet.contains(AufgabenSatz.schafTuer)) {
      return;
    }
    _melde(untererRaum ? AufgabenSatz.schafTor : AufgabenSatz.schafTuer);
  }

  void schafImBett() {
    if (_schaf && !_gehoert.contains(AufgabenSatz.schafBett)) {
      _melde(AufgabenSatz.schafBett);
    }
  }

  void versteckBeginnt() {
    if (_versteck && !versteckGehoert) _melde(AufgabenSatz.versteckStart);
  }

  /// Kein Hinweis, sondern die Antwort auf das Finden: in jedem Durchgang.
  void grummelGefunden() => _melde(
    _versteck
        ? AufgabenSatz.versteckGefunden
        : AufgabenSatz.versteckGefundenKurz,
    nach: gefundenNachMs,
  );

  void _melde(AufgabenSatz satz, {double nach = 0}) {
    if (_angemeldet.add(satz)) _wartend.add(_Wartend(satz, nach));
  }

  /// Ein Bild weiterrechnen. Liefert den Satz, der jetzt gesprochen werden
  /// soll (der Aufrufer sagt ihn, damit gilt er als gehört), sonst `null`.
  ///
  /// [aktiv]: false bei Pause, Minigame und Karten (die Uhr steht).
  /// [stumm]: Ton aus – nichts wird gesprochen und nichts gezählt.
  /// [spricht]: Eine Stimme läuft gerade.
  /// [torSatzZuerst]: Ein Satz am Tor ist dran oder steht noch aus.
  /// [grummelVersteckt]: Das Versteckspiel läuft, er ist nicht gefunden.
  AufgabenSatz? update(
    double dtMs, {
    required bool aktiv,
    required bool stumm,
    required bool spricht,
    required bool torSatzZuerst,
    required bool grummelVersteckt,
  }) {
    if (!aktiv) return null;
    if (stumm) {
      _wartend.clear();
      return null;
    }
    if (spricht) {
      _stille = 0;
    } else {
      _stille += dtMs;
      _bettSpricht = false;
    }
    // Die Ansage zum Versteckspiel kommt nicht mehr, wenn es vorbei ist.
    if (!grummelVersteckt) {
      _wartend.removeWhere((w) => w.satz == AufgabenSatz.versteckStart);
    }

    AufgabenSatz? jetzt;
    for (final w in [..._wartend]) {
      if (w.nach > 0) {
        w.nach -= dtMs;
        if (w.nach > 0) continue;
      }
      final nachBett = w.satz == AufgabenSatz.versteckStart && _nachBett;
      final frei =
          jetzt == null &&
          !spricht &&
          !torSatzZuerst &&
          (!nachBett || _stille >= pauseNachBettMs);
      if (frei) {
        jetzt = w.satz;
        _wartend.remove(w);
        _gehoert.add(w.satz);
        if (w.satz == AufgabenSatz.schafBett) {
          _bettSpricht = _nachBett = true;
          _stille = 0;
        }
      } else if (nachBett && _bettSpricht) {
        // Die Wartezeit steht.
      } else {
        w.rest -= dtMs;
        if (w.rest <= 0) _wartend.remove(w); // entfällt
      }
    }
    return jetzt;
  }
}
