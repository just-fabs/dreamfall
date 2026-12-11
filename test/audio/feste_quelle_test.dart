import 'dart:math';

import 'package:dreamfall/audio/audio_kontext.dart';
import 'package:dreamfall/audio/flame_audio_out.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/audioplayers_kanal.dart';

/// R6-01: audioplayers_android 5.3.0 gibt beim Wechsel der Datei eines
/// bestehenden Spielers die alte Quelle nicht frei (falscher Ton, 30-s-
/// Hänger, Dauerstille). Darum bekommt jeder Spieler genau eine Datei, die
/// nie wechselt. Der Kanal-Harness bildet das Plugin-Verhalten nach.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> frischerBgm() async {
    FlameAudio.bgm.audioPlayer = AudioPlayer()
      ..audioCache = FlameAudio.audioCache;
    await FlameAudio.bgm.audioPlayer.setAudioContext(tonKontext());
  }

  Future<void> kurz([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  setUp(TonProtokoll.leeren);

  test(
    '500 Töne: kein Spieler bekommt je eine zweite, andere Quelle',
    () async {
      final k = AudioplayersKanal.installieren();
      await frischerBgm();
      final out = FlameAudioOut();
      await out.preload();
      final rng = Random(47);
      for (var i = 0; i < 500; i++) {
        out.play(Sound.values[rng.nextInt(Sound.values.length)]);
        if (i % 20 == 0) await kurz(5);
      }
      await kurz(300);
      expect(
        k.quellwechsel,
        isEmpty,
        reason: 'Quellwechsel: ${k.quellwechsel}',
      );
      for (final e in k.zuordnung.entries) {
        expect(e.value, hasLength(1), reason: 'Spieler ${e.key}: ${e.value}');
      }
    },
  );

  test('jeder Ton startet einen Spieler mit genau seiner Datei', () async {
    final k = AudioplayersKanal.installieren();
    await frischerBgm();
    final out = FlameAudioOut();
    await out.preload();
    final ab = k.jetzt;
    for (final s in Sound.values) {
      out.play(s);
      await kurz(25);
    }
    await kurz(100);
    final dateien = [
      for (final a in k.gestartetNach(ab)) k.quelleVon(a.spieler!),
    ];
    expect(dateien, [for (final s in Sound.values) s.datei]);
  });

  test(
    'nach dem Hintergrund: weiter kein Quellwechsel, richtige Dateien',
    () async {
      final k = AudioplayersKanal.installieren();
      await frischerBgm();
      final out = FlameAudioOut();
      await out.preload();
      for (final s in [Sound.win, Sound.hund1, Sound.grummelBlorp]) {
        out.play(s);
        await kurz(30);
      }
      k.nativeVerloren();
      final ab = k.jetzt;
      await out.nachHintergrund();
      for (final s in [Sound.win, Sound.hund1, Sound.grummelBlorp, Sound.tap]) {
        out.play(s);
        await kurz(30);
      }
      await kurz(100);
      expect(k.quellwechsel, isEmpty, reason: '${k.quellwechsel}');
      expect(
        [for (final a in k.gestartetNach(ab)) k.quelleVon(a.spieler!)],
        [
          Sound.win,
          Sound.hund1,
          Sound.grummelBlorp,
          Sound.tap,
        ].map((s) => s.datei).toList(),
      );
    },
  );
}
