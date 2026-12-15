import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/minigames/puzzle.dart';
import 'package:dreamfall/minigames/was_passt_nicht.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/passt_nicht_zeichnen.dart';
import 'package:dreamfall/ui/minigames/views_e.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Was passt nicht?, Oberfläche (ux-spec 10.4, Karte 7/7): Ablauf mit
/// steuerbarer Uhr (`tester.pump(Dauer)`, keine Stoppuhr), Layout, TalkBack-
/// Namen, „Animationen entfernen“, Banderole.
///
/// Die Zeit des Spiels ist die Ticker-Zeit der Ansicht: `pump(Dauer)` stellt
/// sie auf den Millisekundenwert vor.

late SilentAudio audio;
late StilleStimme stimme;

class _Rig {
  _Rig(this.tester, this.p, this.s);
  final WidgetTester tester;
  final WasPasstNichtPuzzle p;
  final double s;
  int geloest = 0;
  int gescheitert = 0;
  int hilfeGenutzt = 0;

  WasPasstNichtViewState get st =>
      tester.state<WasPasstNichtViewState>(find.byType(WasPasstNichtView));

  /// Ursprung der Bühne (Pixel des Fensters), aus dem Pergament-Marker.
  Offset get ursprung {
    final r = tester.getRect(find.byKey(const ValueKey('pergament')));
    return Offset(r.left - 6 * s, r.top - 33 * s);
  }

  /// Rechteck eines Elements in Bühnen-Pixeln.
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

  Finder karte(int i) => find.byKey(ValueKey('passt-karte-$i'));
  Rect karteRect(int i) => buehne(karte(i));

  Future<void> ms(int ms) => tester.pump(Duration(milliseconds: ms));

  Future<void> tipp(int i) async {
    await tester.tap(karte(i));
    await ms(10);
  }

  Future<void> loeseAufgabe() => tipp(p.aufgabe.zielIndex);

  /// Wartet in 50-ms-Schritten, bis die Hilfe das Rätsel gelöst hat
  /// (Atemkarte weg, dann Begleiter-Animation 1,4 s).
  Future<void> bisHilfeGeloest() async {
    for (var i = 0; i < 160 && !p.solved; i++) {
      await ms(50);
    }
  }

  int falscheKarte() {
    for (var i = 0; i < p.aufgabe.karten.length; i++) {
      if (!p.aufgabe.istRichtig(i) && p.karte(i) == WpnKartenZustand.offen) {
        return i;
      }
    }
    throw StateError('keine falsche Karte mehr');
  }
}

/// Pumpt die Ansicht (Fenster 180 × 266 Bühnen-px bei Maßstab [s]) und
/// schließt die Erklärung.
Future<_Rig> _pump(
  WidgetTester tester,
  WasPasstNichtPuzzle p, {
  double s = 2,
  bool los = true,
}) async {
  tester.view.physicalSize = Size(180 * s, 266 * s);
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

/// Hilfe-Knopf bis zum Ende der Atemübung; danach läuft die Begleiter-
/// Animation (1,4 s).
Future<void> _hilfeBisBegleiter(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('hilfe')));
  await tester.pump(const Duration(milliseconds: 50));
  await _atmen(tester);
  await _atmen(tester); // zwei Atemzüge
}

/// Karten je Rang: R0, R1 = 4; R2, R3 = 5; R4–R6 = 6 (ux-spec 10.5).
const _kartenJeRang = [4, 4, 5, 5, 6, 6, 6];

int _weggelegte(WasPasstNichtPuzzle p) => [
  for (var i = 0; i < p.aufgabe.karten.length; i++)
    if (p.karte(i) == WpnKartenZustand.weggelegt) i,
].first;

