import 'package:audioplayers/audioplayers.dart';

/// Audio-Kontext für **alle** Spieler der App (Kurz-Töne, Stimme, Musik).
///
/// Standard von `audioplayers` ist unter Android `AUDIOFOCUS_GAIN`: Jeder
/// Start eines Spielers fordert Audio-Fokus an, und Android nimmt dem zuletzt
/// spielenden Spieler den seinen weg (`AUDIOFOCUS_LOSS` → der Spieler wird
/// pausiert und nie fortgesetzt). Bei Low-Latency-Spielern (SoundPool) endet
/// ein Ton ohne Ereignis, der Fokus wird also nie zurückgegeben. Dreamfall
/// spielt mehrere Spieler gleichzeitig (Musik, Stimme, Effekte, Spieluhr-Töne):
/// Sie dürfen sich nicht gegenseitig pausieren. `mixWithOthers` fordert gar
/// keinen Fokus an (`audioFocus` 0) – wie schon `FlameAudio.play` und
/// `FlameAudio.bgm`.
AudioContext tonKontext() =>
    AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
