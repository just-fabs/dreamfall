import 'dart:math';

import 'package:dreamfall/audio/audio_kontext.dart';
import 'package:dreamfall/audio/flame_audio_out.dart';
import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/audioplayers_kanal.dart';

/// D18 / Fund B: Kein Effekt legt zur Laufzeit einen neuen Spieler an. Die
/// Zahl lebender Spieler hat eine feste Obergrenze, und die Positions-
/// Abfragen je Frame wachsen nicht (Probe H1 des Opus-Berichts: 0 → 112).
///
/// Obergrenze der Effekt-Spieler (R6-01, ein fester Spieler je Ton):
/// 6 Kurz-Töne × 3 + 10 häufige Effekte × 2 + 28 seltene Töne × 1 = 66,
/// dazu Musik (1) und Stimme (1).
const _obergrenzeEffekte = 66;

class _StummerSprachSpieler implements SprachSpieler {
  @override
  Future<void> stop() async {}
  @override
  Future<void> setVolume(double wert) async {}
  @override
  Future<void> play(String pfad) async {}
  @override
  Future<void> ende() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> frischerBgm() async {
    FlameAudio.bgm.audioPlayer = AudioPlayer()
      ..audioCache = FlameAudio.audioCache;
    await FlameAudio.bgm.audioPlayer.setAudioContext(tonKontext());
  }

