import 'dart:math';
import 'dart:ui' as ui;

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/minigames/spiegel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/aufsetz_flaeche.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/spiegel_zeichnen.dart';
import 'package:dreamfall/ui/minigames/views_f.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Spiegelbild, Oberfläche (ux-spec 10.2, Prüfpunkte MG2-2-01 bis -07, -11,
/// MG2-0-13): Ablauf mit steuerbarer Uhr (`tester.pump(Dauer)`), Layout nach
/// dem Mockup, Trefferflächen mit halber Fuge, TalkBack-Namen.

late SilentAudio audio;

/// Aufgabe aus Zeilen: `.` leer, `S` Stern, `M` Mond.
SpiegelAufgabe _aufgabe(List<String> zeilen, {int farben = 1}) =>
    SpiegelAufgabe(
      spalten: zeilen.first.length,
      reihen: zeilen.length,
      farben: farben,
      vorlage: [
        for (final z in zeilen)
          for (final c in z.split(''))
            switch (c) {
              'S' => SpiegelFeld.stern,
              'M' => SpiegelFeld.mond,
              _ => SpiegelFeld.leer,
            },
      ],
    );

/// R0 wie im Mockup `spiegel-r0`: Vorlage Stern oben links und Mitte rechts.
SpiegelPuzzle _r0() =>
    SpiegelPuzzle.ausAufgabe(0, _aufgabe(['S..', '..S', '...']));

/// R5 wie im Mockup `spiegel-r5` (5 × 4, Stern und Mond).
SpiegelPuzzle _r5() => SpiegelPuzzle.ausAufgabe(
  5,
  _aufgabe(['S..S.', '.S.M.', '....S', '..M..'], farben: 2),
);

class _Rig {
  _Rig(this.tester, this.p, this.s);
  final WidgetTester tester;
  final SpiegelPuzzle p;
  final double s;
  int geloest = 0;
  int gescheitert = 0;
  int hilfeGenutzt = 0;

  SpiegelViewState get st =>
      tester.state<SpiegelViewState>(find.byType(SpiegelView));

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

  Finder feld(int i) => find.byKey(ValueKey('spiegel-feld-$i'));

  Future<void> ms(int ms) => tester.pump(Duration(milliseconds: ms));

  Future<void> tipp(int i) async {
    await tester.tap(feld(i));
    await ms(10);
  }

  /// Schaltet Feld [i] so oft weiter, bis es [ziel] zeigt.
  Future<void> setze(int i, SpiegelFeld ziel) async {
    for (var n = 0; p.feld(i) != ziel; n++) {
      expect(n, lessThan(3));
      await tipp(i);
    }
  }

  /// Alle Felder auf das Spiegelbild, das letzte Feld NICHT (zum Prüfen vor
  /// dem Lösen). Gibt dessen Nummer zurück.
  Future<int> alleBisAufEins() async {
    final offen = [
      for (var i = 0; i < p.aufgabe.felder; i++)
        if (p.feld(i) != p.aufgabe.loesung[i]) i,
    ];
    final letztes = offen.last;
    for (final i in offen.take(offen.length - 1)) {
      await setze(i, p.aufgabe.loesung[i]);
    }
    return letztes;
  }

  Future<void> loese() async {
    for (var i = 0; i < p.aufgabe.felder; i++) {
      await setze(i, p.aufgabe.loesung[i]);
    }
  }

  Future<void> bisHilfeGeloest() async {
    for (var i = 0; i < 160 && !p.solved; i++) {
      await ms(50);
    }
  }
}

