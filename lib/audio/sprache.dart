import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:dreamfall/audio/audio_kontext.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flutter/foundation.dart';

/// Sprachausgabe (ux-spec 6, Entscheidung D7).
///
/// Die Clips liegen vorproduziert in `assets/voice/<id>.mp3` (Stimme Ingrid),
/// damit alles offline läuft und auf jedem Gerät gleich klingt. In Tests
/// läuft [StilleStimme] und merkt sich nur, was gesagt worden wäre.
abstract class Stimme {
  Future<void> vorbereiten();

  /// Sagt die Zeile [id] (siehe [VoiceLine]); ein neuer Satz bricht den
  /// vorherigen ab (Spec 6.2).
  void sage(String id);

  /// Sagt [ids] nacheinander; zwischen Clip `i` und `i + 1` liegen
  /// `pausenMs[i]` Millisekunden Stille (Spec 6.1/6.2: Namens-Baustein +
  /// 150 ms + Rest). Ein neuer Satz oder [stopp] bricht die ganze Kette ab.
  void sageKette(List<String> ids, List<int> pausenMs);

  void stopp();

  /// Die App war im Hintergrund und ist zurück: den Abspieler neu anlegen,
  /// falls das Betriebssystem ihn stummgeschaltet oder verworfen hat. Eine
  /// laufende Kette wird abgebrochen.
  Future<void> neuAufbauen();

  /// Lautstärke 0–1 aus den Eltern-Einstellungen.
  void lautstaerke(double wert);

  /// Läuft gerade ein Satz oder eine Kette? Fehler-Feedback (`fehler_*`)
  /// wird dann verworfen (Spec 6.2), die Musik duckt solange (6.2).
  bool get spricht;

  /// Wiedergabezustand zum Mithören für die Oberfläche (R3-07/B17): Der
  /// Vorlese-Knopf zeigt „spielt“ (animierte Wellen), solange hier `true`
  /// steht. Wird bei jedem Wechsel benachrichtigt.
  ValueListenable<bool> get sprichtWert;
}

class StilleStimme implements Stimme {
  /// Für Tests: welche Zeilen gesagt wurden.
  final List<String> gesagt = [];
  int stopps = 0;
  double volume = 1;

  /// Tests können hier „spricht gerade“ vorgeben; der Vorlese-Knopf hört mit.
  final ValueNotifier<bool> sprichtNotifier = ValueNotifier<bool>(false);

  @override
  bool get spricht => sprichtNotifier.value;
  set spricht(bool wert) => sprichtNotifier.value = wert;

  @override
  ValueListenable<bool> get sprichtWert => sprichtNotifier;

  @override
  Future<void> vorbereiten() async {}

  @override
  void sage(String id) => gesagt.add(id);

  /// Ketten landen mit allen Teilen in [gesagt]; die Pausen in [pausen].
  final List<List<int>> pausen = [];

  @override
  void sageKette(List<String> ids, List<int> pausenMs) {
    gesagt.addAll(ids);
    pausen.add(pausenMs);
  }

  @override
  void stopp() => stopps++;

  /// Für Tests: wie oft wurde neu aufgebaut.
  int neuAufgebaut = 0;

  @override
  Future<void> neuAufbauen() async => neuAufgebaut++;

  @override
  void lautstaerke(double wert) => volume = wert;
}

/// Schmale Schnittstelle zum Abspieler, damit [GeraeteStimme] ohne Gerät
/// testbar ist.
abstract class SprachSpieler {
  Future<void> stop();
  Future<void> setVolume(double wert);

  /// Startet `assets/<pfad>` (z. B. `voice/name_wusel.mp3`).
  Future<void> play(String pfad);

  /// Wartet, bis der zuletzt gestartete Clip zu Ende ist (oder angehalten
  /// wurde). Für Ketten.
  Future<void> ende();
}

class _AudioplayersSpieler implements SprachSpieler {
  _AudioplayersSpieler() {
    _bereit = _einrichten();
  }

  final AudioPlayer _player = AudioPlayer();
  late final Future<void> _bereit;

  /// Kein Audio-Fokus (sonst pausieren Effekt-Töne die Stimme mitten im
  /// Satz, siehe audio_kontext.dart) und nach dem Ende stehen bleiben.
  Future<void> _einrichten() async {
    try {
      await _player.setAudioContext(tonKontext());
      await _player.setReleaseMode(ReleaseMode.stop);
    } catch (e) {
      debugPrint('Stimmen-Spieler: $e');
    }
  }

