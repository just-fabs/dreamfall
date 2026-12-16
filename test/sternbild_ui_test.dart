import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/minigames/sternbild.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/puzzle_sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/aufsetz_flaeche.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/sternbild_zeichnen.dart';
import 'package:dreamfall/ui/minigames/views_g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Sternbild, Oberfläche (ux-spec 10.3, Prüfpunkte MG2-3-01 bis -09, -12,
/// -13, MG2-0-13, MG2-0-14): Ablauf mit steuerbarer Uhr
/// (`tester.pump(Dauer)`), Zeichenreihenfolge als Pixelprobe, Maße,
/// TalkBack-Namen.

late SilentAudio audio;

SternbildAufgabe _bau({
  SternbildVorlage v = SternbildVorlage.kreisel,
  SternbildRegel regel = SternbildRegel.wuerfel,
  List<int>? zahlen,
  bool spiegeln = false,
  int dx = 0,
  int dy = 0,
  bool ring = true,
}) => SternbildAufgabe(
  vorlage: v,
  gespiegelt: spiegeln,
  dx: dx,
  dy: dy,
  regel: regel,
  beschriftungen: zahlen ?? [for (var i = 1; i <= v.sterne; i++) i],
  startRing: ring,
);

/// R0 wie im Mockup `sternbild-r0`: Kreisel, Würfelschilder 1–4, Startring.
SternbildPuzzle _r0() => SternbildPuzzle.ausAufgabe(0, _bau());

/// R2: Kreisel mit Zahlen 1–4.
SternbildPuzzle _r2() => SternbildPuzzle.ausAufgabe(
  2,
  _bau(v: SternbildVorlage.haus, regel: SternbildRegel.aufsteigend),
);

/// R5 wie im Mockup `sternbild-r5`: Schaf, 2, 4, …, 16, ohne Ring.
SternbildPuzzle _r5() => SternbildPuzzle.ausAufgabe(
  5,
  _bau(
    v: SternbildVorlage.schaf,
    regel: SternbildRegel.zweierschritte,
    zahlen: [2, 4, 6, 8, 10, 12, 14, 16],
    ring: false,
  ),
);

class _Rig {
  _Rig(this.tester, this.p, this.s);
  final WidgetTester tester;
  final SternbildPuzzle p;
  final double s;
  int geloest = 0;
  int gescheitert = 0;
  int hilfeGenutzt = 0;

  SternbildViewState get st =>
      tester.state<SternbildViewState>(find.byType(SternbildView));

  Offset get ursprung {
    final r = tester.getRect(find.byKey(const ValueKey('pergament')));
    return Offset(r.left - 6 * s, r.top - 33 * s);
  }

  Rect buehne(Finder f) {
    final r = tester.getRect(f);
    final o = ursprung;
    return Rect.fromLTRB(
      (r.left - o.dx) / s,
      (r.top - o.dy) / s,
      (r.right - o.dx) / s,
      (r.bottom - o.dy) / s,
    );
  }

  Finder stern(int i) => find.byKey(ValueKey('stern-$i'));

  Future<void> ms(int ms) => tester.pump(Duration(milliseconds: ms));