Future<_Rig> _pump(
  WidgetTester tester,
  SpiegelPuzzle p, {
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
/// Rätsel gelöst hat (so ist der Zeitpunkt auf 20 ms genau bekannt).
Future<void> _hilfeBisGeloest(WidgetTester tester, SpiegelPuzzle p) async {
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

/// Wie [_hilfeBisGeloest], hört aber auf, sobald der Begleiter da ist
/// (`helperStart` gesetzt): die Zeit, in der die Hilfe noch nichts getan hat.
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

/// Zeichnet [a] und liest ein Pixel-Bild 128 × 266 zurück.
Future<List<int>> _spiegelBild(WidgetTester tester, SpiegelAnsicht a) async {
  return (await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    final g = Px(ui.Canvas(rec));
    zeichneSpiegel(g, a);
    g.flush();
    final img = await rec.endRecording().toImage(128, 266);
    final d = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    return d!.buffer.asUint8List().toList();
  }))!;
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

  group('Layout (ux-spec 10.2, Mockup spiegel-r0 / spiegel-r5)', () {
    test('R0: Vorlage y 61–131, Ufer, Teich y 139–209 (Beispiel 3 × 3)', () {
      final l = SpiegelLayout.fuer(spiegelRaenge[0]);
      expect(l.feld, 22);
      expect(l.vorlageFeld(0).top, 61);
      expect(l.vorlageFeld(6).bottom, 131);
      expect(l.teichFeld(0).top, 139);
      expect(l.teichFeld(6).bottom, 209);
      expect(l.uferY, 132);
    });

    test(
      'R5: Felder 17, Vorlage y 57–131, Teich y 139–213 (Beispiel 5 × 4)',
      () {
        final l = SpiegelLayout.fuer(spiegelRaenge[5]);
        expect(l.feld, 17);
        expect(l.vorlageFeld(0).top, 57);
        expect(l.vorlageFeld(15).bottom, 131);
        expect(l.teichFeld(0).top, 139);
        expect(l.teichFeld(15).bottom, 213);
        // Mockup: Raster mittig (x 17–110); der Spec-Text nennt 18–111.
        expect(l.vorlageFeld(0).left, 17);
        expect(l.vorlageFeld(4).right, 110);
      },
    );

    for (var rang = 0; rang <= 6; rang++) {
      test('R$rang: alles im Spielfeld x 12–116, y 56–214, Fuge ≥ 2 px, '
          'Trefferfläche = Feld + halbe Fuge, ≥ 19 × 19, ohne Lücke und '
          'Überlappung', () {
        final cfg = spiegelRaenge[rang];
        final l = SpiegelLayout.fuer(cfg);
        const feld = Rect.fromLTRB(12, 56, 116, 214);
        final n = cfg.spalten * cfg.reihen;
        for (var i = 0; i < n; i++) {
          for (final r in [l.vorlageFeld(i), l.teichFeld(i)]) {
            expect(r.width, l.feld);
            expect(feld.contains(r.topLeft), isTrue);
            expect(r.right <= feld.right && r.bottom <= feld.bottom, isTrue);
          }
          final t = l.teichTreffer(i);
          expect(t.width, l.feld + 2);
          expect(t.height, l.feld + 2);
          expect(t.width, greaterThanOrEqualTo(19));
          expect(t.contains(l.teichFeld(i).center), isTrue);
          if (i % cfg.spalten < cfg.spalten - 1) {
            final nachbar = l.teichTreffer(i + 1);
            expect(t.right, nachbar.left, reason: 'Fuge gehört je zur Hälfte');
            expect(t.overlaps(nachbar), isFalse);
            expect(l.teichFeld(i + 1).left - l.teichFeld(i).right, 2);
          }
          if (i + cfg.spalten < n) {
            final unten = l.teichTreffer(i + cfg.spalten);
            expect(t.bottom, unten.top);
            expect(t.overlaps(unten), isFalse);
          }
        }
        // Vorlage, Ufer, Teich übereinander, ohne Überlappung.
        expect(l.uferY, greaterThan(l.vorlageFeld(n - 1).bottom));
        expect(l.teichY, l.uferY + 6);
        expect(l.teichFeld(n - 1).bottom + 1, lessThanOrEqualTo(214));
      });
    }
  });

  group('Ablauf', () {
    testWidgets('MG2-2-01: R0 – Vorlage 3 × 3 mit 2 Stern-Feldern, Ufer, '
        'leerer Teich 3 × 3; 9 Felder an den Plätzen des Layouts', (
      tester,
    ) async {
      final p = SpiegelPuzzle.generate(0, Random(1));
      final r = await _pump(tester, p);
      expect(p.aufgabe.spalten, 3);
      expect(p.aufgabe.reihen, 3);
      expect(p.aufgabe.felderAn, 2);
      expect(p.teich.every((f) => f == SpiegelFeld.leer), isTrue);
      final l = r.st.layout;
      for (var i = 0; i < 9; i++) {
        final tr = r.buehne(r.feld(i));
        final soll = l.teichTreffer(i);
        expect(tr.left, closeTo(soll.left, 0.01));
        expect(tr.top, closeTo(soll.top, 0.01));
        expect(tr.width, closeTo(24, 0.01));
        expect(tr.height, closeTo(24, 0.01));
      }
      expect(find.byKey(const ValueKey('spiegel-feld-9')), findsNothing);
      // Kein Prüfen-Knopf: nur Felder, Vorlage und der Hilfe-Knopf.
      expect(find.text('Prüfen'), findsNothing);
    });

    testWidgets('MG2-2-02: R0–R3 – leer → Stern → leer, jeder Tipp ein '
        'leises tap', (tester) async {
      for (final rang in [0, 1, 2, 3]) {
        audio.played.clear();
        audio.lautstaerken.clear();
        final p = SpiegelPuzzle.generate(rang, Random(rang));
        final r = await _pump(tester, p);
        // Ein Feld, das in der Lösung leer ist, damit nichts gelöst wird.
        final i = p.aufgabe.loesung.indexOf(SpiegelFeld.leer);
        expect(p.feld(i), SpiegelFeld.leer);
        await r.tipp(i);
        expect(p.feld(i), SpiegelFeld.stern, reason: 'R$rang');
        await r.tipp(i);
        expect(p.feld(i), SpiegelFeld.leer, reason: 'R$rang');
        await r.tipp(i);
        expect(p.feld(i), SpiegelFeld.stern, reason: 'R$rang');
        expect(
          audio.played.where((s) => s == Sound.tap).length,
          greaterThanOrEqualTo(3),
        );
        // Das leise tap: 40 % Lautstärke bei jedem Tipp auf den Teich.
        for (var k = 0; k < audio.played.length; k++) {
          if (audio.played[k] == Sound.tap && k >= audio.played.length - 3) {
            expect(audio.lautstaerken[k], 0.4, reason: 'leises tap, 40 %');
          }
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('MG2-2-03: R4–R6 – leer → Stern → Mond → leer', (tester) async {
      for (final rang in [4, 5, 6]) {
        final p = SpiegelPuzzle.generate(rang, Random(rang));
        final r = await _pump(tester, p);
        final i = p.aufgabe.loesung.indexOf(SpiegelFeld.leer);
        await r.tipp(i);
        expect(p.feld(i), SpiegelFeld.stern, reason: 'R$rang');
        await r.tipp(i);
        expect(p.feld(i), SpiegelFeld.mond, reason: 'R$rang');
        await r.tipp(i);
        expect(p.feld(i), SpiegelFeld.leer, reason: 'R$rang');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('MG2-2-04: der Teich zeigt das Spiegelbild – Welle 500 ms '
        'von oben nach unten, dann `solved` und „Geschafft!“', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      final letztes = await r.alleBisAufEins();
      expect(p.solved, isFalse);
      audio.played.clear();
      await r.tipp(letztes);
      expect(p.solved, isTrue);
      expect(r.st.welleSeit, isNotNull, reason: 'Welle läuft');
      expect(
        audio.played,
        isNot(contains(Sound.solved)),
        reason: 'solved erst nach der Welle',
      );
      expect(find.text('Geschafft!'), findsNothing);
      await r.ms(400);
      expect(r.st.welleSeit, isNotNull);
      expect(audio.played, isNot(contains(Sound.solved)));
      await r.ms(200); // 610 ms nach dem Tipp: Welle vorbei
      expect(r.st.welleSeit, isNull);
      expect(audio.played.where((s) => s == Sound.solved).length, 1);
      expect(find.text('Geschafft!'), findsOneWidget);
      expect(r.geloest, 0, reason: 'Karte zu erst nach 0,9 s');
      await r.ms(1000);
      expect(r.geloest, 1);
      expect(r.gescheitert, 0);
      expect(audio.played, isNot(contains(Sound.wrong)));
    });

    testWidgets('RN2-02: die Welle läuft von oben nach unten (Reihe 1 blitzt '
        'zuerst, die letzte Reihe zuletzt)', (tester) async {
      final l = SpiegelLayout(3, 3);
      final leer = List.filled(9, SpiegelFeld.leer);
      // Blitz einer leeren Teich-Reihe: Feldmitte in `#fff6c2`.
      Future<List<bool>> blitzt(double seit) async {
        final px = await _spiegelBild(
          tester,
          SpiegelAnsicht(
            layout: l,
            vorlage: leer,
            teich: leer,
            welleSeit: seit,
          ),
        );
        return [
          for (var reihe = 0; reihe < 3; reihe++)
            () {
              final r = l.teichFeld(reihe * 3 + 1);
              final x = (r.left + r.width / 2).floor();
              final y = (r.top + r.height / 2).floor();
              final i = (y * 128 + x) * 4;
              return ((px[i] << 16) | (px[i + 1] << 8) | px[i + 2]) == 0xfff6c2;
            }(),
        ];
      }

      expect(await blitzt(0.04), [true, false, false], reason: 'Anfang');
      expect(await blitzt(0.25), [false, true, false], reason: 'Mitte');
      expect(await blitzt(0.46), [false, false, true], reason: 'Ende');
      expect(await blitzt(0.6), [false, false, false], reason: 'danach');
    });

    testWidgets('nach dem Lösen tut kein Tipp mehr etwas (Welle läuft)', (
      tester,
    ) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.loese();
      final tipps = p.tipps;
      final teich = p.teich;
      await r.tipp(0);
      await r.tipp(4);
      expect(p.tipps, tipps);
      expect(p.teich, teich);
    });

    testWidgets('MG2-2-05: so viele Felder an wie in der Vorlage, aber '
        'falsch – die falschen Teich-Felder wackeln einmal (200 ms), ohne '
        'Ton; erst nach dem nächsten Tipp wieder', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      // Lösung: Stern in (1,2) und (2,0). Gesetzt: (1,2) richtig, (0,0)
      // falsch.
      await r.setze(5, SpiegelFeld.stern);
      expect(p.wackelFelder, isEmpty);
      audio.played.clear();
      await r.tipp(0);
      expect(p.wackelFelder, [0, 6]);
      final dx = <double>[];
      for (var k = 0; k < 4; k++) {
        dx.add(r.st.wackelDx(0));
        // Nur die nicht stimmenden Felder (0 und 6) wackeln.
        expect(r.st.wackelDx(6).abs(), 1, reason: 'Feld 6 wackelt mit');
        for (final i in [1, 2, 3, 4, 5, 7, 8]) {
          expect(r.st.wackelDx(i), 0, reason: 'Feld $i wackelt nicht');
        }
        await r.ms(50);
      }
      expect(dx.any((d) => d != 0), isTrue, reason: 'es wackelt');
      expect(dx.every((d) => d.abs() == 1), isTrue, reason: '±1 px');
      await r.ms(60); // > 200 ms
      expect(r.st.wackelDx(0), 0, reason: 'einmal, dann Ruhe');
      expect(r.st.wackelDx(5), 0, reason: 'Richtiges wackelt nicht');
      expect(r.st.wackelDx(1), 0);
      // Nur das leise tap des Tipps, kein weiterer Ton.
      expect(audio.played, [Sound.tap]);
    });

    testWidgets('MG2-2-05: ein Feld mehr oder weniger – kein Wackeln', (
      tester,
    ) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await r.tipp(0);
      for (var k = 0; k < 4; k++) {
        expect(r.st.wackelDx(0), 0);
        await r.ms(50);
      }
    });

    testWidgets('MG2-2-06: Tipp auf die Vorlage – nichts passiert, kein Ton', (
      tester,
    ) async {
      final p = _r0();
      final r = await _pump(tester, p);
      audio.played.clear();
      final vor = find.byKey(const ValueKey('spiegel-vorlage'));
      final l = r.st.layout;
      await tester.tapAt(tester.getCenter(vor));
      await r.ms(20);
      // auch ein Stern-Feld und ein leeres Vorlagen-Feld
      for (final i in [0, 4]) {
        final c = l.vorlageFeld(i).center;
        final o = r.ursprung;
        await tester.tapAt(Offset(o.dx + c.dx * 3, o.dy + c.dy * 3));
        await r.ms(20);
      }
      expect(p.tipps, 0);
      expect(p.teich.every((f) => f == SpiegelFeld.leer), isTrue);
      expect(audio.played, isEmpty);
    });

    testWidgets('MG2-2-11: nie `wrong`, nie ein Fehler-Satz, nie Scheitern, '
        'egal wie oft getippt wird (R0 und R5, 300 Tipps, auch auf Vorlage)', (
      tester,
    ) async {
      for (final p in [_r0(), _r5()]) {
        audio.played.clear();
        final stimme = StilleStimme();
        Sprache.out = stimme;
        final r = await _pump(tester, p);
        final rng = Random(5);
        final o = r.ursprung;
        for (var k = 0; k < 300 && !p.solved; k++) {
          // Zufälliger Punkt im Spielfeld (Teich, Vorlage, Ufer, daneben).
          final x = 12 + rng.nextDouble() * 104;
          final y = 56 + rng.nextDouble() * 158;
          await tester.tapAt(Offset(o.dx + x * 3, o.dy + y * 3));
          await r.ms(15);
        }
        for (var k = 0; k < 40; k++) {
          await r.tipp(rng.nextInt(p.aufgabe.felder));
          if (p.solved) break;
        }
        expect(audio.played, isNot(contains(Sound.wrong)));
        expect(audio.played, isNot(contains(Sound.fail)));
        expect(r.gescheitert, 0);
        expect(find.text('Noch mal!'), findsNothing);
        expect(
          stimme.gesagt.where((z) => z.startsWith('fehler')),
          isEmpty,
          reason: 'kein Fehler-Satz',
        );
        await r.ms(2500);
        expect(r.gescheitert, 0);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('Hilfe (MG2-2-07)', () {
    testWidgets('falsche Felder gehen aus, fehlende gehen der Reihe nach an '
        '(120 ms je Feld), Goldrahmen, danach mindestens 1 s, dann '
        '„Geschafft!“', (tester) async {
      final p = _r5();
      final r = await _pump(tester, p);
      // Lösung: Sterne (3,0) (3,3) (2,1) (1,4), Monde (2,3) (0,2).
      // Gesetzt: richtig (3,0) = 15?, falsch: Stern auf (0,0).
      await r.setze(15, SpiegelFeld.stern);
      await r.tipp(0); // falsches Feld an
      expect(p.feld(0), SpiegelFeld.stern);
      await _hilfeBisGeloest(tester, p);
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      final plan = r.st.hilfeAblauf!;
      expect(plan.ausschalten, [0]);
      expect(plan.anschalten.length, 5);
      // Gerade gelöst: Falsche aus, noch kein fehlendes Feld, kein Rahmen.
      var a = r.st.teichAnsicht;
      expect(a[0], SpiegelFeld.leer, reason: 'falsches Feld ist aus');
      for (final i in plan.anschalten) {
        expect(a[i], SpiegelFeld.leer, reason: 'Feld $i noch nicht an');
      }
      expect(r.st.goldRahmen, isFalse);
      // Reihenfolge: Felder gehen nacheinander an, aufsteigend (von der
      // Wasserkante weg).
      final reihenfolge = <int>[];
      for (var k = 0; k < 40; k++) {
        await r.ms(20);
        a = r.st.teichAnsicht;
        for (final i in plan.anschalten) {
          if (a[i] != SpiegelFeld.leer && !reihenfolge.contains(i)) {
            reihenfolge.add(i);
          }
        }
      }
      expect(reihenfolge, plan.anschalten);
      expect([...plan.anschalten]..sort(), plan.anschalten);
      expect(r.st.goldRahmen, isTrue);
      expect(r.st.teichAnsicht, p.teich);
      expect(p.teich, p.aufgabe.loesung);
      expect(r.hilfeGenutzt, 1);
    });

    testWidgets('RN2-03: Tipp während der Hilfe tut nichts (kein Feld, kein '
        'Ton, die Hilfe zählt)', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await _hilfeBisBegleiter(tester, () => r.st.helperStart);
      expect(r.st.helperStart, isNotNull, reason: 'Begleiter ist da');
      audio.played.clear();
      final tipps = p.tipps;
      final teich = p.teich;
      // Ein echter Tipp trifft die Sperrschicht der Hilfe; hier zusätzlich das
      // Aufsetz-Ereignis der Fläche direkt (die Sperre in `_tippe` selbst).
      for (final i in [0, 4]) {
        await r.tipp(i);
        tester
            .widget<AufsetzFlaeche>(
              find.descendant(
                of: r.feld(i),
                matching: find.byType(AufsetzFlaeche),
              ),
            )
            .beimAufsetzen();
        await r.ms(10);
      }
      expect(p.tipps, tipps);
      expect(p.teich, teich);
      expect(audio.played.where((s) => s == Sound.tap), isEmpty);
      for (var i = 0; i < 400 && !p.solved; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(r.hilfeGenutzt, 1);
    });

    testWidgets('Hilfe: Lösung steht nach dem letzten Feld mindestens 1 s, '
        'ehe „Geschafft!“ kommt', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await _hilfeBisGeloest(tester, p);
      expect(p.solved, isTrue);
      // 2 Felder: (2 + 1) · 120 ms = 360 ms Aufbau, dann 1 s.
      final aufbau = (2 + 1) * 120;
      await r.ms(aufbau + 900);
      expect(
        find.text('Geschafft!'),
        findsNothing,
        reason: 'Lösung steht noch (unter 1 s nach dem letzten Feld)',
      );
      expect(r.st.goldRahmen, isTrue);
      await r.ms(300);
      expect(find.text('Geschafft!'), findsOneWidget);
      await r.ms(1000);
      expect(r.geloest, 1);
    });

    testWidgets('Hilfe auf leerem Teich: nichts auszuschalten, alle Felder '
        'der Lösung gehen an', (tester) async {
      final p = _r0();
      final r = await _pump(tester, p);
      await _hilfeBisGeloest(tester, p);
      final plan = r.st.hilfeAblauf!;
      expect(plan.ausschalten, isEmpty);
      expect(plan.anschalten, [
        for (var i = 0; i < 9; i++)
          if (p.aufgabe.loesung[i] != SpiegelFeld.leer) i,
      ]);
    });
  });

  group('„Animationen entfernen“ (MG2-0-13)', () {
    testWidgets('kein Wackeln, keine Welle: „Geschafft!“ sofort; alles '
        'bleibt per Tippen spielbar', (tester) async {
      animationenAusOverride = true;
      final p = _r0();
      final r = await _pump(tester, p);
      await r.setze(5, SpiegelFeld.stern);
      await r.tipp(0); // voll, aber falsch
      expect(p.wackelFelder, [0, 6], reason: 'Logik unverändert');
      for (var k = 0; k < 6; k++) {
        expect(r.st.wackelDx(0), 0);
        await r.ms(30);
      }
      await r.tipp(0); // wieder leer
      await r.setze(6, SpiegelFeld.stern);
      expect(p.solved, isTrue);
      expect(r.st.welleSeit, isNull);
      expect(
        find.text('Geschafft!'),
        findsOneWidget,
        reason: 'sofort, ohne Welle',
      );
    });

    testWidgets('Hilfe: Lösung steht sofort da, Goldrahmen, 1 s', (
      tester,
    ) async {
      animationenAusOverride = true;
      final p = _r0();
      final r = await _pump(tester, p);
      await _hilfeBisGeloest(tester, p);
      expect(r.st.teichAnsicht, p.aufgabe.loesung);
      expect(r.st.goldRahmen, isTrue);
      expect(find.text('Geschafft!'), findsNothing);
      await r.ms(1100);
      expect(find.text('Geschafft!'), findsOneWidget);
    });
  });

  group('TalkBack (MG2-0-14)', () {
    testWidgets('Teich-Felder: „Teich, Reihe 1, Feld 2, leer / Stern / '
        'Mond“; Vorlage: ein Knoten mit Aufzählung', (tester) async {
      final semantik = tester.ensureSemantics();
      final p = _r5();
      final r = await _pump(tester, p);
      expect(
        find.bySemanticsLabel('Teich, Reihe 1, Feld 2, leer'),
        findsOneWidget,
      );
      await r.tipp(1);
      expect(
        find.bySemanticsLabel('Teich, Reihe 1, Feld 2, Stern'),
        findsOneWidget,
      );
      await r.tipp(1);
      expect(
        find.bySemanticsLabel('Teich, Reihe 1, Feld 2, Mond'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Vorlage: 4 Sterne: Reihe 1, Feld 1; Reihe 1, Feld 4; '
          'Reihe 2, Feld 2; Reihe 3, Feld 5. 2 Monde: Reihe 2, Feld 4; '
          'Reihe 4, Feld 3',
        ),
        findsOneWidget,
      );
      semantik.dispose();
    });

    testWidgets('R0: „Vorlage: 2 Sterne“ mit den Plätzen', (tester) async {
      final semantik = tester.ensureSemantics();
      final r = await _pump(tester, _r0());
      expect(
        r.st.vorlageName,
        'Vorlage: 2 Sterne: Reihe 1, Feld 1; Reihe 2, Feld 3',
      );
      expect(
        find.bySemanticsLabel(RegExp('^Vorlage: 2 Sterne')),
        findsOneWidget,
      );
      semantik.dispose();
    });
  });

  group('Treffer (MG2-0-12, MG2-2-10 am Gerät)', () {
    for (final (rang, aufgabe) in [(0, _r0), (5, _r5)]) {
      testWidgets('R$rang: jede Trefferfläche ≥ 48 dp bei Maßstab 2,67 und '
          'trifft das richtige Feld, auch an der Fuge', (tester) async {
        final p = aufgabe();
        final r = await _pump(tester, p, s: 2.67);
        final l = r.st.layout;
        final n = p.aufgabe.felder;
        for (var i = 0; i < n; i++) {
          final tr = r.buehne(r.feld(i));
          expect(
            tr.width * 2.67,
            greaterThanOrEqualTo(48.0),
            reason: 'R$rang Feld $i breit',
          );
          expect(
            tr.height * 2.67,
            greaterThanOrEqualTo(48.0),
            reason: 'R$rang Feld $i hoch',
          );
        }
        // Ein Tipp in die Fuge zwischen Feld 0 und 1 trifft eins von beiden
        // (die halbe Fuge gehört dazu), nie ein totes Loch und nie beide.
        final f0 = l.teichFeld(0), f1 = l.teichFeld(1);
        final fuge = Offset((f0.right + f1.left) / 2, f0.center.dy);
        final o = r.ursprung;
        // knapp links der Fugenmitte → Feld 0, knapp rechts → Feld 1
        await tester.tapAt(
          Offset(o.dx + (fuge.dx - 0.3) * 2.67, o.dy + fuge.dy * 2.67),
        );
        await r.ms(10);
        expect(p.feld(0), isNot(SpiegelFeld.leer));
        expect(p.feld(1), SpiegelFeld.leer);
        await tester.tapAt(
          Offset(o.dx + (fuge.dx + 0.3) * 2.67, o.dy + fuge.dy * 2.67),
        );
        await r.ms(10);
        expect(p.feld(1), isNot(SpiegelFeld.leer));
        expect(p.tipps, 2);
      });
    }
  });

  group('Wachstum für 48 dp (Maßstab unter 2,53, B20 / R4a-02)', () {
    // Das Mockup rechnet mit 2,67; ein Handy mit 412 dp Breite hat 2,29. Die
    // Felder wachsen dann auf 48 dp, das Pergament mit; ab 2,53 bleibt alles
    // wie im Mockup.
    for (final s in const [1.8, 2.0, 2.29, 2.5, 2.67, 3.0]) {
      for (var rang = 0; rang <= 6; rang++) {
        test('R$rang bei Maßstab $s: jede Trefferfläche ≥ 48 dp, Raster im '
            'Teich, Block im Pergament, Nachbarn ohne Lücke', () {
          final cfg = spiegelRaenge[rang];
          final nenn = SpiegelLayout.fuer(cfg);
          final l = SpiegelLayout.fuer(
            cfg,
            mindestSchritt: mindestTreffer(s),
          );
          final n = cfg.spalten * cfg.reihen;
          for (var i = 0; i < n; i++) {
            final t = l.teichTreffer(i);
            expect(t.width * s, greaterThanOrEqualTo(48.0 - 1e-9));
            expect(t.height * s, greaterThanOrEqualTo(48.0 - 1e-9));
            expect(t.width, greaterThanOrEqualTo(nenn.schritt));
            expect(l.teichFeld(i).width, t.width - 2, reason: 'Fuge bleibt 2');
            if (i % cfg.spalten < cfg.spalten - 1) {
              expect(t.right, l.teichTreffer(i + 1).left);
            }
          }
          // Raster mit mindestens 3 px Rand im Teich, Block im Pergament.
          expect(l.x0, greaterThanOrEqualTo(l.teichX + 3));
          expect(
            l.x0 + l.breite,
            lessThanOrEqualTo(l.teichX + l.teichBreite - 3),
          );
          expect(l.oben, greaterThanOrEqualTo(56));
          expect(
            l.teichFeld(n - 1).bottom + 1,
            lessThanOrEqualTo(214 + l.hoeheExtra),
          );
          if (s >= 2.53) {
            expect(l.schritt, nenn.schritt, reason: 'wie im Mockup');
            expect(l.breiteExtra, 0);
            expect(l.hoeheExtra, 0);
            expect(l.x0, nenn.x0);
            expect(l.oben, nenn.oben);
          }
        });
      }
    }

    for (final (s, rang) in [(2.0, 5), (2.29, 5), (2.29, 3), (2.0, 6)]) {
      testWidgets('R$rang bei Maßstab $s: jedes Teich-Feld ≥ 48 dp im '
          'echten Baum und trifft das richtige Feld', (tester) async {
        final p = SpiegelPuzzle.generate(rang, Random(rang));
        final r = await _pump(tester, p, s: s, hoehe: 340);
        final l = r.st.layout;
        expect(l.schritt, greaterThan(19), reason: 'gewachsen');
        for (var i = 0; i < p.aufgabe.felder; i++) {
          final tr = tester.getRect(r.feld(i));
          expect(tr.width, greaterThanOrEqualTo(48.0 - 0.01));
          expect(tr.height, greaterThanOrEqualTo(48.0 - 0.01));
        }
        // Tipp in die Mitte jedes Feldes trifft genau dieses Feld.
        for (final i in [0, p.aufgabe.felder ~/ 2, p.aufgabe.felder - 1]) {
          final vorher = p.tipps;
          await tester.tapAt(tester.getCenter(r.feld(i)));
          await r.ms(10);
          expect(p.tipps, vorher + 1);
          expect(p.feld(i), isNot(SpiegelFeld.leer), reason: 'Feld $i');
        }
      });
    }
  });

  group('Erklärung', () {
    testWidgets('Erklärbild und Text erscheinen, „Los!“ startet das Spiel', (
      tester,
    ) async {
      final p = _r0();
      final r = await _pump(tester, p, los: false);
      expect(find.byKey(const ValueKey('minigame-los')), findsOneWidget);
      expect(find.byKey(const ValueKey('spiegel-feld-0')), findsNothing);
      await r.ms(700);
      await dismissIntro(tester);
      await r.ms(100);
      expect(find.byKey(const ValueKey('spiegel-feld-0')), findsOneWidget);
    });

    testWidgets('K1: das Erklärbild steht mittig (Vorlage und Teich '
        'symmetrisch zur Bildmitte x 64)', (tester) async {
      Future<List<int>> bild(double zeit) async {
        return (await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final g = Px(ui.Canvas(rec));
          zeichneSpiegelErklaerung(g, zeit);
          g.flush();
          final img = await rec.endRecording().toImage(128, 266);
          final d = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          return d!.buffer.asUint8List().toList();
        }))!;
      }

      for (final zeit in [0.0, 0.3, 0.9]) {
        final px = await bild(zeit);
        var links = 999, rechts = -1;
        for (var y = 0; y < 266; y++) {
          for (var x = 0; x < 128; x++) {
            if (px[(y * 128 + x) * 4 + 3] == 0) continue;
            links = min(links, x);
            rechts = max(rechts, x);
          }
        }
        // Linker Rand (Pixel) und Platz rechts davon sind gleich breit.
        expect(links, 128 - 1 - rechts, reason: 'Zeit $zeit: Bild mittig');
      }
    });
  });
}