  Future<void> freigeben() async {
    try {
      await _player.dispose();
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    await _bereit;
    await _player.stop();
  }

  @override
  Future<void> setVolume(double wert) async {
    await _bereit;
    await _player.setVolume(wert);
  }

  Future<void> _ende = Future.value();

  @override
  Future<void> play(String pfad) async {
    // Vor dem Start lauschen, sonst geht ein sehr kurzer Clip verloren.
    _ende = _player.onPlayerStateChanged
        .firstWhere(
          (z) => z == PlayerState.completed || z == PlayerState.stopped,
        )
        .timeout(const Duration(seconds: 20))
        .then(
          (_) {},
          onError: (Object _) => TonProtokoll.eintrag(
            'Ton-Fehler',
            'Stimme: Clip-Ende nach 20 s nicht gemeldet ($pfad)',
          ),
        );
    await _bereit;
    await _player.play(AssetSource(pfad));
  }

  @override
  Future<void> ende() => _ende;
}

/// Echte Wiedergabe über audioplayers (kommt mit flame_audio mit).
class GeraeteStimme implements Stimme {
  GeraeteStimme({SprachSpieler? spieler, this.beiSprechen})
    : _bauer = spieler != null ? (() => spieler) : _AudioplayersSpieler.new,
      _player = spieler ?? _AudioplayersSpieler();

  /// Legt einen frischen Abspieler an (Tests: immer derselbe).
  final SprachSpieler Function() _bauer;
  SprachSpieler _player;

  /// Wird mit `true` gerufen, sobald die Stimme anfängt, und mit `false`,
  /// wenn sie fertig oder abgebrochen ist (Musik-Ducking, Spec 6.2). Ein
  /// neuer Satz mitten im alten bleibt bei `true`.
  final void Function(bool spricht)? beiSprechen;

  bool _spricht = false;

  /// Lebende Audio-Spieler dieser Stimme (immer genau einer; beim
  /// Neuaufbau wird er ersetzt). Für das Ton-Protokoll (R6-06).
  int get anzahlSpieler => 1;

  final ValueNotifier<bool> _sprichtWert = ValueNotifier<bool>(false);

  @override
  bool get spricht => _spricht;

  @override
  ValueListenable<bool> get sprichtWert => _sprichtWert;

  void _setzeSpricht(bool wert) {
    if (_spricht == wert) return;
    _spricht = wert;
    _sprichtWert.value = wert;
    try {
      beiSprechen?.call(wert);
    } catch (_) {
      // Ducking darf die Stimme nie stören.
    }
  }

  double _volume = 1;

  /// Generationszähler (Review R2b-04): Jedes [sage] und [stopp] erhöht ihn.
  /// Eine bereits laufende Startkette prüft nach jedem `await`, ob sie noch
  /// die aktuelle ist, und gibt sonst auf. So kann ein [stopp] einen gerade
  /// startenden Clip verhindern und zwei schnelle [sage] kommen nie
  /// durcheinander.
  int _nr = 0;

  @override
  Future<void> vorbereiten() async {
    try {
      await _player.setVolume(_volume);
    } catch (_) {
      // Kein Ton möglich (z. B. stilles Gerät): Spiel läuft weiter.
    }
  }

  @override
  void sage(String id) => sageKette([id], const []);

  @override
  void sageKette(List<String> ids, List<int> pausenMs) {
    final nr = ++_nr;
    TonProtokoll.eintrag('Stimme', 'sagt ${ids.join('+')}');
    _setzeSpricht(true);
    unawaited(() async {
      try {
        await _player.stop();
        for (var i = 0; i < ids.length; i++) {
          if (nr != _nr) return;
          await _player.setVolume(_volume);
          if (nr != _nr) return;
          // Ab hier ist `play` abgeschickt; ein späteres stopp() wirkt in
          // dieser Reihenfolge danach.
          await _player.play('voice/${voiceFileAlias[ids[i]] ?? ids[i]}.mp3');
          if (i == ids.length - 1) {
            // Letzter Clip: erst wenn er zu Ende ist, ist die Stimme still.
            await _player.ende();
            if (nr == _nr) {
              TonProtokoll.eintrag('Stimme', 'Ende ${ids.last}');
              _setzeSpricht(false);
            }
            return;
          }
          await _player.ende();
          if (nr != _nr) return;
          final pause = i < pausenMs.length ? pausenMs[i] : 0;
          if (pause > 0) {
            await Future<void>.delayed(Duration(milliseconds: pause));
          }
        }
      } catch (e) {
        // Fehlender Clip darf das Spiel nie unterbrechen.
        TonProtokoll.eintrag('Ton-Fehler', 'Stimme ${ids.join('+')}: $e');
        if (nr == _nr) _setzeSpricht(false);
      }
    }());
  }

