import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/core/einstellungen.dart';

/// Alle Soundeffekte. Die WAV-Dateien erzeugt `tool/make_sounds.py`
/// (selbst synthetisierter 16-Bit-Chiptune, keine fremden Lizenzen).
enum Sound {
  tap,
  start,
  crystal,
  open,
  correct,
  wrong,
  solved,
  fail,
  light,
  door,
  win,
  giggle,
  wake,
  puff,
  note0,
  note1,
  note2,
  note3,
  note4,
  pling,
  gem,
  pop,
  inhale,
  exhale,
  chime,
  laterne,
  maeh,

  // Figuren-Sounds (UX-Spec (Vault) 8.6, Logik in figuren_sounds.dart).
  // Schnuffi (Hund), Robi (Roboter), Bäri (Teddy): je 3 Varianten.
  hund1,
  hund2,
  hund3,
  robi1,
  robi2,
  robi3,
  baer1,
  baer2,
  baer3,

  // Grummel (Kichern ist das bestehende [giggle]).
  grummelGluckser,
  grummelBlorp,
  grummelHicks,
  grummelPfffft,
  grummelMuempfel,
  grummelSchnarchen,
  grummelQuietsch,
  grummelSeufzer,
  grummelTroet,
  grummelJauchzer,
}

/// Dateiname (ohne Ordner) zu einem Sound: `assets/audio/<datei>`.
extension SoundDatei on Sound {
  String get datei => switch (this) {
    Sound.hund1 => 'hund_1.wav',
    Sound.hund2 => 'hund_2.wav',
    Sound.hund3 => 'hund_3.wav',
    Sound.robi1 => 'robi_1.wav',
    Sound.robi2 => 'robi_2.wav',
    Sound.robi3 => 'robi_3.wav',
    Sound.baer1 => 'baer_1.wav',
    Sound.baer2 => 'baer_2.wav',
    Sound.baer3 => 'baer_3.wav',
    Sound.grummelGluckser => 'grummel_gluckser.wav',
    Sound.grummelBlorp => 'grummel_blorp.wav',
    Sound.grummelHicks => 'grummel_hicks.wav',
    Sound.grummelPfffft => 'grummel_pfffft.wav',
    Sound.grummelMuempfel => 'grummel_muempfel.wav',
    Sound.grummelSchnarchen => 'grummel_schnarchen.wav',
    Sound.grummelQuietsch => 'grummel_quietsch.wav',
    Sound.grummelSeufzer => 'grummel_seufzer.wav',
    Sound.grummelTroet => 'grummel_troet.wav',
    Sound.grummelJauchzer => 'grummel_jauchzer.wav',
    _ => '$name.wav',
  };
}

/// Dateinamen, die beim Start vorgeladen werden (alle Sounds). Eigene
/// Funktion, damit ein falscher Name im Test auffällt und nicht im
/// `catch` der Vorladung verschwindet.
List<String> vorladeDateien() => [for (final s in Sound.values) s.datei];

/// Hintergrundmusik: sanfte Spieluhr-Schlaflieder.
enum Music { menu, wiese, spielzimmer, unterwasser, suesswald }

/// Ausgabe-Schicht. In Tests stumm, in der App über flame_audio.
abstract class AudioOut {
  Future<void> preload();
  void play(Sound s, {double volume = 1});
  void music(Music? m);

  /// Minigame geöffnet (UX-Spec (Vault) 8.2): Musik blendet in 300 ms linear
  /// aus und wird dann **pausiert** (nicht beendet). Idempotent.
  void musikPause();

  /// Minigame geschlossen: dasselbe Stück läuft dort weiter, wo es stand
  /// (`resume`), mit 300 ms Einblenden. Idempotent.
  void musikWeiter();

  /// Lautstärken 0–1 (Eltern-Menü). Gilt für die laufende Musik sofort,
  /// für Effekte ab dem nächsten Ton.
  void lautstaerke({required double musik, required double effekte});

  /// App wird beendet: Ton-Pools und Spieler freigeben. Idempotent.
  Future<void> freigeben();

  /// Die App war im Hintergrund (`paused`) und ist wieder da (`resumed`):
  /// Effekt-Spieler und Musik werden neu aufgebaut, falls das Betriebssystem
  /// sie in der Zwischenzeit stummgeschaltet oder verworfen hat.
  Future<void> nachHintergrund();

  /// Die App geht in den Hintergrund (`paused`): merkt sich die Stelle der
  /// Musik, damit sie danach dort weiterläuft (R5-04).
  Future<void> vorHintergrund();
}

class SilentAudio implements AudioOut {
  /// Für Tests: welche Sounds wurden gespielt.
  final List<Sound> played = [];

  /// Für Tests: Lautstärke je Eintrag in [played] (gleiche Reihenfolge).
  final List<double> lautstaerken = [];
  Music? current;

  /// Für Tests: Musik ist gerade pausiert (Minigame offen).
  bool musikPausiert = false;

  /// Für Tests: Reihenfolge der Musik-Aufrufe (`music:…`, `pause`, `resume`).
  final List<String> musikEreignisse = [];

  /// Zuletzt gesetzte Lautstärken (Standard wie im Eltern-Menü).
  double musikLautstaerke = 0.35;
  double effekteLautstaerke = 0.8;

  @override
  Future<void> preload() async {}

  /// Für Tests: wie oft wurde freigegeben.
  int freigaben = 0;

  @override
  Future<void> freigeben() async => freigaben++;

  /// Für Tests: wie oft wurde nach dem Hintergrund neu aufgebaut.
  int nachHintergrundAufrufe = 0;

