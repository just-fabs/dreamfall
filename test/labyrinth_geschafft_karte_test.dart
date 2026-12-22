import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/geschafft_sterne.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:dreamfall/ui/vorlese_knopf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/geschafft_karte.dart';
import 'helpers/profile_rig.dart';

/// Geschafft-Karte und Mut-Buch mit Schäfchen-Sternen (UX-Spec 11.6).

/// Die zwei Zielbreiten mit dem Maßstab, den das Spiel dort wählt.
const _geraete = [
  (name: '360 dp', w: 360.0, h: 800.0, dpr: 3.0, s: 2.0),
  (name: '412 dp', w: 412.0, h: 915.0, dpr: 2.625, s: 6 / 2.625),
];

void main() {
  late SilentAudio audio;
  setUpAll(ladeSchrift);
  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
  });
  tearDown(() => animationenAusOverride = null);

  int plings() => audio.played.where((t) => t == Sound.pling).length;

  Future<void> warte(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  group('Sternzeile', () {
    test('LA-65: 4 + 2 + 2 sind 94 px in drei Gruppen, Lagen der Spec', () {
      final z = sternZeile(4, 2, 140, s: 2);
      expect(sternZeileBreite(4, 2, s: 2), 94);
      expect([for (final p in z) p.x], [23, 34, 45, 56, 71, 82, 97, 108]);
      expect(z.every((p) => p.y == 84), isTrue);
    });

    test('LA-66: Eine leere Gruppe entfällt samt Lücke', () {
      expect(
        [for (final p in sternZeile(3, 0, 140, s: 1)) p.x],
        [47, 58, 69, 84],
      );
      expect(sternZeile(4, 2, 140), sternZeile(4, 2, 140, s: 0));
      expect(sternZeileBreite(2, 0), 20);
      expect(sternZeileBreite(2, 0, s: 2), 20 + 6 + 20);
      expect(sternZeileBreite(2, 2), 20 + 6 + 20);
    });

    test('LA-75: Schäfchen-Sterne sind eine eigene Gruppe ohne Kreuz', () {
      for (var r = 2; r <= 4; r++) {
        for (var f = 0; f <= 2; f++) {
          for (var s = 1; s <= 2; s++) {
            final z = sternZeile(r, f, 140, s: s);
            expect(z.length, r + f + s);
            expect(sternZeileBreite(r, f, s: s), lessThanOrEqualTo(94));
            for (var i = 0; i < z.length; i++) {
              expect(z[i].gefunden, i >= r && i < r + f);
              if (i == 0) continue;
              expect(
                z[i].x - z[i - 1].x - sternGroesse,
                (f > 0 && i == r) || i == r + f ? 6 : 2,
                reason: '$r + $f + $s, vor Stern $i',
              );
            }
          }
        }
      }
    });

    test('LA-65, LA-66: Semantik und Texte', () {
      expect(
        sternSemantik(4, 2, s: 2),
        'Mut-Sterne: 8, davon 2 gefunden, 2 Schäfchen im Bett',
      );
      expect(sternSemantik(3, 0, s: 1), 'Mut-Sterne: 4, 1 Schäfchen im Bett');
      expect(sternSemantik(3, 1), 'Mut-Sterne: 4, davon 1 gefunden');
      expect(sternSumme(4, 2, s: 2), '+8 Mut-Sterne');
      expect(sternSchaefchenText(1), '1 Schäfchen im Bett');
      expect(sternSchaefchenText(2), '2 Schäfchen im Bett');
    });
  });

  for (final d in _geraete) {
    testWidgets('LA-65, LA-66: jede Kombination auf ${d.name}: feste Plätze, '
        'nichts überlappt, nichts läuft über', (tester) async {
      setzeBildschirm(tester, d.w, d.h, d.dpr);
      final s = d.s;
      for (var r = 2; r <= 4; r++) {
        for (var f = 0; f <= 2; f++) {
          for (var schafe = 0; schafe <= 2; schafe++) {
            for (final hilfe in [false, true]) {
              final fall = '$r + $f + $schafe, Hilfe $hilfe';
              await zeigeKarte(
                tester,
                s: s,
                r: r,
                f: f,
                schafe: schafe,
                hilfe: hilfe,
              );
              expect(tester.takeException(), isNull, reason: fall);
              final karte = kartenRect(tester);
              expect(karte.width / s, closeTo(140, 0.01), reason: fall);
              expect(karte.height / s, closeTo(205, 0.01), reason: fall);
              final schirm = Rect.fromLTWH(0, 0, d.w, d.h);
              expect(schirm.expandToInclude(karte), schirm, reason: fall);

              // Feste Zeilen: Text → y der Zeile (9 px hoch).
              final zeilen = <String, double>{
                'Du hast es': 65,
                'geschafft!': 74,
                '+${r + f + schafe} Mut-Sterne': 97,
                if (f > 0) '$f davon gefunden': 106,
                if (schafe > 0) '$schafe Schäfchen im Bett': 115,
                if (hilfe) '+1 Hilfe zurück!': 124,
              };
              final texte = gezeichneteTexte(tester);
              expect(
                {for (final t in texte) t.text},
                {'Guten Morgen!', ...zeilen.keys, 'Mut-Buch', 'Nächste Nacht'},
                reason: fall,
              );
              final flaechen = <String, Rect>{};
              for (final (:text, :rect, :faktor) in texte) {
                final p = Rect.fromLTRB(
                  (rect.left - karte.left) / s,
                  (rect.top - karte.top) / s,
                  (rect.right - karte.left) / s,
                  (rect.bottom - karte.top) / s,
                );
                expect(faktor, closeTo(1, 0.001), reason: '$fall: $text');
                expect(p.left, greaterThan(5), reason: '$fall: $text');
                expect(p.right, lessThan(135), reason: '$fall: $text');
                final y = zeilen[text];
                if (y == null) continue;
                expect(p.top, greaterThanOrEqualTo(y), reason: '$fall: $text');
                expect(
                  p.bottom,
                  lessThanOrEqualTo(y + 9),
                  reason: '$fall: $text',
                );
                flaechen[text] = p;
              }
              final z = sternZeile(r, f, 140, s: schafe);
              flaechen['Sterne'] = Rect.fromLTRB(
                z.first.x + 0,
                z.first.y - 1,
                z.last.x + 10,
                z.last.y + 9,
              );
              for (final (n, finder) in [
                ('Mut-Buch', find.byKey(const ValueKey('karte-zweit'))),
                ('Nächste Nacht', find.byKey(const ValueKey('karte-haupt'))),
                ('Vorlesen', find.byType(VorleseKnopf)),
              ]) {
                flaechen[n] = inKarte(tester, finder, s);
              }
              final liste = flaechen.entries.toList();
              for (var i = 0; i < liste.length; i++) {
                for (var j = i + 1; j < liste.length; j++) {
                  expect(
                    liste[i].value.deflate(0.01).overlaps(liste[j].value),
                    isFalse,
                    reason: '$fall: ${liste[i]} über ${liste[j]}',
                  );
                }
              }
              // Die Knöpfe enden 9 px tiefer als bisher (188 und 158).
              expect(flaechen['Nächste Nacht']!.bottom, closeTo(197, 0.01));
              expect(flaechen['Mut-Buch']!.bottom, closeTo(167, 0.01));
              expect(flaechen['Vorlesen']!.bottom, closeTo(197, 0.01));
            }
          }
        }
      }
    });
  }

  testWidgets('LA-65: Die Karte sagt die Sterne als einen Satz an', (
    tester,
  ) async {
    final semantik = tester.ensureSemantics();
    setzeBildschirm(tester, 360, 800, 3);
    await zeigeKarte(tester, s: 2, r: 4, f: 2, schafe: 2);
    expect(
      find.bySemanticsLabel(
        'Mut-Sterne: 8, davon 2 gefunden, 2 Schäfchen im Bett',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('2 Schäfchen im Bett'), findsNothing);
    semantik.dispose();
  });

  testWidgets('„Eingeholt“ hat keinen Zweitknopf und bleibt 150 hoch', (
    tester,
  ) async {
    setzeBildschirm(tester, 360, 800, 3);
    await tester.pumpWidget(
      MaterialApp(
        home: MessageCard(
          game: DreamfallGame(seed: 1)..pixelScale.value = 2,
          title: 'Hihi!',
          text: 'Grummel hat dich eingeholt',
          button: 'Nochmal',
          onPressed: () {},
        ),
      ),
    );
    expect(kartenRect(tester).size, const Size(280, 300));
  });

  testWidgets('Kleines Display mit großer Schrift: kein Absturz', (
    tester,
  ) async {
    setzeBildschirm(tester, 320, 480, 2);
    await zeigeKarte(
      tester,
      s: 1.5,
      r: 4,
      f: 2,
      schafe: 2,
      hilfe: true,
      textFaktor: 2,
    );
    await warte(tester, 2000);
    expect(tester.takeException(), isNull);
  });

  group('pling', () {
    testWidgets('je gefundenem und je Schäfchen-Stern, wenn er erscheint', (
      tester,
    ) async {
      setzeBildschirm(tester, 360, 800, 3);
      await zeigeKarte(tester, s: 2, r: 4, f: 2, schafe: 2);
      // Sterne 5 bis 8 erscheinen bei 900, 1050, 1200 und 1350 ms.
      await warte(tester, 880);
      expect(plings(), 0, reason: 'Rätsel-Sterne sind still');
      for (var n = 1; n <= 4; n++) {
        await warte(tester, n == 1 ? 60 : 150);
        expect(plings(), n);
      }
      await warte(tester, 1500);
      expect(plings(), 4);
    });

    testWidgets('nur Schäfchen: 3 + 0 + 1 macht einmal pling', (tester) async {
      setzeBildschirm(tester, 360, 800, 3);
      await zeigeKarte(tester, s: 2, r: 3, f: 0, schafe: 1);
      await warte(tester, 730);
      expect(plings(), 0);
      await warte(tester, 1500);
      expect(plings(), 1);
    });

    testWidgets('gar nicht bei „Animationen entfernen“', (tester) async {
      animationenAusOverride = true;
      setzeBildschirm(tester, 360, 800, 3);
      await zeigeKarte(tester, s: 2, r: 4, f: 2, schafe: 2);
      await warte(tester, 2000);
      expect(plings(), 0);
    });
  });

  group('LA-69: Mut-Buch-Plättchen', () {
    test('Raster 4 × 2, Block 19 × 9', () {
      expect((mutBuchBlockB, mutBuchBlockH), (19, 9));
      expect(mutBuchSternPlaetze(), [
        for (final y in [0, 5])
          for (final x in [0, 5, 10, 15]) (x, y),
      ]);
    });

    testWidgets('Semantik zählt Rätsel, Sternchen und Schäfchen', (
      tester,
    ) async {
      final semantik = tester.ensureSemantics();
      final p =
          testProfil(
            naechstesLevel: 10,
            sterne: [0, 0, 0, 0, 0, 0, 4, 3, 1],
            geschafft: [for (var i = 0; i < 16; i++) i < 9],
          ).copyWith(
            fundeLevel: [0, 0, 0, 0, 0, 0, 2, 0, 0],
            schaefchenLevel: [0, 0, 0, 0, 0, 0, 2, 1, 0],
          );
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              for (final l in [7, 8, 9])
                MutBuchPlaettchen(s: 4, profil: p, level: l),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel('Level 7, 8 Mut-Sterne'), findsOneWidget);
      expect(find.bySemanticsLabel('Level 8, 4 Mut-Sterne'), findsOneWidget);
      expect(find.bySemanticsLabel('Level 9, 1 Mut-Stern'), findsOneWidget);
      semantik.dispose();
    });
  });
}