  Future<void> kurz([int ms = 30]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  int lebend(AudioplayersKanal k) =>
      k.angelegt.where((id) => !k.freigegeben.contains(id)).length;

  /// Nur Spieler, die ab Aufruf-Nummer [ab] angelegt wurden (die älteren
  /// sind nach `nativeVerloren` nativ weg; ihr `dispose` scheitert schon bei
  /// `release` und taucht im Kanal nicht auf).
  int lebendNeu(AudioplayersKanal k, int ab) => [
    for (final a in k.von('create'))
      if (a.nr >= ab && !k.freigegeben.contains(a.spieler)) a.spieler,
  ].length;

  /// `getCurrentPosition`-Aufrufe, die ein Frame auslöst.
  Future<int> positionenJeFrame(AudioplayersKanal k) async {
    final b = SchedulerBinding.instance;
    final vor = k.von('getCurrentPosition').length;
    b.handleBeginFrame(Duration(milliseconds: DateTime.now().millisecond));
    b.handleDrawFrame();
    await kurz(5);
    return k.von('getCurrentPosition').length - vor;
  }

  setUp(TonProtokoll.leeren);

  test('500 beliebige Töne: Zahl lebender Spieler bleibt konstant und '
      'unter der Obergrenze', () async {
    final k = AudioplayersKanal.installieren();
    await frischerBgm();
    final out = FlameAudioOut();
    await out.preload();
    final nachStart = lebend(k);
    // + Musik-Spieler und der Platzhalter-Spieler aus `frischerBgm`.
    expect(nachStart, lessThanOrEqualTo(_obergrenzeEffekte + 2));
    expect(FlameAudioOut.maxEffektSpieler, _obergrenzeEffekte);
    expect(out.lebendeSpieler, lessThanOrEqualTo(_obergrenzeEffekte + 1));

    final rng = Random(18);
    for (var i = 0; i < 500; i++) {
      out.play(Sound.values[rng.nextInt(Sound.values.length)]);
      if (i % 25 == 0) await kurz(5);
    }
    await kurz(300);
    expect(
      lebend(k),
      nachStart,
      reason: 'Spieler zur Laufzeit angelegt: ${k.angelegt.length} gesamt',
    );
    expect(k.angelegt.length, nachStart, reason: 'nichts wurde ersetzt');
  });

  test('Positionsabfragen je Frame bleiben nach 500 Tönen begrenzt', () async {
    final k = AudioplayersKanal.installieren();
    await frischerBgm();
    final out = FlameAudioOut();
    await out.preload();
    final rng = Random(5);
    for (var i = 0; i < 500; i++) {
      out.play(Sound.values[rng.nextInt(Sound.values.length)]);
      if (i % 25 == 0) await kurz(5);
    }
    await kurz(300);
    var groesste = 0;
    for (var f = 0; f < 5; f++) {
      groesste = max(groesste, await positionenJeFrame(k));
    }
    expect(
      groesste,
      lessThanOrEqualTo(2),
      reason: 'Kanal-Aufrufe je Frame (vor dem Fix: bis 112)',
    );
  });

  test(
    'jeder Ton klingt (ein Start je Ton) und kein Spieler fordert Fokus',
    () async {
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
      final starts = k.gestartetNach(ab);
      expect(starts, hasLength(Sound.values.length));
      for (final id in k.angelegt) {
        expect(k.fokusWerte(id).toSet(), {0}, reason: 'Spieler $id');
      }
    },
  );

  test('nach dem Hintergrund: neue Spieler ersetzen alle alten, Obergrenze '
      'gilt weiter, seltene Töne klingen', () async {
    final k = AudioplayersKanal.installieren();
    await frischerBgm();
    final out = FlameAudioOut();
    await out.preload();
    out.play(Sound.win);
    await kurz(80);
    final vorher = lebend(k);

    k.nativeVerloren();
    final ab = k.jetzt;
    await out.nachHintergrund();
    await kurz(50);
    expect(vorher, greaterThan(0));
    expect(
      lebendNeu(k, ab),
      lessThanOrEqualTo(_obergrenzeEffekte + 1),
      reason: 'Leck beim Neuaufbau',
    );
    expect(out.lebendeSpieler, lebendNeu(k, ab));
    out.play(Sound.win);
    out.play(Sound.wrong);
    out.play(Sound.note0);
    await kurz(120);
    expect(k.gestartetNach(ab), hasLength(3));
    final neu = {
      for (final a in k.von('create'))
        if (a.nr >= ab) a.spieler,
    };
    expect(
      [
        for (final a in k.aufrufe.skip(ab))
          if (a.fehler && neu.contains(a.spieler)) a,
      ],
      isEmpty,
      reason: 'Aufrufe an verworfene Spieler nach dem Neuaufbau (neue Spieler)',
    );
  });

  test('Ton-Protokoll: Zähler lebender Spieler nur bei Änderung (R6-02) und '
      'nach dem Neuaufbau', () async {
    final k = AudioplayersKanal.installieren();
    await frischerBgm();
    final out = FlameAudioOut();
    await out.preload();
    TonProtokoll.leeren();
    List<String> zaehler() => [
      for (final e in TonProtokoll.ereignisse.where((e) => e.art == 'Spieler'))
        e.text,
    ];
    out.play(Sound.win);
    await kurz(60);
    expect(zaehler(), hasLength(1), reason: 'erster Ton schreibt den Stand');
    for (var i = 0; i < 20; i++) {
      out.play(Sound.values[i]);
      await kurz(5);
    }
    await kurz(60);
    expect(zaehler(), hasLength(1), reason: 'Zahl unverändert: keine Zeile');
    expect(zaehler().single, contains('lebend=${out.lebendeSpieler}'));
    // Der Zähler stimmt mit dem Kanal überein (bis auf den Platzhalter von
    // `frischerBgm`, der dort mitzählt).
    expect(lebend(k) - out.lebendeSpieler, lessThanOrEqualTo(1));
    TonProtokoll.leeren();
    k.nativeVerloren();
    final ab = k.jetzt;
    await out.nachHintergrund();
    await kurz(50);
    expect(
      zaehler().where((z) => z.contains('Neuaufbau')),
      hasLength(1),
      reason: '$zaehler',
    );
    expect(zaehler().last, contains('lebend=${lebendNeu(k, ab)}'));
  });

  test(
    'R6-06: der Sprach-Spieler zählt bei den lebenden Spielern mit',
    () async {
      AudioplayersKanal.installieren();
      await frischerBgm();
      final out = FlameAudioOut();
      await out.preload();
      final ohne = out.lebendeSpieler;
      final alt = Sprache.out;
      addTearDown(() => Sprache.out = alt);
      Sprache.out = GeraeteStimme(spieler: _StummerSprachSpieler());
      expect(out.lebendeSpieler, ohne + 1);
    },
  );
}