void main() {
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
    FehlerRegel.zuruecksetzen();
  });
  tearDown(() => animationenAusOverride = null);

  group('Layout (ux-spec 10.4, Tabelle 10.0)', () {
    // Spielfeld x 12–116, y 56–214, Trennlinie y 216, Fortschritt y 57–61.
    for (final s in const [2.0, 2.5]) {
      for (var rang = 0; rang <= 6; rang++) {
        testWidgets('R$rang: ${_kartenJeRang[rang]} Karten im Spielfeld, '
            'oberhalb y 216, ≥ 48 dp, ohne Überlappung, Bilder ganz in der '
            'Karte (${s}x)', (tester) async {
          final p = WasPasstNichtPuzzle.generate(rang, Random(4));
          final r = await _pump(tester, p, s: s);
          final n = _kartenJeRang[rang];
          expect(p.aufgabe.karten.length, n);
          const feld = Rect.fromLTRB(12, 56, 116, 214);
          final fortschritt = r.buehne(
            find.byKey(const ValueKey('passt-fortschritt')),
          );
          expect(fortschritt, const Rect.fromLTRB(54, 57, 73, 62));
          final hoehe = n == 4 ? 46.0 : 44.0;
          final rects = [for (var i = 0; i < n; i++) r.karteRect(i)];
          for (var i = 0; i < n; i++) {
            final k = rects[i];
            expect(k.width, 48);
            expect(k.height, hoehe);
            expect(k.width * s, greaterThanOrEqualTo(48), reason: 'dp breit');
            expect(k.height * s, greaterThanOrEqualTo(48), reason: 'dp hoch');
            expect(k.left, greaterThanOrEqualTo(feld.left));
            expect(k.right, lessThanOrEqualTo(feld.right));
            expect(k.top, greaterThanOrEqualTo(feld.top));
            expect(k.bottom, lessThanOrEqualTo(feld.bottom));
            expect(k.bottom, lessThan(216), reason: 'über der Trennlinie');
            // Mit Goldrahmen (2 px) weder die Fortschrittsquadrate noch
            // eine andere Karte berühren.
            expect(
              k.inflate(2).overlaps(fortschritt),
              isFalse,
              reason: 'Karte $i überlappt den Fortschritt',
            );
            for (var j = i + 1; j < n; j++) {
              expect(
                k.inflate(2).overlaps(rects[j].inflate(2)),
                isFalse,
                reason: 'Karte $i und $j (mit Goldrahmen)',
              );
            }
            // Bilder: Rechteck jedes Bildes aus dem Baum, ganz in der Karte
            // (1 px Rand), untereinander überlappungsfrei.
            final karte = p.aufgabe.karten[i];
            final bilder = [
              for (var j = 0; j < karte.anzahl; j++)
                r.buehne(find.byKey(ValueKey('passt-bild-$i-$j'))),
            ];
            expect(
              find.byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.startsWith(
                      'passt-bild-$i-',
                    ),
              ),
              findsNWidgets(karte.anzahl),
            );
            for (final b in bilder) {
              expect(b.width, karte.bild.breite * karte.groesse.faktor);
              expect(b.height, karte.bild.hoehe * karte.groesse.faktor);
              expect(k.deflate(1).contains(b.topLeft), isTrue, reason: '$b');
              expect(
                b.right <= k.right - 1 && b.bottom <= k.bottom - 1,
                isTrue,
                reason: 'Bild $b liegt ganz in Karte $i $k',
              );
            }
            for (var a = 0; a < bilder.length; a++) {
              for (var b = a + 1; b < bilder.length; b++) {
                expect(bilder[a].overlaps(bilder[b]), isFalse);
              }
            }
          }
        });
      }
    }

    test('Plätze: 4 Karten 2 × 2 (y 84 / 136), 5 Karten 2 + 2 + 1 mittig '
        '(x 40), 5 und 6 Karten y 66 / 115 / 164 (untere Kante 208)', () {
      expect(wpnKartenPlaetze(4), const [
        (13.0, 84.0),
        (67.0, 84.0),
        (13.0, 136.0),
        (67.0, 136.0),
      ]);
      expect(wpnKartenPlaetze(5).last, (40.0, 164.0));
      expect(
        [for (final (_, y) in wpnKartenPlaetze(6)) y],
        [66.0, 66.0, 115.0, 115.0, 164.0, 164.0],
      );
      expect(164.0 + wpnKartenHoehe(6), 208);
      expect(wpnKartenHoehe(4), 46);
      expect(wpnKartenHoehe(5), 44);
      expect(wpnKartenHoehe(6), 44);
      expect(() => wpnKartenPlaetze(3), throwsArgumentError);
      expect(() => wpnKartenPlaetze(7), throwsArgumentError);
    });

    test('Bilder liegen in jeder Aufgabe aller Ränge ganz in ihrer Karte '
        '(3 im Dreieck, 2 nebeneinander, 2-fach und 1-fach, '
        '1000 Aufgaben je Rang)', () {
      var dreiecke = 0;
      for (var rang = 0; rang <= 6; rang++) {
        final rng = Random(rang + 11);
        for (var n = 0; n < 1000; n++) {
          final a = WasPasstNichtPuzzle.generate(rang, rng).aufgaben.first;
          final plaetze = wpnKartenPlaetze(a.karten.length);
          final h = wpnKartenHoehe(a.karten.length);
          for (var i = 0; i < a.karten.length; i++) {
            final k = a.karten[i];
            final karte = Rect.fromLTWH(plaetze[i].$1, plaetze[i].$2, 48, h);
            final bilder = wpnBildRechtecke(k, plaetze[i].$1, plaetze[i].$2, h);
            expect(bilder.length, k.anzahl);
            if (k.anzahl == 3) dreiecke++;
            for (final b in bilder) {
              expect(
                b.left >= karte.left + 1 &&
                    b.top >= karte.top + 1 &&
                    b.right <= karte.right - 1 &&
                    b.bottom <= karte.bottom - 1,
                isTrue,
                reason: 'R$rang: ${k.bild.name} ${k.anzahl}× ${k.groesse.name} '
                    '$b nicht in $karte',
              );
            }
            for (var x = 0; x < bilder.length; x++) {
              for (var y = x + 1; y < bilder.length; y++) {
                expect(bilder[x].overlaps(bilder[y]), isFalse);
              }
            }
          }
        }
      }
      expect(dreiecke, greaterThan(0), reason: 'Dreiecke kamen vor');
    });
  });

  group('Ablauf', () {
    testWidgets('MG2-4-01: R0 – 4 Karten im Raster 2 × 2, drei gleiche Dinge '
        'und ein Ding aus einer anderen Gruppe, Fortschritt „Aufgabe 1 von 3“',
        (tester) async {
      final p = WasPasstNichtPuzzle.generate(0, Random(1));
      final r = await _pump(tester, p);
      final a = p.aufgabe;
      expect(a.karten.length, 4);
      expect(r.karteRect(0).topLeft, const Offset(13, 84));
      expect(r.karteRect(3).topLeft, const Offset(67, 136));
      final andere = [
        for (var i = 0; i < 4; i++)
          if (i != a.zielIndex) a.karten[i],
      ];
      expect(andere.map((k) => k.bild).toSet().length, 1);
      expect(a.zielKarte.bild.gruppe, isNot(andere.first.bild.gruppe));
      expect(find.bySemanticsLabel('Aufgabe 1 von 3'), findsOneWidget);
      expect(r.p.fortschritt, 0);
      expect(r.st.fertig, 0);
    });

    testWidgets('MG2-4-02: richtige Karte → Goldrahmen und Häkchen (richtig), '
        'pling, die anderen nicken (1 px, 200 ms), nach 800 ms die nächste '
        'Aufgabe, ein Quadrat mehr', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      final i = p.aufgabe.zielIndex;
      final andere = [
        for (var k = 0; k < p.aufgabe.karten.length; k++)
          if (k != i) k,
      ];
      await r.tipp(i);
      expect(p.karte(i), WpnKartenZustand.richtig);
      expect(r.st.kartenName(i), contains(', richtig'));
      expect(audio.played, contains(Sound.pling));
      expect(p.aufgabeGeloest, isTrue);
      expect(r.st.fertig, 0, reason: 'Quadrat erst mit der nächsten Aufgabe');
      // Die anderen nicken: 1 px runter (erste 100 ms), wieder hoch, 200 ms.
      for (final k in andere) {
        expect(r.st.dyVon(k), 1, reason: 'Karte $k nickt');
      }
      expect(r.st.dyVon(i), 0, reason: 'die richtige nickt nicht');
      await r.ms(100);
      for (final k in andere) {
        expect(r.st.dyVon(k), 0, reason: 'nach 110 ms wieder oben');
      }
      await r.ms(150);
      expect(r.st.dyVon(andere.first), 0, reason: 'nach 260 ms ruhig');
      // Noch nicht 800 ms (10 + 100 + 150 + 510 = 770).
      await r.ms(510);
      expect(p.aufgabeNr, 0);
      await r.ms(40);
      expect(p.aufgabeNr, 1, reason: 'nach 800 ms die nächste Aufgabe');
      expect(r.st.fertig, 1);
      expect(find.bySemanticsLabel('Aufgabe 2 von 3'), findsOneWidget);
      expect(p.karte(i), WpnKartenZustand.offen);
    });

    testWidgets('Gegenversuch MG2-4-02: eine falsche Karte löst keine '
        'Aufgabe aus, kein pling, kein Nicken', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      final f = r.falscheKarte();
      await r.tipp(f);
      for (var k = 0; k < p.aufgabe.karten.length; k++) {
        expect(r.st.dyVon(k), 0, reason: 'Karte $k nickt nicht');
      }
      await r.ms(900);
      expect(p.aufgabeNr, 0);
      expect(p.fortschritt, 0);
      expect(audio.played, isNot(contains(Sound.pling)));
    });

    testWidgets('MG2-4-03: falsche Karte → wackelt, leises wrong, weggelegt, '
        'nicht mehr tippbar', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      final f = r.falscheKarte();
      final vorher = r.karteRect(f);
      await r.tipp(f);
      expect(p.karte(f), WpnKartenZustand.weggelegt);
      expect(audio.played, contains(Sound.wrong));
      expect(p.mistakes, 1);
      // Wackeln: 4 Bilder à 50 ms, ±1 px; danach ruhig.
      expect(r.st.wackelDx(f), isNot(0));
      expect(r.st.wackelDx(f).abs(), 1);
      await r.ms(300);
      expect(r.st.wackelDx(f), 0);
      // Das Rechteck der Tippfläche wackelt nicht mit.
      expect(r.karteRect(f), vorher);
      // Nicht mehr tippbar: zweiter Tipp ändert nichts.
      final wrong = audio.played.where((s) => s == Sound.wrong).length;
      await r.tipp(f);
      expect(p.mistakes, 1);
      expect(audio.played.where((s) => s == Sound.wrong).length, wrong);
      expect(r.st.kartenName(f), endsWith(', weggelegt'));
      expect(p.aufgabe.istRichtig(f), isFalse);
    });

    testWidgets('Gegenversuch MG2-4-03: die richtige Karte wackelt nicht, '
        'wird nicht weggelegt und löst kein wrong aus', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      final i = p.aufgabe.zielIndex;
      await r.tipp(i);
      expect(r.st.wackelDx(i), 0);
      expect(p.karte(i), isNot(WpnKartenZustand.weggelegt));
      expect(audio.played, isNot(contains(Sound.wrong)));
    });

    testWidgets('MG2-4-04: dritte Aufgabe gelöst → solved, „Geschafft!“, '
        'danach zurück ins Level', (tester) async {
      final p = WasPasstNichtPuzzle.generate(0, Random(3));
      final r = await _pump(tester, p);
      for (var a = 0; a < 2; a++) {
        await r.loeseAufgabe();
        await r.ms(801);
      }
      expect(p.aufgabeNr, 2);
      expect(r.st.banner, isNull);
      await r.loeseAufgabe();
      expect(p.solved, isTrue);
      expect(r.st.fertig, 3);
      expect(r.st.banner, isNull, reason: 'erst zeigen, dann Geschafft');
      expect(audio.played.where((s) => s == Sound.solved), isEmpty);
      await r.ms(780);
      expect(r.st.banner, isNull);
      await r.ms(30); // 10 + 780 + 30 > 800
      expect(r.st.banner, 'Geschafft!');
      expect(audio.played, contains(Sound.solved));
      expect(r.geloest, 0);
      await r.ms(1000);
      expect(r.geloest, 1);
      expect(r.gescheitert, 0);
    });

    testWidgets('Gegenversuch MG2-4-04: nach nur zwei Aufgaben kein '
        '„Geschafft!“', (tester) async {
      final p = WasPasstNichtPuzzle.generate(0, Random(3));
      final r = await _pump(tester, p);
      for (var a = 0; a < 2; a++) {
        await r.loeseAufgabe();
        await r.ms(801);
      }
      await r.ms(3000);
      expect(p.solved, isFalse);
      expect(r.st.banner, isNull);
      expect(r.geloest, 0);
      expect(audio.played, isNot(contains(Sound.solved)));
    });

    testWidgets('Banderole „Was passt nicht?“ steht, Fortschritt „Aufgabe 2 '
        'von 3“ nach der ersten Aufgabe', (tester) async {
      final p = WasPasstNichtPuzzle.generate(1, Random(6));
      final r = await _pump(tester, p);
      expect(r.st.titel, 'Was passt nicht?');
      await r.loeseAufgabe();
      await r.ms(801);
      expect(find.bySemanticsLabel('Aufgabe 2 von 3'), findsOneWidget);
    });

    testWidgets('Banderole: „Was passt nicht?“ schrumpft im Band höchstens '
        'auf 75 % (Messwert, wie die Prüfung in screenshots_test.dart)', (
      tester,
    ) async {
      for (final s in const [2.0, 2.5]) {
        final p = WasPasstNichtPuzzle.generate(0, Random(1));
        await _pump(tester, p, s: s);
        final titel = find.descendant(
          of: find.byType(WasPasstNichtView),
          matching: find.text('Was passt nicht?'),
        );
        expect(titel, findsOneWidget);
        final fitted = tester.renderObject<RenderFittedBox>(
          find.ancestor(of: titel, matching: find.byType(FittedBox)).first,
        );
        final kind = fitted.child!;
        final k = min(
          fitted.size.width / kind.size.width,
          fitted.size.height / kind.size.height,
        );
        // ignore: avoid_print
        print('MESSWERT Banderole „Was passt nicht?“ bei ${s}x: Band '
            '${fitted.size.width} × ${fitted.size.height} px, Text '
            '${kind.size.width} × ${kind.size.height} px, '
            'Verkleinerung ${(k * 100).toStringAsFixed(1)} %');
        expect(k, greaterThanOrEqualTo(0.75));
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('Hilfe (MG2-0-05, MG2-4-07)', () {
    testWidgets('Begleiter → richtige Karte gold, steht mindestens 1 s → '
        '„Geschafft!“, Rätsel gelöst, 1 Fehler für den Rang, Vorrat −1',
        (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      await r.tipp(r.falscheKarte());
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(p.fehlerFuerRang, 2, reason: '1 falscher Tipp + 1 für die Hilfe');
      expect(r.hilfeGenutzt, 1);
      expect(p.karte(p.aufgabe.zielIndex), WpnKartenZustand.richtig);
      expect(r.st.fertig, 3, reason: 'ganzes Rätsel gelöst');
      // 1 s stehen, dann „Geschafft!“.
      expect(r.st.banner, isNull);
      await r.ms(850); // 850 ms seit der Lösung (± 50 ms Schritt)
      expect(r.st.banner, isNull, reason: 'noch keine 1 s');
      await r.ms(250); // ≥ 1,1 s
      expect(r.st.banner, 'Geschafft!');
      await r.ms(1000);
      expect(r.geloest, 1);
    });

    testWidgets('MG2-4-07: die richtige Karte hüpft zweimal 2 px', (
      tester,
    ) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      final i = p.aufgabe.zielIndex;
      final werte = <double>[];
      for (var k = 0; k < 28; k++) {
        werte.add(r.st.dyVon(i));
        await r.ms(25);
      }
      // Läufe von −2: genau zwei Hüpfer.
      var laeufe = 0;
      var davor = false;
      for (final w in werte) {
        final oben = w == -2;
        if (oben && !davor) laeufe++;
        davor = oben;
      }
      expect(laeufe, 2, reason: '$werte');
      expect(werte.every((w) => w <= 0 && w >= -2), isTrue);
      expect(r.st.dyVon(i), 0, reason: 'danach ruhig');
    });

    test('Hüpfen und Nicken als Funktion der Zeit', () {
      animationenAusOverride = false;
      expect(wpnHupfVersatz(0.125), -2);
      expect(wpnHupfVersatz(0.25), 0);
      expect(wpnHupfVersatz(0.375), -2);
      expect(wpnHupfVersatz(0.5), 0);
      expect(wpnHupfVersatz(0.9), 0);
      expect(nickVersatz(0.05), 1);
      expect(nickVersatz(0.15), 0);
      expect(nickVersatz(0.25), 0);
      expect(nickVersatz(-0.1), 0);
    });

    testWidgets('Gegenversuch MG2-4-07: ohne Hilfe-Knopf bleibt das Rätsel '
        'offen und nichts hüpft', (tester) async {
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      for (var k = 0; k < 20; k++) {
        await r.ms(250);
        expect(r.st.dyVon(p.aufgabe.zielIndex), 0);
      }
      expect(p.solved, isFalse);
      expect(r.st.banner, isNull);
      expect(r.hilfeGenutzt, 0);
    });

    testWidgets('Hilfe mitten im Rätsel: löst das ganze Rätsel, auch in '
        'Aufgabe 2', (tester) async {
      final p = WasPasstNichtPuzzle.generate(3, Random(8));
      final r = await _pump(tester, p);
      await r.loeseAufgabe();
      await r.ms(801);
      expect(p.aufgabeNr, 1);
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      expect(p.solved, isTrue);
      expect(p.fortschritt, 3);
      expect(r.st.fertig, 3);
    });
  });

  group('MG2-0-07 Zeit läuft ab (Spielkern)', () {
    Future<DreamfallGame> imSpiel(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(
          seed: 3,
          setup: PlayerSetup(name: 'Finn', albtraumName: 'Wusel'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<DreamfallGame>>(
            find.byType(GameWidget<DreamfallGame>),
          )
          .game!;
      game.session.started = true;
      return game;
    }

    testWidgets('gescheitert: neue Aufgabe desselben Spiels, einen Rang '
        'leichter, Nebel läuft weiter, kein Strafton', (tester) async {
      final game = await imSpiel(tester);
      game.difficulty.record(MinigameType.wasPasstNicht, mistakes: 0);
      game.difficulty.record(MinigameType.wasPasstNicht, mistakes: 0);
      game.puzzleOeffnen(MinigameType.wasPasstNicht);
      final p = game.currentPuzzle! as WasPasstNichtPuzzle;
      final rangVorher = game.difficulty.rangFor(MinigameType.wasPasstNicht);
      expect(rangVorher, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 100));
      await dismissIntro(tester);
      final fog = game.session.fog;
      var vorher = fog.elapsed;
      await tester.pump(const Duration(seconds: 1));
      expect(fog.elapsed, greaterThan(vorher));
      // Das Spiel meldet „gescheitert“ (wie die Ansicht bei Zeit um).
      game.puzzleFailed();
      await tester.pump(const Duration(milliseconds: 100));
      await dismissIntro(tester);
      expect(game.currentPuzzle, isNotNull);
      expect(identical(game.currentPuzzle, p), isFalse);
      expect(game.currentPuzzle!.type, MinigameType.wasPasstNicht);
      expect(game.difficulty.rangFor(MinigameType.wasPasstNicht), rangVorher - 1);
      expect(game.session.solved, isEmpty, reason: 'zählt nicht als gelöst');
      expect(audio.played, isNot(contains(Sound.fail)));
      vorher = fog.elapsed;
      await tester.pump(const Duration(seconds: 1));
      expect(fog.elapsed, greaterThan(vorher), reason: 'Nebel läuft weiter');
    });

    testWidgets('Gegenversuch MG2-0-07: ein gelöstes Rätsel senkt den Rang '
        'nicht', (tester) async {
      final game = await imSpiel(tester);
      game.puzzleOeffnen(MinigameType.wasPasstNicht);
      final rangVorher = game.difficulty.rangFor(MinigameType.wasPasstNicht);
      game.difficulty.record(MinigameType.wasPasstNicht, mistakes: 0);
      expect(
        game.difficulty.rangFor(MinigameType.wasPasstNicht),
        greaterThanOrEqualTo(rangVorher),
      );
    });
  });

  group('TalkBack (MG2-0-14, Namen)', () {
    testWidgets('Karte mit allen Merkmalen → weggelegt / richtig', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final p = WasPasstNichtPuzzle.generate(3, Random(2));
      final r = await _pump(tester, p);
      final a = p.aufgabe;
      for (var i = 0; i < a.karten.length; i++) {
        final b = wpnKartenBeschreibung(a.karten[i]);
        expect(
          find.bySemanticsLabel('Karte: $b'),
          findsWidgets,
          reason: 'Karte $i: $b',
        );
        expect(r.st.kartenName(i), 'Karte: $b');
      }
      final f = r.falscheKarte();
      await r.tipp(f);
      expect(
        find.bySemanticsLabel(
          'Karte: ${wpnKartenBeschreibung(a.karten[f])}, weggelegt',
        ),
        findsOneWidget,
      );
      final i = a.zielIndex;
      await r.tipp(i);
      expect(
        find.bySemanticsLabel(
          'Karte: ${wpnKartenBeschreibung(a.karten[i])}, richtig',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('Beispiele aus der Spec: „zwei große Enten, schauen nach '
        'rechts“, „ein großer Ball“', (tester) async {
      expect(
        wpnKartenBeschreibung(const WpnKarte(WpnBild.ente, anzahl: 2)),
        'zwei große Enten, schauen nach rechts',
      );
      expect(
        wpnKartenBeschreibung(const WpnKarte(WpnBild.ball)),
        'ein großer Ball',
      );
    });
  });

  group('„Animationen entfernen“ (MG2-0-13)', () {
    testWidgets('kein Wackeln, kein Nicken, kein Hüpfen; Ergebnis sofort, '
        'alles per Tippen spielbar', (tester) async {
      animationenAusOverride = true;
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      final f = r.falscheKarte();
      await r.tipp(f);
      expect(p.karte(f), WpnKartenZustand.weggelegt);
      expect(r.st.wackelDx(f), 0, reason: 'kein Wackeln');
      final i = p.aufgabe.zielIndex;
      await r.tipp(i);
      expect(p.karte(i), WpnKartenZustand.richtig, reason: 'sofort');
      for (var k = 0; k < p.aufgabe.karten.length; k++) {
        expect(r.st.dyVon(k), 0, reason: 'kein Nicken, Karte $k');
      }
      await r.ms(801);
      expect(p.aufgabeNr, 1, reason: 'bleibt spielbar');
    });

    testWidgets('Hilfe ohne Hüpfen, Lösung sofort', (tester) async {
      animationenAusOverride = true;
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      final i = p.aufgabe.zielIndex;
      expect(p.karte(i), WpnKartenZustand.richtig);
      for (var k = 0; k < 12; k++) {
        expect(r.st.dyVon(i), 0);
        await r.ms(50);
      }
    });

    testWidgets('Gegenversuch MG2-0-13: ohne die Einstellung wackelt und '
        'nickt es', (tester) async {
      animationenAusOverride = false;
      final p = WasPasstNichtPuzzle.generate(2, Random(2));
      final r = await _pump(tester, p);
      await r.tipp(r.falscheKarte());
      expect(r.st.wackelDx(_weggelegte(p)), isNot(0));
      await r.tipp(p.aufgabe.zielIndex);
      final andere = p.aufgabe.zielIndex == 0 ? 1 : 0;
      expect(r.st.dyVon(andere), 1);
    });
  });
}
