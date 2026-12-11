import 'package:dreamfall/audio/frame_statistik.dart';
import 'package:dreamfall/audio/ton_protokoll.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _ms(int n) => Duration(milliseconds: n);

void main() {
  var jetzt = 0;
  setUp(() {
    jetzt = 0;
    TonProtokoll.uhrFuerTest = () => jetzt;
    TonProtokoll.leeren();
    FrameStatistik.zuruecksetzen();
  });
  tearDown(() {
    TonProtokoll.uhrFuerTest = null;
    FrameStatistik.zuruecksetzen();
  });

  List<String> zeilen() => [
    for (final e in TonProtokoll.ereignisse.where((e) => e.art == 'Frames'))
      e.text,
  ];

  test('alle 10 s eine Zeile: Frames, längster Frame, Frames über 32 ms', () {
    jetzt = 1000;
    FrameStatistik.aufnehmen([_ms(10), _ms(20), _ms(50)]);
    jetzt = 6000;
    FrameStatistik.aufnehmen([_ms(33), _ms(5)]);
    expect(zeilen(), isEmpty, reason: 'Fenster ist noch nicht um');
    jetzt = 11500;
    FrameStatistik.aufnehmen([_ms(40)]);
    expect(zeilen(), hasLength(1));
    expect(zeilen().single, contains('n=6'));
    expect(zeilen().single, contains('längster=50 ms'));
    expect(zeilen().single, contains('über16ms=4'));
    expect(zeilen().single, contains('über32ms=3'));
  });

  test('nach der Zeile beginnt ein neues Fenster bei null', () {
    jetzt = 0;
    FrameStatistik.aufnehmen([_ms(60)]);
    jetzt = 10000;
    FrameStatistik.aufnehmen([_ms(8)]);
    expect(zeilen(), hasLength(1));
    jetzt = 20000;
    FrameStatistik.aufnehmen([_ms(9)]);
    expect(zeilen(), hasLength(2));
    expect(zeilen().last, contains('n=1'));
    expect(zeilen().last, contains('längster=9 ms'));
    expect(zeilen().last, contains('über16ms=0'));
    expect(zeilen().last, contains('über32ms=0'));
  });
}