  @override
  void stopp() {
    TonProtokoll.eintrag('Stimme', 'stopp');
    _nr++;
    _setzeSpricht(false);
    unawaited(_player.stop().catchError((Object _) {}));
  }

  @override
  Future<void> neuAufbauen() async {
    // Laufende Kette beenden, ohne den Abspieler noch zu benutzen.
    _nr++;
    _setzeSpricht(false);
    final alt = _player;
    _player = _bauer();
    if (alt is _AudioplayersSpieler && !identical(alt, _player)) {
      unawaited(alt.freigeben());
    }
    await vorbereiten();
  }

  @override
  void lautstaerke(double wert) {
    _volume = wert;
    unawaited(_player.setVolume(wert).catchError((Object _) {}));
  }
}

abstract final class Sprache {
  static Stimme out = StilleStimme();

  static Einstellungen _einstellungen = const Einstellungen();

  static Future<void> vorbereiten() => out.vorbereiten();

  /// Lebende Sprach-Spieler (Ton-Protokoll, R6-06).
  static int get anzahlSpieler {
    final o = out;
    return o is GeraeteStimme ? o.anzahlSpieler : 0;
  }

  /// Sagt die Zeile, wenn Ton an ist (Stumm schaltet auch die Sprache aus).
  static void sage(String id) {
    if (_einstellungen.stumm || _einstellungen.lautstaerkeSprache == 0) return;
    out.sage(id);
  }

  static void stopp() => out.stopp();

  /// App ist aus dem Hintergrund zurück (siehe [Stimme.neuAufbauen]).
  static Future<void> neuAufbauen() => out.neuAufbauen();

  /// Spricht die Stimme gerade (Kette läuft)?
  static bool get spricht => out.spricht;

  /// Wiedergabezustand für die Oberfläche (Vorlese-Knopf, R3-07/B17).
  static ValueListenable<bool> get sprichtWert => out.sprichtWert;

  /// Auto-Abspielen auf Kinder-Screens: 500 ms nach dem Eintritt (Spec 6.2).
  static const autoVerzoegerung = Duration(milliseconds: 500);

  static final Set<String> _einmalJeStart = {};

  /// Begrüßungstexte (`profil_titel`, `profil_hub`, `buch_titel`) laufen nur
  /// einmal je App-Start von selbst (Spec 6.2). `true` = jetzt sprechen.
  static bool einmalJeStart(String id) => _einmalJeStart.add(id);

  /// Für Tests und einen frischen App-Start.
  static void zuruecksetzen() {
    _einmalJeStart.clear();
    _einstellungen = const Einstellungen();
  }

  /// Fehler-Feedback (Spec 6.2): unterbricht nie ein Lob, einen Hinweis oder
  /// einen Story-Text; läuft gerade etwas, wird es verworfen.
  static void sageFehler(String id) {
    if (stumm || spricht) return;
    out.sage(id);
  }

  /// Ton aus (Alles stumm oder Sprache auf 0)? Der Vorlese-Knopf zeigt dann
  /// „Ton ist aus“.
  static bool get stumm =>
      _einstellungen.stumm || _einstellungen.lautstaerkeSprache == 0;

  /// Sagt mehrere Clips nacheinander (siehe [Stimme.sageKette]).
  static void sageKette(List<String> ids, {List<int> pausenMs = const []}) {
    if (stumm || ids.isEmpty) return;
    out.sageKette(ids, pausenMs);
  }

  /// Namens-Baustein für den Monsterchen-Namen (Spec 6.1 Punkt 2): einer der
  /// vier Chip-Namen → `name_<chip>`, jeder eigene Name → `name_dein`.
  /// Vergleich ohne Groß-/Kleinschreibung und Randleerzeichen.
  static String namensBaustein(String albtraumName) {
    final n = albtraumName.trim().toLowerCase();
    return switch (n) {
      'grummel' => VoiceLine.nameGrummel,
      'puschel' => VoiceLine.namePuschel,
      'brumm' => VoiceLine.nameBrumm,
      'wusel' => VoiceLine.nameWusel,
      _ => VoiceLine.nameDein,
    };
  }

  /// „Hihi!“ → 200 ms → Name → 150 ms → „hat dich eingeholt …“ (6.1).
  static void sageEingeholt(String albtraumName) => sageKette(
    [
      VoiceLine.eingeholtHihi,
      namensBaustein(albtraumName),
      VoiceLine.eingeholt,
    ],
    pausenMs: const [200, 150],
  );