  @override
  Future<void> nachHintergrund() async => nachHintergrundAufrufe++;

  @override
  Future<void> vorHintergrund() async {}

  @override
  void play(Sound s, {double volume = 1}) {
    played.add(s);
    lautstaerken.add(volume);
  }

  @override
  void music(Music? m) {
    current = m;
    musikPausiert = false;
    musikEreignisse.add('music:${m?.name}');
  }

  @override
  void musikPause() {
    if (musikPausiert) return;
    musikPausiert = true;
    musikEreignisse.add('pause');
  }

  @override
  void musikWeiter() {
    if (!musikPausiert) return;
    musikPausiert = false;
    musikEreignisse.add('resume');
  }

  @override
  void lautstaerke({required double musik, required double effekte}) {
    musikLautstaerke = musik;
    effekteLautstaerke = effekte;
  }
}

abstract final class Sfx {
  static AudioOut out = SilentAudio();

  static void play(Sound s, {double volume = 1}) {
    TonProtokoll.eintrag('Ton', s.name);
    out.play(s, volume: volume);
  }

  /// App geht in den Hintergrund (siehe [AudioOut.vorHintergrund]).
  static Future<void> vorHintergrund() => out.vorHintergrund();

  /// App ist aus dem Hintergrund zurück (siehe [AudioOut.nachHintergrund]).
  static Future<void> nachHintergrund() async {
    TonProtokoll.eintrag('Lebenszyklus', 'Ton neu aufbauen: Start');
    await out.nachHintergrund();
    TonProtokoll.eintrag('Lebenszyklus', 'Ton neu aufbauen: fertig');
  }

  static void music(Music? m) {
    TonProtokoll.eintrag('Musik', m?.name ?? 'aus');
    // Ein neues Stück (Level, Menü) beendet den Minigame-Zustand.
    _imMinigame = false;
    out.music(m);
  }

  static bool _imMinigame = false;

  /// Ist gerade ein Minigame offen (Musik pausiert)?
  static bool get imMinigame => _imMinigame;

  /// Minigame öffnet (`true`) oder schließt (`false`): Musik ausblenden und
  /// pausieren bzw. fortsetzen und einblenden (UX-Spec (Vault) 8.2). Das
  /// Stück startet nicht neu.
  static void minigame(bool offen) {
    if (_imMinigame == offen) return;
    _imMinigame = offen;
    TonProtokoll.eintrag('Musik', offen ? 'pausiert (Minigame)' : 'weiter');
    if (offen) {
      out.musikPause();
    } else {
      out.musikWeiter();
    }
  }

  static Einstellungen _einstellungen = const Einstellungen();
  static bool _musikLeise = false;
  static bool _stimmeSpricht = false;

  /// Musik-Faktor in der Pause-Karte (ux-spec 3.10: 20 %).
  static const pauseFaktor = 0.2;

  /// Musik-Faktor, solange die Stimme spricht (ux-spec 6.2: Musik duckt auf
  /// 40 %; die 300-ms-Rampe fährt [AudioOut.lautstaerke] weich nach).
  static const duckFaktor = 0.4;

  /// Dauer der Rampe beim Ducken und Zurückholen.
  static const duckRampe = Duration(milliseconds: 300);

  /// Lautstärken aus den Einstellungen übernehmen (Stumm = alles 0).
  static void einstellungen(Einstellungen e) {
    _einstellungen = e;
    _anwenden();
  }

  /// Musik leiser, solange die Pause-Karte offen ist.
  static void musikLeise(bool leise) {
    _musikLeise = leise;
    _anwenden();
  }

  /// Die Stimme beginnt (`true`) oder endet (`false`): Musik ducken
  /// (ux-spec 6.2). Effekte laufen unverändert.
  static void stimmeSpricht(bool spricht) {
    if (_stimmeSpricht == spricht) return;
    _stimmeSpricht = spricht;
    _anwenden();
  }

  /// Aktueller Musik-Faktor aus Pause und Ducking (für Tests).
  static double get musikFaktor =>
      (_musikLeise ? pauseFaktor : 1) * (_stimmeSpricht ? duckFaktor : 1);

  static void _anwenden() => out.lautstaerke(
    musik: _einstellungen.musik * musikFaktor,
    effekte: _einstellungen.effekte,
  );

  /// Wirksame Effekt-Lautstärke 0–1 (stumm = 0).
  static double get effekteLautstaerke => _einstellungen.effekte;

  /// Spricht gerade die Erzählstimme (Grummel-Sounds schweigen dann)?
  static bool get stimmeGerade => _stimmeSpricht;

  /// Ist alles stumm geschaltet (Lautsprecher „durchgestrichen“)?
  static bool get stumm => _einstellungen.stumm;

  static Sound note(int pad) => switch (pad) {
    0 => Sound.note0,
    1 => Sound.note1,
    2 => Sound.note2,
    3 => Sound.note3,
    _ => Sound.note4,
  };
}

/// Lineare Lautstärke-Rampe (UX-Spec (Vault) 8.2: 300 ms) von [von] nach
/// [nach]. Reine Rechnung, damit sie ohne Audio testbar ist.
class MusikRampe {
  const MusikRampe({
    required this.von,
    required this.nach,
    this.dauer = Sfx.duckRampe,
  });

  final double von;
  final double nach;
  final Duration dauer;

  /// Lautstärke nach [vergangen] Zeit (nach der Dauer: [nach]).
  double wert(Duration vergangen) {
    if (dauer == Duration.zero) return nach;
    final k = (vergangen.inMicroseconds / dauer.inMicroseconds).clamp(0.0, 1.0);
    return von + (nach - von) * k;
  }
}
