import 'package:dreamfall/audio/audio_kontext.dart';
import 'package:dreamfall/audio/flame_audio_out.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/audioplayers_kanal.dart';

/// Ton-Weg bis an die Plattform-Grenze (Dreamfall → `audioplayers` → Android),
/// ohne Gerät: Die echten Dart-Klassen laufen gegen einen aufzeichnenden
/// Kanal ([AudioplayersKanal]). D17: Keine Vermutungs-Reparatur – jede
/// Aussage hier ist ein Aufruf, den Android tatsächlich bekäme.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// `FlameAudio.bgm` ist ein Singleton und überlebt den Test; sein Spieler
  /// ist dem neuen Kanal unbekannt. Hier bekommt jeder Test einen frischen.
  Future<void> frischerBgm() async {
    FlameAudio.bgm.audioPlayer = AudioPlayer()
      ..audioCache = FlameAudio.audioCache;
    await FlameAudio.bgm.audioPlayer.setAudioContext(tonKontext());
  }

  Future<void> kurz([int ms = 80]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test(
    'Kein Spieler fordert Audio-Fokus: Kurz-Töne, Stimme und Musik mischen '
    'sich nur ein (sonst pausieren sie sich auf Android gegenseitig)',
    () async {
      final k = AudioplayersKanal.installieren();
      final out = FlameAudioOut();
      await out.preload();
      final stimme = GeraeteStimme();
      await stimme.vorbereiten();

      // Alles einmal benutzen: Spieluhr-Töne, Musik, Sprache.
      out.music(Music.menu);
      for (final s in [Sound.note0, Sound.note1, Sound.tap]) {
        out.play(s);
      }
      stimme.sage(VoiceLine.lob1);
      await kurz(200);

      expect(
        k.angelegt.length,
        greaterThanOrEqualTo(6 * 3 + 2),
        reason: '6 Töne × 3 Spieler, Stimme und Musik',
      );
      for (final id in k.angelegt) {
        expect(
          k.fokusWerte(id),
          isNotEmpty,
          reason:
              'Spieler $id bekam nie einen AudioContext (Standard = '
              'AUDIOFOCUS_GAIN: jeder Start fordert Fokus und nimmt dem '
              'zuletzt spielenden Spieler den seinen weg)',
        );
        expect(k.fokusWerte(id).toSet(), {
          0,
        }, reason: 'Spieler $id fordert Fokus (audioFocus != 0)');
        final ersterStart = k.von('resume', spieler: id).firstOrNull;
        final ersterKontext = k.von('setAudioContext', spieler: id).first;
        if (ersterStart != null) {
          expect(
            ersterKontext.nr,
            lessThan(ersterStart.nr),
            reason: 'Kontext muss vor dem ersten Start gesetzt sein ($id)',
          );
        }
      }
      expect(k.gestartetNach(0), isNotEmpty, reason: 'es klang etwas');
    },
  );

  test('Nach dem Hintergrund (native Spieler weg): Effekte klingen sofort wieder, '
      'Musik läuft wieder, neue Spieler fordern keinen Fokus', () async {
    final k = AudioplayersKanal.installieren();
    final out = FlameAudioOut();
    await frischerBgm();
    await out.preload();
    out.music(Music.menu);
    await kurz();

    k.nativeVerloren();
    // B32: vor dem Neuaufbau merken, sonst zählt `neu` nichts.
    final ab = k.jetzt;
    await out.nachHintergrund();

    out.play(Sound.note1);
    await kurz(150);
    final gestartet = k.gestartetNach(ab);
    expect(
      gestartet,
      isNotEmpty,
      reason: 'Der erste Ton nach der Rückkehr ging verloren',
    );
    // Musik: ein lebender Spieler spielt wieder.
    final musikId = FlameAudio.bgm.audioPlayer.playerId;
    expect(
      k.von('resume', spieler: musikId).where((a) => !a.fehler).length,
      greaterThanOrEqualTo(1),
    );
    expect(k.von('resume', spieler: musikId).last.fehler, isFalse);
    final neu = [
      for (final a in k.von('create'))
        if (a.nr >= ab) a.spieler!,
    ];
    // B32: Es müssen wirklich neue Spieler entstanden sein (3 je Ton + Musik).
    expect(neu.length, greaterThanOrEqualTo(6 * 3 + 1));
    for (final id in neu) {
      expect(k.fokusWerte(id), isNotEmpty, reason: 'Kontext fehlt ($id)');
      expect(k.fokusWerte(id).toSet(), {0}, reason: 'neuer Spieler $id');
    }
  });

  test('R5-04: Antwortet der Musik-Spieler noch, wird er nicht neu aufgebaut '
      '(kein neuer Musik-Spieler, nur resume)', () async {
    final k = AudioplayersKanal.installieren();
    final out = FlameAudioOut();
    await frischerBgm();
    await out.preload();
    out.music(Music.menu);
    await kurz();
    final musikId = FlameAudio.bgm.audioPlayer.playerId;
    k.positionMs = 42000;
    await out.vorHintergrund();
    await out.nachHintergrund();

    expect(FlameAudio.bgm.audioPlayer.playerId, musikId);
    expect(k.freigegeben, isNot(contains(musikId)));
    expect(k.von('seek', spieler: musikId), isEmpty);
    expect(k.von('resume', spieler: musikId).last.fehler, isFalse);
  });

  test('R5-04: Ist der Musik-Spieler weg, läuft das Stück an der gemerkten '
      'Stelle weiter', () async {
    final k = AudioplayersKanal.installieren();
    final out = FlameAudioOut();
    await frischerBgm();
    await out.preload();
    out.music(Music.menu);
    await kurz();
    k.positionMs = 42000;
    await out.vorHintergrund();
    final alt = FlameAudio.bgm.audioPlayer.playerId;
    k.nativeVerloren();
    await out.nachHintergrund();

    final neuId = FlameAudio.bgm.audioPlayer.playerId;
    expect(neuId, isNot(alt));
    final seeks = k.von('seek', spieler: neuId).toList();
    expect(seeks, hasLength(1));
    expect(seeks.single.args['position'], 42000);
  });

  test(
    'R5b-01: Meldet der Musik-Spieler pos null (von Android abgewürgt), '
    'wird er neu gebaut und das Stück läuft an der gemerkten Stelle',
    () async {
      final k = AudioplayersKanal.installieren();
      final out = FlameAudioOut();
      await frischerBgm();
      await out.preload();
      out.music(Music.menu);
      await kurz();
      final alt = FlameAudio.bgm.audioPlayer.playerId;
      k.positionMs = 42000;
      await out.vorHintergrund();
      k.positionMs = null;
      TonProtokoll.leeren();
      await out.nachHintergrund();

      final neuId = FlameAudio.bgm.audioPlayer.playerId;
      expect(neuId, isNot(alt));
      expect(k.freigegeben, contains(alt));
      final seeks = k.von('seek', spieler: neuId).toList();
      expect(seeks, hasLength(1));
      expect(seeks.single.args['position'], 42000);
    },
  );

  test('R5b-01: Ton-Protokoll nennt den Musik-Weg, die Stelle und den '
      'Neuaufbau der Kurz-Töne', () async {
    final k = AudioplayersKanal.installieren();
    final out = FlameAudioOut();
    await frischerBgm();
    await out.preload();
    out.music(Music.menu);
    await kurz();
    k.positionMs = 42000;
    TonProtokoll.leeren();
    await out.vorHintergrund();
    await out.nachHintergrund();
    String alles() => TonProtokoll.ereignisse.map((e) => e.text).join('\n');
    expect(alles(), contains('vorHintergrund: Musik-Stelle 42000 ms'));
    expect(alles(), contains('musik: weiter (Stelle 42000 ms)'));
    expect(
      alles(),
      contains(
        'nachHintergrund fertig: ${Sound.values.length} Pools, '
        '${FlameAudioOut.maxEffektSpieler} Spieler',
      ),
    );

    k.positionMs = null;
    TonProtokoll.leeren();
    await out.nachHintergrund();
    expect(alles(), contains('musik: neu (grund: pos null, Stelle 42000 ms)'));
  });

  test(
    'R5b-03: Wurde die Musik während der Prüfung beendet, kein resume',
    () async {
      final k = AudioplayersKanal.installieren();
      final out = FlameAudioOut();
      await frischerBgm();
      await out.preload();
      out.music(Music.menu);
      await kurz();
      k.positionMs = 42000;
      final vorher = k.jetzt;
      final f = out.nachHintergrund();
      out.music(null);
      await f;
      final musikId = FlameAudio.bgm.audioPlayer.playerId;
      expect(
        k.von('resume', spieler: musikId).where((a) => a.nr >= vorher),
        isEmpty,
      );
    },
  );

  test('R5-03: zweimal schnell paused → resumed: genau ein Satz Spieler, alle '
      'alten freigegeben, Musik genau einmal', () async {
    final k = AudioplayersKanal.installieren();
    final out = FlameAudioOut();
    await frischerBgm();
    await out.preload();
    out.music(Music.menu);
    await kurz();

    k.nativeVerloren();
    final ab = k.jetzt;
    final a = out.nachHintergrund();
    await kurz(20);
    final b = out.nachHintergrund();
    await Future.wait([a, b]);
    await kurz(100);

    // Die vor dem Verlust angelegten Spieler sind nativ ohnehin weg (ihr
    // `dispose` scheitert im Plugin schon bei `release`); es zählen die neuen.
    final lebend = [
      for (final a in k.von('create'))
        if (a.nr >= ab && !k.freigegeben.contains(a.spieler)) a.spieler!,
    ];
    final musikId = FlameAudio.bgm.audioPlayer.playerId;
    expect(lebend, contains(musikId));
    // D18: alle Effekt-Spieler (Pools + Satz) + 1 Musik-Spieler; sonst
    // nichts liegengeblieben.
    expect(
      lebend.length,
      FlameAudioOut.maxEffektSpieler + 1,
      reason: 'übrig: $lebend',
    );
    // Musik klingt genau auf einem Spieler.
    final musikStarts = {
      for (final r in k.von('resume'))
        if (!r.fehler && lebend.contains(r.spieler)) r.spieler!,
    };
    expect(musikStarts.contains(musikId), isTrue);
    final setSource = k
        .von('setSourceUrl')
        .where(
          (x) =>
              x.args['url'].toString().contains('music_') &&
              lebend.contains(x.spieler),
        );
    expect(setSource.map((x) => x.spieler).toSet(), {musikId});
  });

  test(
    'Nach dem Hintergrund: die Stimme spricht wieder (neuer Abspieler)',
    () async {
      final k = AudioplayersKanal.installieren();
      final stimme = GeraeteStimme();
      await stimme.vorbereiten();
      k.nativeVerloren();
      await stimme.neuAufbauen();
      final ab = k.jetzt;

      stimme.sage(VoiceLine.lob1);
      await kurz(150);
      expect(
        k.gestartetNach(ab),
        isNotEmpty,
        reason: 'Die Stimme blieb nach dem Hintergrund stumm',
      );
    },
  );
}
