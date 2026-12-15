import 'dart:math';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprach_regeln.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/hilfe.dart';
import 'package:dreamfall/minigames/schatten.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/minigames/bildkarten.dart';
import 'package:dreamfall/ui/minigames/minigame_screen.dart';
import 'package:dreamfall/ui/minigames/minigame_view.dart';
import 'package:dreamfall/ui/minigames/schatten_zeichnen.dart';
import 'package:dreamfall/ui/minigames/views_d.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/puzzle_tapper.dart';

/// Schattenbilder, Oberfläche (ux-spec 10.1, Karte 5/7): Ablauf mit
/// steuerbarer Uhr (`tester.pump(Dauer)`, keine Stoppuhr), Layout, Wölkchen,
/// TalkBack-Namen, „Animationen entfernen“.
///
/// Die Zeit des Spiels ist die Ticker-Zeit der Ansicht: `pump(Dauer)` stellt
/// sie auf den Millisekundenwert vor.

late SilentAudio audio;
late StilleStimme stimme;

class _Rig {
  _Rig(this.tester, this.p, this.s);
  final WidgetTester tester;
  final SchattenPuzzle p;
  final double s;
  int geloest = 0;
  int gescheitert = 0;
  int hilfeGenutzt = 0;

  SchattenViewState get st =>
      tester.state<SchattenViewState>(find.byType(SchattenView));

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

  Finder karte(int i) => find.byKey(ValueKey('schatten-karte-$i'));
  Rect karteRect(int i) => buehne(karte(i));

  Future<void> ms(int ms) => tester.pump(Duration(milliseconds: ms));

  Future<void> tipp(int i) async {
    await tester.tap(karte(i));
    await ms(10);
  }

  /// Tippt die richtige(n) Karte(n) der laufenden Aufgabe.
  Future<void> loeseAufgabe() async {
    for (final i in p.aufgabe.richtigeKarten) {
      await tipp(i);
    }
  }

  /// Wartet in 50-ms-Schritten, bis die Hilfe das Rätsel gelöst hat
  /// (Atemkarte weg, dann Begleiter-Animation 1,4 s).
  Future<void> bisHilfeGeloest() async {
    for (var i = 0; i < 160 && !p.solved; i++) {
      await ms(50);
    }
  }

  int falscheKarte() {
    for (var i = 0; i < p.aufgabe.karten.length; i++) {
      if (!p.aufgabe.istRichtig(i) && p.karte(i) == SchattenKarte.offen) {
        return i;
      }
    }
    throw StateError('keine falsche Karte mehr');
  }
}