  /// Wartet [ms] in 20-ms-Schritten (ein langer Sprung wäre ein einziges
  /// Bild: die Uhr der Ansicht rechnet je Bild).
  Future<void> warte(int ms) async {
    for (var k = 0; k < ms ~/ 20; k++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> tipp(int i) async {
    await tester.tap(stern(i));
    await ms(10);
  }

  /// Tippt die Sterne [von] bis [bis] (ohne [bis]) der Reihe nach.
  Future<void> tippe(int von, int bis) async {
    for (var i = von; i < bis; i++) {
      await tipp(i);
    }
  }

  /// Tipp auf den Bühnenpunkt (x, y).
  Future<void> tippAn(double x, double y) async {
    final o = ursprung;
    await tester.tapAt(Offset(o.dx + x * s, o.dy + y * s));
    await ms(10);
  }
}

Future<_Rig> _pump(
  WidgetTester tester,
  SternbildPuzzle p, {
  double s = 3,
  bool los = true,
  double hoehe = 266,
}) async {
  tester.view.physicalSize = Size(180 * s, hoehe * s);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final rig = _Rig(tester, p, s);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ErklaerungKontext(
          zaehler: 0,
          onLos: null,
          child: minigameViewFor(
            p,
            scale: s,
            onSolved: () => rig.geloest++,
            onFailed: () => rig.gescheitert++,
            hilfen: hilfenNormal,
            hilfenMax: hilfenNormal,
            onHilfeGenutzt: () => rig.hilfeGenutzt++,
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 50));
  if (los) {
    await dismissIntro(tester);
    await tester.pump(const Duration(milliseconds: 50));
  }
  return rig;
}

Future<void> _atmen(WidgetTester tester) async {
  final flaeche = find.byKey(const ValueKey('atem-flaeche'));
  expect(flaeche, findsOneWidget);
  final g = await tester.startGesture(tester.getCenter(flaeche));
  await tester.pump(const Duration(milliseconds: 2600));
  await g.up();
  await tester.pump(const Duration(milliseconds: 2300));
}

/// Hilfe-Knopf, zwei Atemzüge; danach in 20-ms-Schritten, bis die Hilfe das
/// Rätsel gelöst hat.
Future<void> _hilfeBisGeloest(WidgetTester tester, SternbildPuzzle p) async {
  await tester.tap(find.byKey(const ValueKey('hilfe')));
  await tester.pump(const Duration(milliseconds: 50));
  await _atmen(tester);
  final flaeche = find.byKey(const ValueKey('atem-flaeche'));
  final g = await tester.startGesture(tester.getCenter(flaeche));
  await tester.pump(const Duration(milliseconds: 2600));
  await g.up();
  for (var i = 0; i < 400 && !p.solved; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Wie [_hilfeBisGeloest], hört aber auf, sobald der Begleiter da ist.
Future<void> _hilfeBisBegleiter(
  WidgetTester tester,
  double? Function() helperStart,
) async {
  await tester.tap(find.byKey(const ValueKey('hilfe')));
  await tester.pump(const Duration(milliseconds: 50));
  await _atmen(tester);
  final flaeche = find.byKey(const ValueKey('atem-flaeche'));
  final g = await tester.startGesture(tester.getCenter(flaeche));
  await tester.pump(const Duration(milliseconds: 2600));
  await g.up();
  for (var i = 0; i < 300 && helperStart() == null; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(const Duration(milliseconds: 100));
}

/// Zeichnet [v] und liest ein Pixel-Bild 128 × 266 zurück (Bühnen-Pixel).
Future<List<int>> _bild(WidgetTester tester, SternbildAnsicht v) async {
  return (await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    final g = Px(canvas);
    zeichneSternbild(g, v);
    g.flush();
    final img = await rec.endRecording().toImage(128, 266);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List().toList();
  }))!;
}

int _farbe(List<int> px, int x, int y) {
  final i = (y * 128 + x) * 4;
  return (px[i] << 16) | (px[i + 1] << 8) | px[i + 2];
}

void main() {
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
    FehlerRegel.zuruecksetzen();
  });
  tearDown(() => animationenAusOverride = null);

  group('Maße (ux-spec 10.3)', () {
    test('Würfelpunkt-Schild 12 × 12, innen 10 × 10, Punkte 2 × 2 nach '
        'Würfelbild 1–5', () {
      // Eigene Erwartung aus der Spec, nicht aus dem Code.
      const punkte = {
        1: [(5, 5)],
        2: [(2, 2), (8, 8)],
        3: [(2, 2), (5, 5), (8, 8)],
        4: [(2, 2), (8, 2), (2, 8), (8, 8)],
        5: [(2, 2), (8, 2), (5, 5), (2, 8), (8, 8)],
      };
      for (var n = 1; n <= 5; n++) {
        final rows = wuerfelSchildZeilen(n);
        expect(rows.length, 12);
        expect(rows.every((r) => r.length == 12), isTrue);
        for (var y = 0; y < 12; y++) {
          for (var x = 0; x < 12; x++) {
            final rand = x == 0 || y == 0 || x == 11 || y == 11;
            final punkt = punkte[n]!.any(
              (p) => x >= p.$1 && x < p.$1 + 2 && y >= p.$2 && y < p.$2 + 2,
            );
            expect(
              rows[y][x],
              rand || punkt ? 'o' : 'p',
              reason: '$n Punkte, ($x,$y)',
            );
          }
        }
      }
    });

    test('alle 12 Vorlagen × beide Spiegelungen × Verschiebung ±6: das '
        'Lösungsbild liegt ganz im Himmel (ohne Rahmen)', () {
      for (final v in SternbildVorlage.values) {
        for (final sp in [false, true]) {
          for (final dx in [-6, 0, 6]) {
            for (final dy in [-6, 0, 6]) {
              final a = _bau(v: v, spiegeln: sp, dx: dx, dy: dy);
              final (x, y) = sternbildBildEcke(a);
              final w = a.bild.breiteImHimmel, h = a.bild.hoeheImHimmel;
              final wo = '${v.name} sp=$sp $dx,$dy: $x,$y ${w}x$h';
              expect(x, greaterThanOrEqualTo(14), reason: wo);
              expect(y, greaterThanOrEqualTo(58), reason: wo);
              expect(x + w, lessThanOrEqualTo(114), reason: wo);
              expect(y + h, lessThanOrEqualTo(212), reason: wo);
              for (final (fx, fy) in sternbildFunkelOrte(a)) {
                expect(fx, inInclusiveRange(14, 113), reason: wo);
                expect(fy, inInclusiveRange(58, 211), reason: wo);
              }
            }
          }
        }
      }
    });

    test('30 Hintergrund-Pünktchen im Himmel, alle verschieden', () {
      expect(sternbildHintergrund.length, 30);
      expect(sternbildHintergrund.toSet().length, 30);
      for (final (x, y) in sternbildHintergrund) {
        expect(x, inInclusiveRange(16, 111));
        expect(y, inInclusiveRange(60, 209));
      }
    });
  });

  group('Ablauf', () {
    testWidgets('MG2-3-01: R0 – 4 schlafende Sterne an den Punkten der '
        'Vorlage, Trefferfläche 22 × 26, Startring auf Stern 1', (
      tester,
    ) async {
      final p = _r0();
      final r = await _pump(tester, p);
      expect(p.aufgabe.anzahl, 4);
      expect(r.st.ansicht.ring, isTrue);
      expect(r.st.ansicht.wach(0), isFalse);
      for (var i = 0; i < 4; i++) {
        final tr = r.buehne(r.stern(i));
        final soll = p.aufgabe.trefferFlaeche(i);
        expect(tr.left, closeTo(soll.links, 0.01));
        expect(tr.top, closeTo(soll.oben, 0.01));
        expect(tr.width, closeTo(22, 0.01));
        expect(tr.height, closeTo(26, 0.01));
        expect(r.st.ansicht.wach(i), isFalse);
      }
      expect(r.stern(4), findsNothing);
      // Würfelschilder tragen keinen Text; keine Zahl, kein Prüfen-Knopf.
      expect(find.byKey(const ValueKey('stern-zahl-0')), findsNothing);
      expect(find.text('Prüfen'), findsNothing);
    });

    testWidgets('MG2-3-02: Tipp auf den nächsten Stern – er wacht auf, die '
        'Linie wächst in 150 ms vom vorigen, Töne note0, note1, … '
        'aufsteigend, danach wieder von vorn', (tester) async {
      final p = SternbildPuzzle.ausAufgabe(
        0,
        _bau(v: SternbildVorlage.hase, regel: SternbildRegel.aufsteigend),
      );
      final r = await _pump(tester, p);
      audio.played.clear();
      await r.tipp(0);
      expect(r.st.ansicht.wach(0), isTrue);
      expect(audio.played, [Sound.note0]);
      await r.tipp(1);
      expect(r.st.ansicht.wach(1), isTrue);
      expect(r.st.ansicht.linienAnteil(1), lessThan(0.5), reason: '10 ms');
      await r.ms(60);
      final halb = r.st.ansicht.linienAnteil(1);
      expect(halb, inInclusiveRange(0.3, 0.7), reason: '70 ms');
      await r.ms(100);
      expect(r.st.ansicht.linienAnteil(1), 1, reason: 'nach 170 ms');
      await r.tippe(2, 7);
      expect(audio.played, [
        Sound.note0,
        Sound.note1,
        Sound.note2,
        Sound.note3,
        Sound.note4,
        Sound.note0,
        Sound.note1,
      ]);
      expect(p.naechster, 7);
    });

    testWidgets('MG2-3-03: Tipp auf einen Stern außer der Reihe – er '
        'wackelt (±1 px, 4 × 50 ms), leises wrong (40 %), keine Linie; '
        'derselbe Stern bleibt dran', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.tipp(0);
      audio.played.clear();
      audio.lautstaerken.clear();
      await r.tipp(2);
      expect(p.naechster, 1, reason: 'Stern 2 bleibt dran');
      expect(r.st.ansicht.wach(2), isFalse);
      expect(r.st.ansicht.wach(1), isFalse);
      expect(audio.played, [Sound.wrong]);
      expect(audio.lautstaerken, [0.4]);
      final dx = <double>[];
      for (var k = 0; k < 4; k++) {
        dx.add(r.st.wackelDx(2));
        expect(r.st.wackelDx(1), 0, reason: 'nur der getippte wackelt');
        await r.ms(50);
      }
      expect(dx.any((d) => d != 0), isTrue);
      expect(dx.every((d) => d.abs() <= 1), isTrue);
      await r.ms(60);
      expect(r.st.wackelDx(2), 0, reason: 'einmal, dann Ruhe');
      // Kein Linie zu Stern 3, kein Strafton, nicht gescheitert.
      expect(r.st.ansicht.linienAnteil(2), 0);
      expect(r.gescheitert, 0);
      // Er bleibt antippbar: derselbe falsche Stern wackelt wieder.
      await r.tipp(2);
      expect(audio.played, [Sound.wrong, Sound.wrong]);
      expect(p.falscheTipps, 2);
      // Und der richtige Stern geht weiter.
      await r.tipp(1);
      expect(r.st.ansicht.wach(1), isTrue);
    });

    testWidgets('MG2-3-04: Tipp auf einen verbundenen Stern oder ins Leere – '
        'nichts, kein Ton, kein Wackeln', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.tippe(0, 2);
      audio.played.clear();
      await r.tipp(0);
      await r.tipp(1);
      // ins Leere: Himmel unten links, weit weg von jedem Stern und Schild
      await r.tippAn(20, 200);
      await r.tippAn(100, 62);
      expect(audio.played, isEmpty);
      expect(p.naechster, 2);
      expect(p.falscheTipps, 0);
      expect(r.st.wackelDx(0), 0);
      expect(r.st.wackelDx(1), 0);
    });

    testWidgets('Tipp auf das Schild unter dem Stern trifft den Stern '
        '(Trefferfläche Stern plus Schild)', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      final s0 = p.aufgabe.sterne[0];
      await r.tippAn(s0.x.toDouble(), s0.y + 14.0); // Mitte des Schildes
      expect(p.naechster, 1);
    });

