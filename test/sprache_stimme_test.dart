import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/einstellungen.dart';
import 'package:flutter_test/flutter_test.dart';

/// Abspieler-Attrappe mit künstlicher Verzögerung bei stop/setVolume, damit
/// die Rennbedingung aus Review R2b-04 sichtbar wird.
class _Attrappe implements SprachSpieler {
  final List<String> ereignisse = [];
  Object? playFehler;

  List<String> get gespielt => [
    for (final e in ereignisse)
      if (e.startsWith('play:')) e.substring(5),
  ];

  @override
  Future<void> stop() async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ereignisse.add('stop');
  }

  @override
  Future<void> setVolume(double wert) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    ereignisse.add('vol');
  }

  @override
  Future<void> play(String pfad) async {
    final fehler = playFehler;
    if (fehler != null) throw fehler;
    ereignisse.add('play:$pfad');
  }

  @override
  Future<void> ende() async {}
}

/// R2b-04: `stopp()` verhindert einen gerade startenden Clip; zwei schnelle
/// `sage()` spielen nur das zweite; Ketten halten ihre Pausen ein.
void main() {
  late _Attrappe spieler;
  late GeraeteStimme stimme;

  setUp(() {
    spieler = _Attrappe();
    stimme = GeraeteStimme(spieler: spieler);
  });

  Future<void> warte(WidgetTester tester, int ms) =>
      tester.pump(Duration(milliseconds: ms));

  testWidgets('sage spielt den Clip aus assets/voice (mit Alias)', (
    tester,
  ) async {
    stimme.sage(VoiceLine.lob1);
    await warte(tester, 100);
    expect(spieler.gespielt, ['voice/${VoiceLine.lob1}.mp3']);
    // Logikrätsel Stufe 1 teilt sich den Clip mit Stufe 0.
    stimme.sage('mg_logik_s1');
    await warte(tester, 100);
    expect(
      spieler.gespielt.last,
      'voice/${voiceFileAlias['mg_logik_s1']}.mp3',
    );
  });

  testWidgets('stopp während des Starts verhindert den Clip', (tester) async {
    stimme.sage(VoiceLine.lob1);
    await warte(tester, 3); // Startkette steckt noch im ersten stop()
    stimme.stopp();
    await warte(tester, 200);
    expect(spieler.gespielt, isEmpty, reason: 'stopp kam vor dem play');
  });

  testWidgets('zwei schnelle sage: nur der zweite Satz wird gespielt', (
    tester,
  ) async {
    stimme.sage(VoiceLine.lob1);
    await warte(tester, 3);
    stimme.sage(VoiceLine.tonTest);
    await warte(tester, 300);
    expect(spieler.gespielt, ['voice/${VoiceLine.tonTest}.mp3']);
  });

  testWidgets('fehlender Clip wirft nicht und blockiert nichts', (
    tester,
  ) async {
    spieler.playFehler = Exception('Asset fehlt');
    stimme.sage('gibt_es_nicht');
    await warte(tester, 100);
    expect(tester.takeException(), isNull);

    spieler.playFehler = null;
    stimme.sage(VoiceLine.lob1);
    await warte(tester, 100);
    expect(spieler.gespielt, ['voice/${VoiceLine.lob1}.mp3']);
  });

  testWidgets('Kette hält die Pausen ein (eingeholt: 200 ms, 150 ms)', (
    tester,
  ) async {
    stimme.sageKette(
      [VoiceLine.eingeholtHihi, VoiceLine.nameDein, VoiceLine.eingeholt],
      [200, 150],
    );
    await warte(tester, 50);
    expect(spieler.gespielt, ['voice/eingeholt_hihi.mp3']);
    await warte(tester, 180); // 230 ms: erste Pause (200) vorbei, Rest 20 ms
    await warte(tester, 100);
    expect(spieler.gespielt.length, 2, reason: 'dritter Clip erst nach 150 ms');
    expect(spieler.gespielt[1], 'voice/name_dein.mp3');
    await warte(tester, 300);
    expect(spieler.gespielt, [
      'voice/eingeholt_hihi.mp3',
      'voice/name_dein.mp3',
      'voice/eingeholt.mp3',
    ]);
  });

  testWidgets('stopp bricht eine laufende Kette ab', (tester) async {
    stimme.sageKette(
      [VoiceLine.eingeholtHihi, VoiceLine.nameDein, VoiceLine.eingeholt],
      [200, 150],
    );
    await warte(tester, 50);
    stimme.stopp();
    await warte(tester, 1000);
    expect(spieler.gespielt, ['voice/eingeholt_hihi.mp3']);
  });

  group('Namens-Baustein (Spec 6.1)', () {
    test('Chip-Namen → name_<chip>, ohne Groß/Klein und Randleerzeichen', () {
      expect(Sprache.namensBaustein('Grummel'), VoiceLine.nameGrummel);
      expect(Sprache.namensBaustein('puschel'), VoiceLine.namePuschel);
      expect(Sprache.namensBaustein('  BRUMM '), VoiceLine.nameBrumm);
      expect(Sprache.namensBaustein('Wusel'), VoiceLine.nameWusel);
    });

    test('eigener Name → name_dein („Dein Monsterchen“)', () {
      expect(Sprache.namensBaustein('Fridolin'), VoiceLine.nameDein);
      expect(Sprache.namensBaustein(''), VoiceLine.nameDein);
    });

    test('Ketten „eingeholt“ und „ende_titel“ haben den Baustein davor', () {
      final still = StilleStimme();
      Sprache.out = still;
      Sprache.einstellungen(const Einstellungen());
      addTearDown(() => Sprache.out = StilleStimme());

      Sprache.sageEingeholt('Wusel');
      expect(still.gesagt, [
        VoiceLine.eingeholtHihi,
        VoiceLine.nameWusel,
        VoiceLine.eingeholt,
      ]);
      expect(still.pausen.last, [200, 150]);

      still.gesagt.clear();
      Sprache.sageItemTitel(
        'Fridolin',
        labelIds: [VoiceLine.ilabelKrone, VoiceLine.ilabelEis],
      );
      expect(still.gesagt, [
        VoiceLine.nameDein,
        VoiceLine.itemTitel,
        VoiceLine.ilabelKrone,
        VoiceLine.ilabelEis,
      ]);
      expect(still.pausen.last, [150, 400, 300]);
    });

    test('Stumm: auch Ketten schweigen', () {
      final still = StilleStimme();
      Sprache.out = still;
      addTearDown(() {
        Sprache.out = StilleStimme();
        Sprache.einstellungen(const Einstellungen());
      });
      Sprache.einstellungen(const Einstellungen(stumm: true));
      Sprache.sageEingeholt('Wusel');
      expect(still.gesagt, isEmpty);
      expect(Sprache.stumm, isTrue);
    });
  });
}