/// Pumpt die Ansicht (Fenster 180 × 266 Bühnen-px bei Maßstab [s]) und
/// schließt die Erklärung. [zaehler] = `erklaerungen[schatten]` beim Öffnen.
Future<_Rig> _pump(
  WidgetTester tester,
  SchattenPuzzle p, {
  double s = 2,
  int zaehler = 0,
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
          zaehler: zaehler,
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

/// Ein Rätsel mit [rang], dessen [nr]-te Aufgabe zwei Dinge hat (R6).
SchattenPuzzle _doppel({int nr = 0}) {
  for (var seed = 0; seed < 500; seed++) {
    final p = SchattenPuzzle.generate(6, Random(seed));
    if (p.aufgaben[nr].doppel) return p;
  }
  throw StateError('kein Doppel-Rätsel');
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

  group('Layout (ux-spec 10.1, Tabelle 10.0)', () {
    // Spielfeld x 12–116, y 56–214. Karten: Rect des GestureDetectors.
    for (final s in const [2.0, 2.5]) {
      for (final (rang, karten) in const [(0, 3), (1, 4), (3, 5), (6, 5)]) {
        testWidgets('R$rang: $karten Karten im Spielfeld, ≥ 48 dp, ohne '
            'Überlappung (${s}x)', (tester) async {
          final p = SchattenPuzzle.generate(rang, Random(4));
          final r = await _pump(tester, p, s: s);
          expect(p.aufgabe.karten.length, karten);
          const feld = Rect.fromLTRB(12, 56, 116, 214);
          final rects = [for (var i = 0; i < karten; i++) r.karteRect(i)];
          for (var i = 0; i < karten; i++) {
            final k = rects[i];
            expect(k.width, 30);
            expect(k.height, 30);
            expect(k.width * s, greaterThanOrEqualTo(48), reason: 'dp breit');
            expect(k.height * s, greaterThanOrEqualTo(48), reason: 'dp hoch');
            expect(k.left, greaterThanOrEqualTo(feld.left));
            expect(k.right, lessThanOrEqualTo(feld.right));
            expect(k.top, greaterThanOrEqualTo(feld.top));
            expect(k.bottom, lessThanOrEqualTo(206), reason: 'Karte ≤ y 206');
            expect(k.bottom, lessThanOrEqualTo(feld.bottom));
            // Goldrahmen 2 px außen: auch die Rahmen dürfen sich nicht
            // berühren.
            for (var j = i + 1; j < karten; j++) {
              expect(
                k.inflate(2).overlaps(rects[j].inflate(2)),
                isFalse,
                reason: 'Karte $i und $j (mit Goldrahmen)',
              );
            }
          }
          // Wand: Rahmen x 13–115, y 64–133. Karten samt Goldrahmen
          // berühren sie nicht.
          final wand = r.buehne(find.byKey(const ValueKey('schatten-wand')));
          expect(wand, const Rect.fromLTRB(13, 64, 115, 133));
          for (final k in rects) {
            expect(k.inflate(2).overlaps(wand), isFalse);
          }
        });
      }
    }

    testWidgets('Schatten aller 19 Bilder in allen Lagen liegt im Spielfeld '
        'und auf der Wand', (tester) async {
      // Das Rechteck des Schattens ist das Rechteck des Elements, das die
      // Ansicht für ihn legt (`schatten-bild`). Hier je Aufgabe geprüft.
      var geprueft = 0;
      for (var seed = 0; seed < 40; seed++) {
        for (final rang in const [0, 3, 5, 6]) {
          final p = SchattenPuzzle.generate(rang, Random(seed));
          final r = await _pump(tester, p);
          for (var nr = 0; nr < 3; nr++) {
            final b = r.buehne(find.byKey(const ValueKey('schatten-bild')));
            expect(b.left, greaterThanOrEqualTo(14), reason: 's$seed R$rang');
            expect(b.right, lessThanOrEqualTo(114));
            expect(b.top, greaterThanOrEqualTo(65));
            expect(b.bottom, lessThanOrEqualTo(128), reason: 'über dem Boden');
            expect(b.bottom, lessThanOrEqualTo(214));
            expect(b.left, greaterThanOrEqualTo(12));
            expect(b.right, lessThanOrEqualTo(116));
            expect(b.top, greaterThanOrEqualTo(56));
            // Das Nachtlicht (x 19–27, y 108–126) wird nicht überdeckt.
            expect(
              b.overlaps(const Rect.fromLTRB(19, 108, 27, 126)),
              isFalse,
              reason: 'Schatten über dem Nachtlicht, s$seed R$rang A$nr',
            );
            geprueft++;
            if (nr < 2) {
              await r.loeseAufgabe();
              await r.ms(801);
            }
          }
        }
      }
      expect(geprueft, 40 * 4 * 3);
    });
  });

  group('Schatten-Rechteck (rechnerisch, alle Bilder)', () {
    // Gemessen wird das Rechteck des Schattens (Maske × 3 an `schattenOrt`),
    // nicht das der Wand. Spielfeld x 12–116, y 56–214; Wand x 14–114,
    // y 65–127; Nachtlicht x 19–27, y 108–126.
    const feld = Rect.fromLTRB(12, 56, 117, 215);
    const wandFlaeche = Rect.fromLTRB(14, 65, 114, 128);
    const licht = Rect.fromLTRB(19, 108, 27, 126);

    Rect rechteck(SchattenMaske m) {
      final (x, y) = schattenOrt(m);
      return Rect.fromLTWH(x, y, m.breite * 3.0, m.hoehe * 3.0);
    }

    test('19 Bilder × 3 Lagen: im Spielfeld, auf der Wand, über dem Boden',
        () {
      var n = 0;
      for (final m in SchattenMotiv.values) {
        for (final lage in SchattenLage.values) {
          final r = rechteck(lage.anwenden(m.maske));
          expect(feld.contains(r.topLeft) && feld.contains(r.bottomRight - const Offset(1, 1)),
              isTrue, reason: '${m.name} $lage $r');
          expect(wandFlaeche.contains(r.topLeft), isTrue, reason: '${m.name} $lage $r');
          expect(r.right, lessThanOrEqualTo(wandFlaeche.right));
          expect(r.bottom, lessThanOrEqualTo(127), reason: '${m.name} $lage');
          expect(r.bottom, lessThanOrEqualTo(214));
          expect(r.overlaps(licht), isFalse,
              reason: '${m.name} $lage berührt das Nachtlicht: $r');
          n++;
        }
      }
      expect(n, 19 * 3);
    });

    test('R6 zwei Dinge: alle Paare × 4 Versätze × 3 Lagen', () {
      var n = 0;
      var naechstes = 1e9;
      for (final a in SchattenMotiv.values) {
        for (final b in SchattenMotiv.values) {
          if (a == b) continue;
          for (final v in schattenVersaetze) {
            for (final lage in SchattenLage.values) {
              final m = SchattenMaske.uebereinander(
                lage.anwenden(a.maske),
                lage.anwenden(b.maske),
                v,
              );
              final r = rechteck(m);
              expect(wandFlaeche.contains(r.topLeft), isTrue,
                  reason: '${a.name}+${b.name} $v $lage $r');
              expect(r.right, lessThanOrEqualTo(wandFlaeche.right),
                  reason: '${a.name}+${b.name} $v $lage $r');
              expect(r.bottom, lessThanOrEqualTo(127));
              expect(r.overlaps(licht), isFalse,
                  reason: '${a.name}+${b.name} $v $lage: $r');
              naechstes = r.left - licht.right < naechstes
                  ? r.left - licht.right
                  : naechstes;
              n++;
            }
          }
        }
      }
      expect(n, 19 * 18 * 4 * 3);
      // ignore: avoid_print
      print('MESSUNG kleinster Abstand Schatten–Nachtlicht (R6, alle Paare): '
          '${naechstes.toStringAsFixed(0)} px');
    });
  });

  group('Ablauf', () {
    testWidgets('MG2-1-01: Aufgabe beginnt – Wand, Schatten, Karten, '
        'Fortschritt „Aufgabe 1 von 3“', (tester) async {
      final r = await _pump(tester, SchattenPuzzle.generate(0, Random(1)));
      expect(find.byKey(const ValueKey('schatten-wand')), findsOneWidget);
      expect(find.byKey(const ValueKey('schatten-bild')), findsOneWidget);
      expect(
        find.bySemanticsLabel('Aufgabe 1 von 3'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Schatten an der Wand'), findsOneWidget);
      expect(r.p.fortschritt, 0);
      expect(r.st.fertig, 0);
    });

    testWidgets('MG2-1-03: richtige Karte → richtig, pling, nach 800 ms die '
        'nächste Aufgabe, ein Quadrat mehr', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      final erste = p.aufgabe;
      final i = erste.richtigeKarten.single;
      await r.tipp(i);
      expect(p.karte(i), SchattenKarte.richtig);
      expect(audio.played, contains(Sound.pling));
      expect(p.aufgabeGeloest, isTrue);
      expect(r.st.fertig, 0, reason: 'Quadrat erst mit der nächsten Aufgabe');
      // Schatten wird in 400 ms zum Bild.
      expect(r.st.farbigK(0), lessThan(1));
      await r.ms(400);
      expect(r.st.farbigK(0), 1);
      // Noch nicht 800 ms (10 + 400 + 380 = 790).
      await r.ms(380);
      expect(p.aufgabeNr, 0);
      await r.ms(20);
      expect(p.aufgabeNr, 1, reason: 'nach 800 ms die nächste Aufgabe');
      expect(r.st.fertig, 1);
      expect(find.bySemanticsLabel('Aufgabe 2 von 3'), findsOneWidget);
      expect(p.karte(i), SchattenKarte.offen);
    });

    testWidgets('Gegenversuch MG2-1-03: eine falsche Karte löst keine '
        'Aufgabe aus', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      await r.tipp(r.falscheKarte());
      await r.ms(900);
      expect(p.aufgabeNr, 0);
      expect(p.fortschritt, 0);
      expect(audio.played, isNot(contains(Sound.pling)));
    });

    testWidgets('MG2-1-04: falsche Karte → wackelt, leises wrong, weggelegt, '
        'nicht mehr tippbar', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      final f = r.falscheKarte();
      final vorher = r.karteRect(f);
      await r.tipp(f);
      expect(p.karte(f), SchattenKarte.weggelegt);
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
      expect(
        find.bySemanticsLabel('Karte ${p.aufgabe.karten[f].label}, weggelegt'),
        findsOneWidget,
      );
    });

    testWidgets('Gegenversuch MG2-1-04: die richtige Karte wackelt nicht und '
        'wird nicht weggelegt', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      final i = p.aufgabe.richtigeKarten.single;
      await r.tipp(i);
      expect(r.st.wackelDx(i), 0);
      expect(p.karte(i), isNot(SchattenKarte.weggelegt));
      expect(audio.played, isNot(contains(Sound.wrong)));
    });

    testWidgets('MG2-1-05: dritte Aufgabe gelöst → solved, „Geschafft!“, '
        'nach der Pause zurück ins Level', (tester) async {
      // Zähler 3 → beim Lösen 4: kein Wölkchen, nur die 800 ms.
      final p = SchattenPuzzle.generate(0, Random(3));
      final r = await _pump(tester, p, zaehler: 3);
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

    testWidgets('Gegenversuch MG2-1-05: nach nur zwei Aufgaben kein '
        '„Geschafft!“', (tester) async {
      final p = SchattenPuzzle.generate(0, Random(3));
      final r = await _pump(tester, p, zaehler: 3);
      for (var a = 0; a < 2; a++) {
        await r.loeseAufgabe();
        await r.ms(801);
      }
      await r.ms(3000);
      expect(p.solved, isFalse);
      expect(r.st.banner, isNull);
      expect(r.geloest, 0);
    });

    testWidgets('MG2-1-10: Tipp auf die Wand → nichts', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      await tester.tap(find.byKey(const ValueKey('schatten-wand')));
      await r.ms(900);
      expect(p.fortschritt, 0);
      expect(p.mistakes, 0);
      expect(p.aufgabeNr, 0);
      for (var i = 0; i < p.aufgabe.karten.length; i++) {
        expect(p.karte(i), SchattenKarte.offen);
      }
      expect(audio.played, isNot(contains(Sound.wrong)));
    });

    testWidgets('Gegenversuch MG2-1-10: ein Tipp auf eine Karte ändert '
        'etwas', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      await r.tipp(r.falscheKarte());
      expect(p.mistakes, 1);
    });

    testWidgets('R6 mit zwei Dingen: erste richtige Karte färbt nur ihren '
        'Teil, gelöst erst mit der zweiten (MG2-1-07)', (tester) async {
      final p = _doppel(nr: 0);
      final r = await _pump(tester, p, zaehler: 3);
      final a = p.aufgabe;
      expect(a.richtigeKarten.length, 2);
      final k0 = a.richtigeKarten[0], k1 = a.richtigeKarten[1];
      await r.tipp(k0);
      final j0 = a.ziele.indexOf(a.karten[k0]);
      final j1 = a.ziele.indexOf(a.karten[k1]);
      await r.ms(450);
      expect(r.st.farbigK(j0), 1, reason: 'erster Teil farbig');
      expect(r.st.farbigK(j1), 0, reason: 'zweiter Teil noch Schatten');
      expect(p.aufgabeGeloest, isFalse);
      await r.ms(1500);
      expect(p.aufgabeNr, 0, reason: 'ohne die zweite Karte geht es nicht weiter');
      await r.tipp(k1);
      expect(p.aufgabeGeloest, isTrue);
      await r.ms(450);
      expect(r.st.farbigK(j1), 1);
      await r.ms(400);
      expect(p.aufgabeNr, 1);
    });

    testWidgets('Nachtlicht flackert in 2 Bildern à 300 ms', (tester) async {
      final r = await _pump(tester, SchattenPuzzle.generate(0, Random(1)));
      expect(r.st.flammenBild(0.1), 0);
      expect(r.st.flammenBild(0.35), 1);
      expect(r.st.flammenBild(0.65), 0);
    });
  });

  group('Hilfe (MG2-0-05, MG2-1-08)', () {
    testWidgets('Begleiter → Lösung steht mindestens 1 s → „Geschafft!“, '
        'Rätsel gelöst, 1 Fehler für den Rang', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p, zaehler: 3);
      await r.tipp(r.falscheKarte());
      await _hilfeBisBegleiter(tester);
      // Begleiter-Animation 1,4 s.
      await r.bisHilfeGeloest();
      expect(p.solved, isTrue);
      expect(p.mitHilfe, isTrue);
      expect(p.fehlerFuerRang, 2, reason: '1 falscher Tipp + 1 für die Hilfe');
      expect(r.hilfeGenutzt, 1);
      // Die richtige Karte ist gold, der Schatten wird Bild.
      for (final i in p.aufgabe.richtigeKarten) {
        expect(p.karte(i), SchattenKarte.richtig);
      }
      expect(r.st.fertig, 3);
      await r.ms(400);
      expect(r.st.farbigK(0), 1);
      // 1 s stehen, dann „Geschafft!“.
      expect(r.st.banner, isNull);
      await r.ms(450); // 850 ms seit der Lösung (± 50 ms Schritt)
      expect(r.st.banner, isNull, reason: 'noch keine 1 s');
      await r.ms(250); // ≥ 1,1 s
      expect(r.st.banner, 'Geschafft!');
      await r.ms(1000);
      expect(r.geloest, 1);
    });

    testWidgets('Hilfe: die richtige Karte hüpft 2 px', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p, zaehler: 3);
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      final i = p.aufgabe.richtigeKarten.single;
      await r.ms(150); // Mitte des Hüpfens (300 ms)
      expect(r.st.hupfDy(i), -2);
      await r.ms(400);
      expect(r.st.hupfDy(i), 0);
    });

    testWidgets('Hilfe in R6: beide richtigen Karten werden gold', (
      tester,
    ) async {
      final p = _doppel(nr: 0);
      final r = await _pump(tester, p, zaehler: 3);
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      expect(p.solved, isTrue);
      expect(p.aufgabe.richtigeKarten.length, 2);
      for (final i in p.aufgabe.richtigeKarten) {
        expect(p.karte(i), SchattenKarte.richtig);
      }
      await r.ms(450);
      expect(r.st.farbigK(0), 1);
      expect(r.st.farbigK(1), 1);
    });

    testWidgets('Gegenversuch: ohne Hilfe-Knopf bleibt das Rätsel offen', (
      tester,
    ) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p, zaehler: 3);
      await r.ms(5000);
      expect(p.solved, isFalse);
      expect(r.st.banner, isNull);
    });
  });

  group('Wölkchen schatten_aha (MG2-1-11, MG2-1-13)', () {
    Future<_Rig> bisZurLetztenAufgabe(
      WidgetTester tester,
      SchattenPuzzle p, {
      int zaehler = 0,
    }) async {
      final r = await _pump(tester, p, zaehler: zaehler);
      for (var a = 0; a < 2; a++) {
        await r.loeseAufgabe();
        await r.ms(801);
      }
      return r;
    }

    for (final (rang, karten) in const [(0, 3), (1, 4), (3, 5)]) {
      testWidgets('MG2-1-13: $karten Karten – Wölkchen x 10–117, y 37–61, '
          'berührt weder Wand noch Karten, Text zweizeilig und ganz drin, '
          'nach 2 s weg', (tester) async {
        final p = SchattenPuzzle.generate(rang, Random(5));
        final r = await bisZurLetztenAufgabe(tester, p);
        expect(p.aufgabe.karten.length, karten);
        // Vor der Lösung kein Wölkchen, Banderole und Fortschritt stehen.
        expect(find.byKey(const ValueKey('schatten-wolke')), findsNothing);
        expect(find.byKey(const ValueKey('schatten-fortschritt')),
            findsOneWidget);
        await r.loeseAufgabe();
        final wolke = find.byKey(const ValueKey('schatten-wolke'));
        expect(wolke, findsOneWidget);
        final w = r.buehne(wolke);
        expect(w, const Rect.fromLTRB(10, 37, 118, 62),
            reason: 'x 10–117, y 37–61 (Ränder eingeschlossen)');
        // Wand: Rahmen y 64 → 2 px Abstand.
        final wand = r.buehne(find.byKey(const ValueKey('schatten-wand')));
        expect(w.overlaps(wand), isFalse);
        expect(wand.top - w.bottom, 2);
        for (var i = 0; i < karten; i++) {
          final k = r.karteRect(i).inflate(2);
          expect(w.overlaps(k), isFalse, reason: 'Karte $i samt Goldrahmen');
          expect(k.top - w.bottom, greaterThanOrEqualTo(74),
              reason: 'Abstand zu den Karten');
        }
        // Das farbige Bild (der Schatten) ist ganz frei.
        final bild = r.buehne(find.byKey(const ValueKey('schatten-bild')));
        expect(w.overlaps(bild), isFalse);
        // Text: genau zwei Zeilen, ganz im Wölkchen, in x 11–116, y 38–60.
        final text = find.byKey(const ValueKey('schatten-wolke-text'));
        expect(text, findsOneWidget);
        final t = tester.widget<FittedBox>(text);
        final txt = t.child! as Text;
        expect(txt.data, 'Siehst du? Es war\nnur ein Schatten!');
        expect(txt.data!.split('\n').length, 2);
        final tr = tester.getRect(find.descendant(
          of: text,
          matching: find.byType(Text),
        ));
        final o = r.ursprung;
        final tb = Rect.fromLTRB(
          (tr.left - o.dx) / r.s,
          (tr.top - o.dy) / r.s,
          (tr.right - o.dx) / r.s,
          (tr.bottom - o.dy) / r.s,
        );
        expect(tb.left, greaterThanOrEqualTo(11), reason: '$tb');
        expect(tb.right, lessThanOrEqualTo(117));
        expect(tb.top, greaterThanOrEqualTo(38));
        expect(tb.bottom, lessThanOrEqualTo(61));
        // Banderole und Fortschritt sind abgedeckt, nicht doppelt gelesen.
        expect(find.byKey(const ValueKey('schatten-fortschritt')),
            findsNothing);
        // 2 s: weg, Banderole und Fortschritt wieder da.
        await r.ms(1900);
        expect(find.byKey(const ValueKey('schatten-wolke')), findsOneWidget);
        await r.ms(150);
        expect(find.byKey(const ValueKey('schatten-wolke')), findsNothing);
        expect(find.byKey(const ValueKey('schatten-fortschritt')),
            findsOneWidget);
      });
    }

    testWidgets('Gegenversuch MG2-1-13: in Aufgabe 1 und 2 gibt es kein '
        'Wölkchen', (tester) async {
      final p = SchattenPuzzle.generate(1, Random(5));
      final r = await _pump(tester, p);
      await r.loeseAufgabe();
      await r.ms(100);
      expect(find.byKey(const ValueKey('schatten-wolke')), findsNothing);
    });

    testWidgets('MG2-1-11: Rätsel 1, 2 und 3 mit Stimme VOR dem Lob, Rätsel '
        '4 ohne', (tester) async {
      for (final (zaehler, ja) in const [
        (0, true),
        (1, true),
        (2, true),
        (3, false),
        (4, false),
      ]) {
        stimme.gesagt.clear();
        final p = SchattenPuzzle.generate(0, Random(zaehler + 10));
        final r = await bisZurLetztenAufgabe(tester, p, zaehler: zaehler);
        await r.loeseAufgabe();
        final wolke = find.byKey(const ValueKey('schatten-wolke'));
        expect(wolke.evaluate().isNotEmpty, ja, reason: 'Zähler $zaehler');
        if (ja) {
          expect(stimme.gesagt.first, VoiceLine.schattenAha);
          expect(stimme.gesagt.length, greaterThanOrEqualTo(2),
              reason: 'danach das Lob in derselben Kette');
          expect(stimme.gesagt[1], startsWith('lob_'));
          expect(stimme.gesagt, contains(VoiceLine.lobOhneHilfe));
          expect(stimme.gesagt.indexOf(VoiceLine.schattenAha),
              lessThan(stimme.gesagt.indexOf(VoiceLine.lobOhneHilfe)));
          // Erst nach den 2 s kommt „Geschafft!“.
          await r.ms(1900);
          expect(r.st.banner, isNull);
          await r.ms(150);
          expect(r.st.banner, 'Geschafft!');
        } else {
          expect(stimme.gesagt, isNot(contains(VoiceLine.schattenAha)));
          await r.ms(1000);
          expect(r.st.banner, 'Geschafft!');
          // Standard-Lob 400 ms nach der Fanfare.
          await r.ms(450);
          expect(stimme.gesagt.any((s) => s.startsWith('lob_')), isTrue);
        }
        await r.ms(1500);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Gegenversuch MG2-1-11: mit Zähler 3 (4. Rätsel) kein '
        'Wölkchen und keine Stimme', (tester) async {
      final p = SchattenPuzzle.generate(0, Random(7));
      final r = await bisZurLetztenAufgabe(tester, p, zaehler: 3);
      await r.loeseAufgabe();
      expect(find.byKey(const ValueKey('schatten-wolke')), findsNothing);
      expect(stimme.gesagt, isNot(contains(VoiceLine.schattenAha)));
    });

    testWidgets('mit Hilfe: Wölkchen, Stimme ohne „lob_ohne_hilfe“',
        (tester) async {
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p, zaehler: 0);
      await _hilfeBisBegleiter(tester);
      await r.bisHilfeGeloest();
      expect(find.byKey(const ValueKey('schatten-wolke')), findsOneWidget);
      expect(stimme.gesagt, contains(VoiceLine.schattenAha));
      expect(stimme.gesagt, isNot(contains(VoiceLine.lobOhneHilfe)));
    });
  });

  group('TalkBack (MG2-0-14, Namen)', () {
    testWidgets('Karte Teddy → weggelegt / richtig', (tester) async {
      final handle = tester.ensureSemantics();
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p);
      final a = p.aufgabe;
      for (final k in a.karten) {
        expect(find.bySemanticsLabel('Karte ${k.label}'), findsOneWidget);
      }
      final f = r.falscheKarte();
      await r.tipp(f);
      expect(
        find.bySemanticsLabel('Karte ${a.karten[f].label}, weggelegt'),
        findsOneWidget,
      );
      final i = a.richtigeKarten.single;
      await r.tipp(i);
      expect(
        find.bySemanticsLabel('Karte ${a.karten[i].label}, richtig'),
        findsOneWidget,
      );
      handle.dispose();
    });

    test('Namen: Spec-Wortlaut', () {
      expect(bildKartenName('Teddy', BildKartenZustand.normal), 'Karte Teddy');
      expect(bildKartenName('Teddy', BildKartenZustand.weggelegt),
          'Karte Teddy, weggelegt');
      expect(bildKartenName('Teddy', BildKartenZustand.richtig),
          'Karte Teddy, richtig');
      expect(fortschrittName(2), 'Aufgabe 2 von 3');
    });
  });

  group('„Animationen entfernen“ (MG2-0-13)', () {
    testWidgets('kein Wackeln, kein Flackern, kein Funkeln; Ergebnis sofort, '
        'alles per Tippen spielbar', (tester) async {
      animationenAusOverride = true;
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p, zaehler: 3);
      expect(r.st.flammenBild(0.35), 0, reason: 'kein Flackern');
      final f = r.falscheKarte();
      await r.tipp(f);
      expect(p.karte(f), SchattenKarte.weggelegt);
      expect(r.st.wackelDx(f), 0, reason: 'kein Wackeln');
      final i = p.aufgabe.richtigeKarten.single;
      await r.tipp(i);
      expect(r.st.farbigK(0), 1, reason: 'Bild sofort, ohne Übergang');
      expect(r.st.funkelt, isFalse, reason: 'kein Funkeln');
      await r.ms(801);
      expect(p.aufgabeNr, 1, reason: 'bleibt spielbar');
    });

    testWidgets('Gegenversuch MG2-0-13: ohne die Einstellung wackelt es, '
        'flackert es und blendet das Bild ein', (tester) async {
      animationenAusOverride = false;
      final p = SchattenPuzzle.generate(1, Random(2));
      final r = await _pump(tester, p, zaehler: 3);
      await r.tipp(r.falscheKarte());
      expect(r.st.wackelDx(_letzteWeggelegt(p)), isNot(0));
      await r.tipp(p.aufgabe.richtigeKarten.single);
      expect(r.st.farbigK(0), lessThan(1));
      expect(r.st.funkelt, isTrue);
      expect(r.st.flammenBild(0.35), 1);
    });
  });

  group('Bausteine für Karte 7 (bildkarten.dart)', () {
    test('Wackeln: ±1 px, 4 Bilder à 50 ms, danach 0', () {
      animationenAusOverride = false;
      expect([for (var k = 0; k < 4; k++) wackelVersatz(k * 0.05 + 0.01)],
          [1.0, -1.0, 1.0, -1.0]);
      expect(wackelVersatz(0.2), 0);
      expect(wackelVersatz(1), 0);
      animationenAusOverride = true;
      expect(wackelVersatz(0.01), 0);
    });

    test('Plätze für 3, 4 und 5 Karten wie in 10.1', () {
      expect(bildKartenPlaetze(3), [(12.0, 152.0), (49.0, 152.0), (86.0, 152.0)]);
      expect(bildKartenPlaetze(4),
          [(31.0, 138.0), (67.0, 138.0), (31.0, 176.0), (67.0, 176.0)]);
      expect(bildKartenPlaetze(5), [
        (12.0, 138.0),
        (49.0, 138.0),
        (86.0, 138.0),
        (31.0, 176.0),
        (67.0, 176.0),
      ]);
      expect(() => bildKartenPlaetze(6), throwsArgumentError);
    });
  });
}

int _letzteWeggelegt(SchattenPuzzle p) {
  for (var i = 0; i < p.aufgabe.karten.length; i++) {
    if (p.karte(i) == SchattenKarte.weggelegt) return i;
  }
  throw StateError('keine weggelegte Karte');
}