    testWidgets('MG2-3-05: letzter Stern – Linie schließt sich, das Bild '
        'erscheint in 600 ms, die Schilder blenden in denselben 600 ms aus, '
        'danach solved und „Geschafft!“', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.tippe(0, 3);
      expect(r.st.ansicht.schildAlpha, 1);
      audio.played.clear();
      await r.tipp(3);
      expect(p.solved, isTrue);
      expect(audio.played, [Sound.note3], reason: 'solved noch nicht');
      expect(r.st.ansicht.bildAlpha, 0);
      expect(r.st.ansicht.schildAlpha, 1);
      expect(find.text('Geschafft!'), findsNothing);
      await r.ms(150); // ~160 ms: letzte Linie fertig, Schlusslinie läuft
      expect(r.st.ansicht.linienAnteil(3), 1);
      expect(r.st.ansicht.schlussAnteil, inInclusiveRange(0, 0.2));
      expect(r.st.ansicht.bildAlpha, 0);
      await r.ms(300); // ~460 ms: Bild beginnt (ab 300 ms)
      expect(r.st.ansicht.schlussAnteil, 1);
      final a = r.st.ansicht.bildAlpha;
      expect(a, inExclusiveRange(0, 1), reason: 'Bild blendet ein');
      expect(
        r.st.ansicht.schildAlpha,
        closeTo(1 - a, 0.001),
        reason: 'Schilder blenden in denselben 600 ms aus',
      );
      expect(audio.played, isNot(contains(Sound.solved)));
      await r.ms(300); // ~760 ms
      expect(r.st.ansicht.bildAlpha, inExclusiveRange(0.5, 1));
      expect(find.text('Geschafft!'), findsNothing);
      await r.ms(200); // ~960 ms
      expect(r.st.ansicht.bildAlpha, 1);
      expect(r.st.ansicht.schildAlpha, 0);
      expect(audio.played.where((s) => s == Sound.solved).length, 1);
      expect(find.text('Geschafft!'), findsOneWidget);
      expect(r.geloest, 0);
      await r.ms(1000);
      expect(r.geloest, 1);
      expect(r.gescheitert, 0);
      expect(audio.played, isNot(contains(Sound.wrong)));
    });

    testWidgets('MG2-3-05: offenes Bild (Mond) – keine Schlusslinie, das '
        'Bild erscheint schon 150 ms nach dem letzten Tipp', (tester) async {
      final p = SternbildPuzzle.ausAufgabe(
        3,
        _bau(v: SternbildVorlage.mond, regel: SternbildRegel.aufsteigend),
      );
      final r = await _pump(tester, p);
      await r.tippe(0, 6);
      expect(p.solved, isTrue);
      expect(r.st.ansicht.schlussAnteil, 0);
      await r.ms(400);
      expect(r.st.ansicht.schlussAnteil, 0, reason: 'Mond bleibt offen');
      expect(r.st.ansicht.bildAlpha, inExclusiveRange(0, 1));
      await r.ms(400);
      expect(find.text('Geschafft!'), findsOneWidget);
    });

    testWidgets('nach dem Lösen tut kein Tipp mehr etwas', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.tippe(0, 4);
      audio.played.clear();
      await r.tipp(0);
      await r.tipp(2);
      expect(audio.played, isEmpty);
      expect(p.falscheTipps, 0);
    });

    testWidgets('MG2-3-06: R2 – Schilder mit Zahlen statt Punkten (Text, '
        'Stufe 0,8), mit Zahl 1 bis n', (tester) async {
      final p = _r2();
      final r = await _pump(tester, p);
      expect(p.aufgabe.schildArt, SchildArt.zahl);
      for (var i = 0; i < 5; i++) {
        expect(find.byKey(ValueKey('stern-zahl-$i')), findsOneWidget);
        expect(
          (tester.widget<Text>(find.byKey(ValueKey('stern-zahl-$i')))).data,
          '${i + 1}',
        );
      }
      expect(r.st.ansicht.ring, isTrue);
    });

    testWidgets('MG2-3-07: R5 – 8 Sterne mit 2, 4, …, 16, ohne Startring', (
      tester,
    ) async {
      final p = _r5();
      final r = await _pump(tester, p);
      expect(p.aufgabe.anzahl, 8);
      expect(p.aufgabe.startRing, isFalse);
      final zahlen = [
        for (var i = 0; i < 8; i++)
          tester.widget<Text>(find.byKey(ValueKey('stern-zahl-$i'))).data,
      ];
      expect(zahlen, ['2', '4', '6', '8', '10', '12', '14', '16']);
      // Zweistellige Zahlen: Schild 13 × 9.
      expect(
        p.aufgabe.schildFlaeche(4).rechts - p.aufgabe.schildFlaeche(4).links,
        13,
      );
      await r.tippe(0, 8);
      expect(p.solved, isTrue);
    });

    testWidgets('MG2-3-08: R6 – rückwärts: richtig ist die nächstkleinere '
        'Zahl; mit Lücken: die nächstgrößere', (tester) async {
      final rueck = SternbildPuzzle.ausAufgabe(
        6,
        _bau(
          v: SternbildVorlage.hase,
          regel: SternbildRegel.rueckwaerts,
          zahlen: [10, 9, 8, 7, 6, 5, 4, 3, 2, 1],
          ring: false,
        ),
      );
      final r = await _pump(tester, rueck);
      await r.tippe(0, 10);
      expect(rueck.solved, isTrue);
      expect(rueck.falscheTipps, 0);
      await tester.pumpWidget(const SizedBox());
      final luecken = SternbildPuzzle.ausAufgabe(
        6,
        _bau(
          v: SternbildVorlage.hase,
          regel: SternbildRegel.luecken,
          zahlen: [2, 3, 5, 8, 9, 12, 14, 15, 18, 20],
          ring: false,
        ),
      );
      final r2 = await _pump(tester, luecken);
      await r2.tippe(0, 10);
      expect(luecken.solved, isTrue);
      expect(luecken.falscheTipps, 0);
    });
  });

  group('Zeichenreihenfolge (MG2-3-12)', () {
    testWidgets('Schild über Linie: jedes Pixel in einem Schild gehört dem '
        'Schild, auch wo eine Linie darunter läuft (alle 12 Vorlagen, alle '
        'Linien fertig)', (tester) async {
      var unter = 0;
      for (final v in SternbildVorlage.values) {
        for (final art in [
          SternbildRegel.wuerfel,
          SternbildRegel.aufsteigend,
        ]) {
          if (art == SternbildRegel.wuerfel && v.sterne > 5) continue;
          final a = _bau(v: v, regel: art, ring: false);
          // Alle Linien bis zum letzten Stern (der letzte bleibt aus,
          // dann sind die Schilder noch ganz da).
          final ansicht = SternbildAnsicht(
            aufgabe: a,
            erreicht: [
              for (var i = 0; i < a.anzahl; i++) i < a.anzahl - 1 ? 0.0 : null,
            ],
            jetzt: 10,
          );
          final px = await _bild(tester, ansicht);
          const gold = 0xffd25e, hell = 0xfff6c2;
          for (var i = 0; i < a.anzahl; i++) {
            final sc = a.schildFlaeche(i);
            // Liegt eine Linie unter dem Schild? (Segment gegen Rechteck)
            var liegt = false;
            for (var k = 1; k < a.anzahl - 1; k++) {
              final s0 = a.sterne[k - 1], s1 = a.sterne[k];
              if (sc.schneidetStrecke(
                s0.x.toDouble(),
                s0.y.toDouble(),
                s1.x.toDouble(),
                s1.y.toDouble(),
              )) {
                liegt = true;
              }
            }
            if (liegt) unter++;
            for (var y = sc.oben.toInt(); y < sc.unten.toInt(); y++) {
              for (var x = sc.links.toInt(); x < sc.rechts.toInt(); x++) {
                final c = _farbe(px, x, y);
                expect(
                  c == gold || c == hell,
                  isFalse,
                  reason: '${v.name} ${art.name}: Schild $i Pixel $x,$y',
                );
              }
            }
          }
        }
      }
      expect(
        unter,
        greaterThan(0),
        reason: 'es gibt Fälle mit Linie unter dem Schild',
      );
    });
  });

  group('Startring (MG2-3-01, Mockup sternbild-r0)', () {
    // Ring oben über Stern 1: Pixel (x, y − 9) ist Gold, wo der Ring liegt.
    Future<bool> ringDa(
      WidgetTester tester,
      SternbildAufgabe a,
      List<double?> e,
    ) async {
      final px = await _bild(
        tester,
        SternbildAnsicht(aufgabe: a, erreicht: e, jetzt: 10),
      );
      final s = a.sterne[0];
      return _farbe(px, s.x, s.y - 9) == 0xffd25e;
    }

    testWidgets('R0: der Ring liegt auf Stern 1, solange nicht alle Sterne '
        'verbunden sind (auch wenn Stern 1 und 2 schon wach sind); auf dem '
        'Lösungsbild liegt er nicht', (tester) async {
      final a = _bau();
      expect(await ringDa(tester, a, [null, null, null, null]), isTrue);
      expect(await ringDa(tester, a, [0, 0, null, null]), isTrue);
      expect(await ringDa(tester, a, [0, 0, 0, null]), isTrue);
      expect(await ringDa(tester, a, [0, 0, 0, 0]), isFalse);
    });

    testWidgets('R5: kein Ring', (tester) async {
      final a = _bau(
        v: SternbildVorlage.schaf,
        regel: SternbildRegel.zweierschritte,
        zahlen: [2, 4, 6, 8, 10, 12, 14, 16],
        ring: false,
      );
      expect(
        await ringDa(tester, a, [for (var i = 0; i < 8; i++) null]),
        isFalse,
      );
    });
  });

  group('Hilfe (MG2-3-09)', () {
    testWidgets('Linie läuft Stern für Stern (je 150 ms, mit Ton), dann das '
        'Bild, die Schilder blenden aus, 1 s, „Geschafft!“', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.tippe(0, 1);
      audio.played.clear();
      await _hilfeBisGeloest(tester, p);
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(r.hilfeGenutzt, 1);
      final e = r.st.erreicht;
      // Stern 2, 3, 4 wachen im Abstand von 150 ms auf.
      expect(e[1]! - e[0]!, greaterThan(0));
      expect(e[2]! - e[1]!, closeTo(0.15, 0.001));
      expect(e[3]! - e[2]!, closeTo(0.15, 0.001));
      // Gerade gelöst: nur der erste Hilfe-Stern ist wach.
      expect(r.st.ansicht.wach(1), isTrue);
      expect(r.st.ansicht.wach(3), isFalse);
      expect(r.st.ansicht.schildAlpha, 1);
      final noten = audio.played.where(
        (s) => const [
          Sound.note0,
          Sound.note1,
          Sound.note2,
          Sound.note3,
          Sound.note4,
        ].contains(s),
      );
      await r.ms(20);
      expect(noten.length, 1, reason: 'bis jetzt erst Stern 2');
      await r.warte(500); // alle Sterne wach, Schlusslinie läuft
      expect(r.st.ansicht.wach(3), isTrue);
      expect(audio.played.where((s) => s.name.startsWith('note')).toList(), [
        Sound.note1,
        Sound.note2,
        Sound.note3,
      ], reason: 'Töne der Hilfe: Stern 2, 3, 4 aufsteigend');
      // 3 Sterne · 150 ms + Schlusslinie 150 ms + Bild 600 ms = 1,2 s
      await r.warte(900);
      expect(r.st.ansicht.bildAlpha, 1);
      expect(r.st.ansicht.schildAlpha, 0);
      expect(find.text('Geschafft!'), findsNothing, reason: 'Bild steht 1 s');
      await r.warte(1000);
      expect(find.text('Geschafft!'), findsOneWidget);
      await r.warte(1000);
      expect(r.geloest, 1);
    });

    testWidgets('RN2-03: Tipp während der Hilfe tut nichts (kein Stern, '
        'kein Ton)', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await _hilfeBisBegleiter(tester, () => r.st.helperStart);
      expect(r.st.helperStart, isNotNull, reason: 'Begleiter ist da');
      audio.played.clear();
      expect(p.naechster, 0);
      // Echter Tipp (trifft die Sperrschicht der Hilfe) und das Aufsetz-
      // Ereignis der Fläche direkt (die Sperre in `_tippe` selbst).
      for (final i in [0, 2]) {
        // 0 ist der richtige nächste Stern, 2 ein falscher.
        await r.tipp(i);
        tester
            .widget<AufsetzFlaeche>(
              find.descendant(
                of: r.stern(i),
                matching: find.byType(AufsetzFlaeche),
              ),
            )
            .beimAufsetzen();
        await r.ms(10);
      }
      expect(p.naechster, 0);
      expect(r.st.erreicht.whereType<double>(), isEmpty);
      expect(audio.played, isEmpty);
      for (var i = 0; i < 400 && !p.solved; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(r.hilfeGenutzt, 1);
    });

    testWidgets('Hilfe auf dem frischen Himmel verbindet alle Sterne', (
      tester,
    ) async {
      final p = _r5();
      final r = await _pump(tester, p);
      await _hilfeBisGeloest(tester, p);
      expect(p.verbundene, 8);
      // 8 Linien · 150 ms + Schlusslinie + Bild 600 ms + 1 s + 0,9 s.
      await r.warte(4500);
      expect(r.geloest, 1);
    });
  });

  group('„Animationen entfernen“ (MG2-0-13, MG2-3-13)', () {
    testWidgets('letzter Stern verbunden: Bild steht sofort da, kein Schild '
        'mehr, „Geschafft!“ sofort; kein Wackeln, Ring steht still', (
      tester,
    ) async {
      animationenAusOverride = true;
      final p = _r0();
      final r = await _pump(tester, p);
      expect(r.st.ringPuls, 1);
      await r.tipp(2); // außer der Reihe
      expect(p.falscheTipps, 1);
      for (var k = 0; k < 5; k++) {
        expect(r.st.wackelDx(2), 0);
        await r.ms(30);
      }
      await r.tippe(0, 4);
      expect(p.solved, isTrue);
      expect(r.st.ansicht.bildAlpha, 1);
      expect(r.st.ansicht.schildAlpha, 0);
      expect(r.st.ansicht.linienAnteil(1), 1);
      expect(r.st.ansicht.schlussAnteil, 1);
      expect(find.text('Geschafft!'), findsOneWidget);
    });

    testWidgets('Zahlen-Schilder sind sofort weg, wenn der Letzte '
        'verbunden ist', (tester) async {
      animationenAusOverride = true;
      final p = _r2();
      final r = await _pump(tester, p);
      await r.tippe(0, 5);
      final o = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('stern-zahl-0')),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(o.opacity, 0);
    });

    testWidgets('Hilfe: alles steht sofort da, 1 s, „Geschafft!“', (
      tester,
    ) async {
      animationenAusOverride = true;
      final p = _r0();
      final r = await _pump(tester, p);
      await _hilfeBisGeloest(tester, p);
      expect(r.st.ansicht.bildAlpha, 1);
      expect(r.st.ansicht.schildAlpha, 0);
      expect(find.text('Geschafft!'), findsNothing);
      await r.ms(1100);
      expect(find.text('Geschafft!'), findsOneWidget);
    });
  });

  group('TalkBack (MG2-0-14)', () {
    testWidgets('Würfel: „Stern mit 3 Punkten“, nach dem Antippen „…, '
        'verbunden“; nach dem Lösen „Ein Haus!“', (tester) async {
      final semantik = tester.ensureSemantics();
      final p = SternbildPuzzle.ausAufgabe(1, _bau(v: SternbildVorlage.haus));
      final r = await _pump(tester, p);
      expect(find.bySemanticsLabel('Stern mit 3 Punkten'), findsOneWidget);
      expect(find.bySemanticsLabel('Stern mit 1 Punkt'), findsOneWidget);
      await r.tipp(0);
      expect(
        find.bySemanticsLabel('Stern mit 1 Punkt, verbunden'),
        findsOneWidget,
      );
      await r.tippe(1, 5);
      await r.ms(100);
      expect(find.bySemanticsLabel('Ein Haus!'), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('Zahl: „Stern 12“, nach dem Antippen „Stern 12, '
        'verbunden“; Ente heißt „Eine Ente!“', (tester) async {
      final semantik = tester.ensureSemantics();
      final p = SternbildPuzzle.ausAufgabe(
        2,
        _bau(
          v: SternbildVorlage.ente,
          regel: SternbildRegel.aufsteigend,
          zahlen: [1, 2, 3, 4, 5, 6, 7, 12],
        ),
      );
      final r = await _pump(tester, p);
      expect(find.bySemanticsLabel('Stern 12'), findsOneWidget);
      await r.tippe(0, 7);
      await r.tipp(7);
      await r.ms(100);
      expect(find.bySemanticsLabel('Eine Ente!'), findsOneWidget);
      semantik.dispose();
    });
  });

  group('Treffer (MG2-0-12 im Test, am Gerät offen)', () {
    for (final s in const [1.8, 2.0, 2.29, 2.67, 3.0]) {
      testWidgets('Maßstab $s: jede Trefferfläche ≥ 48 dp (ab 2,29) und '
          'etwa 22 × 26 Bühnen-px, enthält den Stern', (tester) async {
        final p = _r5();
        final r = await _pump(tester, p, s: s);
        for (var i = 0; i < p.aufgabe.anzahl; i++) {
          final tr = r.buehne(r.stern(i));
          if (s >= 2.29) {
            expect(tr.width * s, greaterThanOrEqualTo(47.9), reason: 'Stern $i');
            expect(tr.height * s, greaterThanOrEqualTo(47.9), reason: 'Stern $i');
          }
          final st = p.aufgabe.sterne[i];
          expect(tr.contains(Offset(st.x.toDouble(), st.y.toDouble())), isTrue);
          expect(tr.width, greaterThanOrEqualTo(22 - 1.01));
          expect(tr.height, greaterThanOrEqualTo(26 - 2.01));
        }
      });
    }
  });

  group('Trefferflächen aller 12 Vorlagen in dp (MS2-01)', () {
    /// Kleinste Seite aller Trefferflächen einer Aufgabe in dp (Fenster dp =
    /// Pixel, Maßstab [s] = Pixelbreite / 168 / dpr, siehe Spec 10.0).
    Future<double> kleinste(
      WidgetTester tester,
      SternbildVorlage v,
      double s, {
      bool gespiegelt = false,
    }) async {
      final p = SternbildPuzzle.ausAufgabe(
        2,
        _bau(v: v, regel: SternbildRegel.aufsteigend, spiegeln: gespiegelt),
      );
      final r = await _pump(tester, p, s: s);
      var klein = double.infinity;
      for (var i = 0; i < p.aufgabe.anzahl; i++) {
        final tr = r.buehne(r.stern(i));
        klein = min(klein, min(tr.width, tr.height) * s);
      }
      await tester.pumpWidget(const SizedBox());
      return klein;
    }

    testWidgets('MS2-01: bei 412 dp (Maßstab 2,29) ist jede Trefferfläche '
        'jeder der 12 Vorlagen mindestens 48 dp, auch gespiegelt', (
      tester,
    ) async {
      for (final v in SternbildVorlage.values) {
        for (final g in [false, true]) {
          final k = await kleinste(tester, v, 6 / 2.625, gespiegelt: g);
          expect(k, greaterThanOrEqualTo(47.9), reason: '${v.name} $g: $k dp');
        }
      }
    });

    testWidgets('MS2-01: bei 360 dp (Maßstab 2,0) bleiben vier bekannte '
        'Ausnahmen unter 48 dp, mit ihrem echten Kleinstwert', (tester) async {
      // Zwei Sterne, deren Mitten in einer Achse weniger als 24 px (Stern-Kumpel
      // 22 px) auseinander liegen, teilen sich die Fläche in der Mitte. 360 dp
      // ist kein Zielfall (D28 Nachtrag 4, Regel 8).
      const bekannt = {
        'sternKumpel': 44.0,
        'ente': 46.0,
        'schaf': 46.0,
        'schafGross': 46.0,
      };
      for (final v in SternbildVorlage.values) {
        final k = await kleinste(tester, v, 2.0);
        if (bekannt.containsKey(v.name)) {
          expect(k, closeTo(bekannt[v.name]!, 0.05), reason: v.name);
        } else {
          expect(k, greaterThanOrEqualTo(47.9), reason: '${v.name}: $k dp');
        }
      }
    });
  });

  group('Trefferflächen überlappen nicht (MG2-3-04)', () {
    testWidgets('alle 12 Vorlagen, Maßstab 2,0 / 2,29 / 3,0: keine zwei '
        'Flächen überlappen, jede enthält ihren Stern', (tester) async {
      for (final s in const [2.0, 2.29, 3.0]) {
        for (final v in SternbildVorlage.values) {
          final p = SternbildPuzzle.ausAufgabe(
            2,
            _bau(v: v, regel: SternbildRegel.aufsteigend),
          );
          final r = await _pump(tester, p, s: s);
          final f = [
            for (var i = 0; i < p.aufgabe.anzahl; i++) r.st.trefferRechteck(i),
          ];
          for (var i = 0; i < f.length; i++) {
            final st = p.aufgabe.sterne[i];
            expect(f[i].contains(Offset(st.x.toDouble(), st.y.toDouble())), isTrue);
            // Ab 412 dp (2,29) gibt es keine Fläche unter 48 dp (MS2-01).
            if (s >= 2.29) {
              expect(f[i].width * s, greaterThanOrEqualTo(47.9), reason: '${v.name} s=$s');
              expect(f[i].height * s, greaterThanOrEqualTo(47.9), reason: '${v.name} s=$s');
            }
            for (var j = i + 1; j < f.length; j++) {
              final u = f[i].intersect(f[j]);
              expect(
                u.width <= 0.001 || u.height <= 0.001,
                isTrue,
                reason: '${v.name} s=$s Fläche $i und $j',
              );
            }
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  });

  group('Erklärbild (10.3)', () {
    testWidgets('Erklärung zeigt das Sternbild-Bild ohne Fehler', (
      tester,
    ) async {
      final p = _r0();
      await _pump(tester, p, los: false);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
    });

    testWidgets('Pixelprobe: bei 0 s drei schlafende Sterne mit '
        'Würfelschild 1, 2, 3 bei x 34 / 58 / 82, y 66; ab 0,9 s sind alle '
        'verbunden', (tester) async {
      Future<List<int>> bild(double zeit) async {
        return (await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final g = Px(ui.Canvas(rec));
          zeichneSternbildErklaerung(g, zeit);
          g.flush();
          final img = await rec.endRecording().toImage(128, 266);
          final d = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          return d!.buffer.asUint8List().toList();
        }))!;
      }

      final anfang = await bild(0.1);
      // Schild 1 (links, y 80–91): Rand Tinte bei (34, 80).
      expect(_farbe(anfang, 34, 80), 0x2b1c12);
      expect(_farbe(anfang, 58, 80), 0x2b1c12);
      expect(_farbe(anfang, 82, 80), 0x2b1c12);
      // Kein Gold zu Beginn.
      expect(_farbe(anfang, 46, 72), isNot(0xffd25e));
      final ende = await bild(1.2);
      // Linie zwischen den Sternen auf Höhe der Sternmitte (y 72/71).
      bool gold(List<int> px, int x) =>
          [_farbe(px, x, 71), _farbe(px, x, 72)].contains(0xffd25e);
      expect(gold(ende, 52), isTrue);
      expect(gold(ende, 76), isTrue);
      // Die Animation beginnt nach 1,5 s neu.
      final neu = await bild(1.6);
      expect(gold(neu, 52), isFalse);
    });
  });
}