  /// Baustein des Begleiters (Spec 6.1 Punkt 3).
  static String begleiterBaustein(Begleiter b) => switch (b) {
    Begleiter.schnuffi => VoiceLine.bsSchnuffi,
    Begleiter.baeri => VoiceLine.bsBaeri,
    Begleiter.robi => VoiceLine.bsRobi,
  };

  /// Intro Bild 1: „Gute Nacht!“ → 300 ms → Begleiter → 150 ms → „kuschelt
  /// sich ganz nah an dich.“ (Spec 6.1).
  static void sageIntro1(Begleiter b) => sageKette(
    [VoiceLine.intro1a, begleiterBaustein(b), VoiceLine.intro1b],
    pausenMs: const [300, 150],
  );

  /// Mut-Sterne-Kette der Geschafft-Karte (Spec 6.2): `level_geschafft` →
  /// `sterne_<N>` (N = Rätsel-Sterne + gefundene + Schäfchen, 0 … 8) → bei
  /// [funde] ≥ 1 `sterne_gefunden_<funde>` → bei [schaefchen] ≥ 1
  /// `schaefchen_bett_<schaefchen>` → bei Weltende (D15) `hilfe_zurueck`.
  /// Zwischen zwei Gliedern liegen je 300 ms.
  static void sageGeschafft(
    int sterne, {
    int funde = 0,
    int schaefchen = 0,
    bool hilfeZurueck = false,
  }) {
    final f = funde.clamp(0, 2);
    final s = schaefchen.clamp(0, 2);
    final kette = [
      VoiceLine.levelGeschafft,
      'sterne_${sterne.clamp(0, 8)}',
      if (f >= 1) 'sterne_gefunden_$f',
      if (s >= 1) 'schaefchen_bett_$s',
      if (hilfeZurueck) VoiceLine.hilfeZurueck,
    ];
    sageKette(kette, pausenMs: List.filled(kette.length - 1, 300));
  }

  /// Name → 150 ms → „spielt Verstecken!“ (11.4).
  static void sageVersteckStart(String albtraumName) => sageKette(
    [namensBaustein(albtraumName), VoiceLine.versteckStart],
    pausenMs: const [150],
  );

  /// Lob am Rätsel-Ende, bei Lösung ohne Hilfe mit `lob_ohne_hilfe` (300 ms
  /// Pause, Spec 6.2).
  static void sageLob(String lobId, {required bool ohneHilfe}) {
    if (ohneHilfe) {
      sageKette([lobId, VoiceLine.lobOhneHilfe], pausenMs: const [300]);
    } else {
      sage(lobId);
    }
  }

  /// Name → 150 ms → „ist ganz klein. Such ihm ein Geschenk aus!“ (8.9.4),
  /// danach nach 400 ms die Namen der drei Items (`ilabel_*`, je 300 ms).
  static void sageItemTitel(
    String albtraumName, {
    List<String> labelIds = const [],
  }) => sageKette(
    [namensBaustein(albtraumName), VoiceLine.itemTitel, ...labelIds],
    pausenMs: [150, 400, for (var i = 1; i < labelIds.length; i++) 300],
  );

  static void einstellungen(Einstellungen e) {
    _einstellungen = e;
    out.lautstaerke(e.sprache);
  }

  /// ID der Minigame-Erklärung (ux-spec 6.4, 8.1.7). [stufe] ist die
  /// Erklär-Gruppe 0–2 (`erklaerungStufe(rang)`). [kurz] ist die Fassung ab
  /// dem dritten Mal (F33).
  static String minigameId(MinigameType type, int stufe, {bool kurz = false}) {
    final name = switch (type) {
      MinigameType.rechnen => 'rechnen',
      MinigameType.lichterAus => 'lichterAus',
      MinigameType.wasKommt => 'wasKommt',
      MinigameType.spieluhr => 'spieluhr',
      MinigameType.wortraten => 'wortraten',
      MinigameType.codeKnacker => 'codeKnacker',
      MinigameType.sudoku => 'sudoku',
      MinigameType.logik => 'logik',
      MinigameType.schiebepuzzle => 'schiebepuzzle',
      MinigameType.rohre => 'rohre',
      MinigameType.waage => 'waage',
      MinigameType.memory => 'memory',
      MinigameType.schatten => 'schatten',
      MinigameType.spiegel => 'spiegel',
      MinigameType.sternbild => 'sternbild',
      MinigameType.wasPasstNicht => 'wasPasstNicht',
    };
    if (kurz) return 'mg_${name}_kurz';
    // Logikrätsel: Stufe 1 teilt sich den Clip mit Stufe 0 (voiceFileAlias).
    return 'mg_${name}_s${stufe.clamp(0, 2)}';
  }
}
