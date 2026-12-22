import 'dart:io';

import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/audio/sprache.dart';
import 'package:dreamfall/audio/voice_lines.dart';
import 'package:dreamfall/core/profil.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:dreamfall/ui/geschafft_sterne.dart';
import 'package:dreamfall/ui/profile/kinder_screens.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/profile_rig.dart';

/// Stufe 2d: Geschafft-Karte mit Sternzeile (L2-21), Sprachkette (L2-22),
/// Mut-Buch-Plättchen (L2-24) und die vier neuen Clips.
/// L2-23 (Bestwert `fundeLevel`) steckt in `labyrinth_durchgang_test.dart` /
/// den Profil-Tests und bleibt unverändert.

const _kid = PlayerSetup(name: 'Maximilian', albtraumName: 'Grummelmax');

DreamfallGame _spiel(WidgetTester tester) => tester
    .widget<GameWidget<DreamfallGame>>(find.byType(GameWidget<DreamfallGame>))
    .game!;

void main() {
  late StilleStimme stimme;
  late SilentAudio audio;

  setUp(() {
    audio = SilentAudio();
    Sfx.out = audio;
    stimme = StilleStimme();
    Sprache.out = stimme;
    Sprache.zuruecksetzen();
  });

  tearDown(() {
    Sprache.out = StilleStimme();
    Sprache.zuruecksetzen();
    animationenAusOverride = null;
  });

  group(
    'L2-22: Sprachkette level_geschafft → sterne_N → sterne_gefunden_f',
    () {
      // (N, f, erwartete Kette, Pausen)
      final faelle = <(int, int, List<String>)>[
        (5, 0, ['level_geschafft', 'sterne_5']),
        (6, 0, ['level_geschafft', 'sterne_6']),
        (5, 1, ['level_geschafft', 'sterne_5', 'sterne_gefunden_1']),
        (6, 1, ['level_geschafft', 'sterne_6', 'sterne_gefunden_1']),
        (5, 2, ['level_geschafft', 'sterne_5', 'sterne_gefunden_2']),
        (6, 2, ['level_geschafft', 'sterne_6', 'sterne_gefunden_2']),
        (2, 0, ['level_geschafft', 'sterne_2']),
        (3, 1, ['level_geschafft', 'sterne_3', 'sterne_gefunden_1']),
        (4, 2, ['level_geschafft', 'sterne_4', 'sterne_gefunden_2']),
      ];
      for (final (n, f, kette) in faelle) {
        test('N = $n, f = $f', () {
          Sprache.sageGeschafft(n, funde: f);
          expect(stimme.gesagt, kette);
          expect(stimme.pausen.single, List.filled(kette.length - 1, 300));
        });
      }

      test('„Hilfe zurück“ kommt zuletzt, wieder nach 300 ms', () {
        Sprache.sageGeschafft(6, funde: 2, hilfeZurueck: true);
        expect(stimme.gesagt, [
          'level_geschafft',
          'sterne_6',
          'sterne_gefunden_2',
          VoiceLine.hilfeZurueck,
        ]);
        expect(stimme.pausen.single, [300, 300, 300]);
      });

      test(
        'ohne Fund: wie bisher level_geschafft → sterne_N → Hilfe zurück',
        () {
          Sprache.sageGeschafft(3, hilfeZurueck: true);
          expect(stimme.gesagt, [
            'level_geschafft',
            'sterne_3',
            VoiceLine.hilfeZurueck,
          ]);
          expect(stimme.pausen.single, [300, 300]);
        },
      );

      test('alle Glieder der Kette haben Text und Datei', () {
        for (final id in [
          for (var n = 0; n <= 6; n++) 'sterne_$n',
          'sterne_gefunden_1',
          'sterne_gefunden_2',
          'level_geschafft',
        ]) {
          expect(voiceLineText.containsKey(id), isTrue, reason: id);
          expect(File('assets/voice/$id.mp3').existsSync(), isTrue, reason: id);
        }
      });
    },
  );

  group('Vier neue Clips (9.6)', () {
    const texte = {
      'sterne_5': 'Du bekommst fünf\nMut-Sterne!',
      'sterne_6': 'Du bekommst sechs\nMut-Sterne!',
      'sterne_gefunden_1': 'Einen davon hast\ndu unterwegs\ngefunden!',
      'sterne_gefunden_2': 'Zwei davon hast du\nunterwegs gefunden!',
    };

    test(
      'Text mit den Zeilenumbrüchen der Spec, höchstens 20 Zeichen je Zeile',
      () {
        texte.forEach((id, text) {
          expect(voiceLineText[id], text, reason: id);
          for (final z in text.split('\n')) {
            expect(z.length, lessThanOrEqualTo(20), reason: '$id: „$z“');
          }
          expect(text.split('\n').length, lessThanOrEqualTo(4));
        });
      },
    );

    test('als Konstante, im Text-Verzeichnis, in der TSV und als Datei', () {
      final tsv = File('tool/voice_lines.tsv').readAsStringSync();
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/voice/'));
      for (final id in texte.keys) {
        final datei = File('assets/voice/$id.mp3');
        expect(datei.existsSync(), isTrue, reason: id);
        expect(datei.lengthSync(), greaterThan(2000), reason: id);
        expect(tsv, contains('\n$id\t'), reason: id);
      }
      expect(VoiceLine.sterne5, 'sterne_5');
      expect(VoiceLine.sterne6, 'sterne_6');
      expect(VoiceLine.sterneGefunden1, 'sterne_gefunden_1');
      expect(VoiceLine.sterneGefunden2, 'sterne_gefunden_2');
    });

    test('Die Tor-Clips kamen erst mit Stufe 3d dazu (jetzt vorhanden)', () {
      for (final id in ['level_tor_zu', 'level_tor_auf']) {
        expect(voiceLineText.containsKey(id), isTrue, reason: id);
        expect(File('assets/voice/$id.mp3').existsSync(), isTrue, reason: id);
      }
    });
  });

  group('L2-21: Sternzeile (Plätze und Texte)', () {
    test(
      'r = 4, f = 2: 4 Rätsel-Sterne, 6 px Lücke, 2 gefundene, 68 px breit',
      () {
        final z = sternZeile(4, 2, 140);
        expect(z.length, 6);
        expect(sternZeileBreite(4, 2), 68);
        expect(
          [for (final p in z) p.gefunden],
          [false, false, false, false, true, true],
        );
        // Innerhalb einer Gruppe 2 px Abstand, zwischen den Gruppen 6 px.
        for (var i = 1; i < 6; i++) {
          final luecke = z[i].x - (z[i - 1].x + sternGroesse);
          expect(luecke, i == 4 ? 6 : 2, reason: 'Lücke vor Stern $i');
        }
        // Mittig auf der Karte: links 36 px, rechts 36 px.
        expect(z.first.x, 36);
        expect(140 - (z.last.x + sternGroesse), 36);
        expect(z.every((p) => p.y == 84), isTrue);
      },
    );

    test('r = 2, f = 0: zwei Sterne, keine Lücke, keine gefundenen', () {
      final z = sternZeile(2, 0, 140);
      expect(z.length, 2);
      expect(z.any((p) => p.gefunden), isFalse);
      expect(z[1].x - z[0].x, 11);
    });

    test(
      'nie breiter als 68 px, auch bei allen Kombinationen bis 6 Sternen',
      () {
        for (var r = 0; r <= 4; r++) {
          for (var f = 0; f <= 2; f++) {
            expect(sternZeileBreite(r, f), lessThanOrEqualTo(68));
          }
        }
      },
    );

    test('Texte: „+N Mut-Sterne“ mit N = r + f, „f davon gefunden“', () {
      expect(sternSumme(4, 2), '+6 Mut-Sterne');
      expect(sternSumme(2, 0), '+2 Mut-Sterne');
      expect(sternSumme(3, 2), '+5 Mut-Sterne');
      expect(sternGefundenText(1), '1 davon gefunden');
      expect(sternGefundenText(2), '2 davon gefunden');
    });

    test('Semantik: „Mut-Sterne: 5, davon 2 gefunden“', () {
      expect(sternSemantik(3, 2), 'Mut-Sterne: 5, davon 2 gefunden');
      expect(sternSemantik(4, 1), 'Mut-Sterne: 5, davon 1 gefunden');
      expect(sternSemantik(2, 0), 'Mut-Sterne: 2');
    });

    test('Erscheinen: 300 ms nach dem Öffnen, alle 150 ms, Hüpfer 2 px', () {
      expect(sternErscheintMs(0), 300);
      expect(sternErscheintMs(1), 450);
      expect(sternErscheintMs(5), 1050);
      expect(sternHub(0, 299), isNull);
      expect(sternHub(0, 300), 2);
      expect(sternHub(0, 399), 2);
      expect(sternHub(0, 400), 1);
      expect(sternHub(0, 500), 0);
      expect(sternHub(1, 449), isNull);
      expect(sternHub(1, 450), 2);
    });
  });

  group('L2-21 / L2-22 an der echten Karte', () {
    Future<DreamfallGame> kartePruefen(
      WidgetTester tester, {
      required int r,
      required int f,
      bool hilfe = false,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const DreamfallApp(seed: 3, startLevel: 5, setup: _kid),
      );
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final g = _spiel(tester);
      expect(g.session.plan.sternchen.length, greaterThanOrEqualTo(f));
      for (final c in g.session.plan.sternchen.take(f)) {
        expect(g.session.sammleSternchen(c), isTrue);
      }
      g.mutSterneLevel = r;
      g.hilfeErstattet = hilfe;
      stimme.gesagt.clear();
      stimme.pausen.clear();
      audio.played.clear();
      g.overlays.add(Overlays.won);
      return g;
    }

    Future<void> warte(WidgetTester tester, int ms) async {
      for (var t = 0; t < ms; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    testWidgets('r = 4, f = 2: Kette, 2 × pling, Texte, Semantik', (
      tester,
    ) async {
      final semantik = tester.ensureSemantics();
      await kartePruefen(tester, r: 4, f: 2, hilfe: true);
      await warte(tester, 100);
      expect(audio.played.where((s) => s == Sound.pling), isEmpty);
      await warte(tester, 2000);
      expect(stimme.gesagt, [
        'level_geschafft',
        'sterne_6',
        'sterne_gefunden_2',
        VoiceLine.hilfeZurueck,
      ]);
      expect(stimme.pausen.last, [300, 300, 300]);
      expect(
        audio.played.where((s) => s == Sound.pling).length,
        2,
        reason: 'ein pling je gefundenem Stern',
      );
      expect(find.text('+6 Mut-Sterne'), findsOneWidget);
      expect(find.text('2 davon gefunden'), findsOneWidget);
      expect(find.text('+1 Hilfe zurück!'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Mut-Sterne: 6, davon 2 gefunden'),
        findsOneWidget,
      );
      semantik.dispose();
    });

    testWidgets('pling kommt erst, wenn der gefundene Stern erscheint', (
      tester,
    ) async {
      await kartePruefen(tester, r: 4, f: 2);
      // Gefundene Sterne sind Nr. 5 und 6 (Index 4, 5): 900 und 1050 ms.
      int plings() => audio.played.where((s) => s == Sound.pling).length;
      await warte(tester, 800);
      expect(plings(), 0, reason: 'Rätsel-Sterne machen kein pling');
      await warte(tester, 160);
      expect(plings(), 1);
      await warte(tester, 200);
      expect(plings(), 2);
    });

    testWidgets('r = 2, f = 0: keine Zeile „davon gefunden“, kein pling', (
      tester,
    ) async {
      final semantik = tester.ensureSemantics();
      await kartePruefen(tester, r: 2, f: 0);
      await warte(tester, 2000);
      expect(stimme.gesagt, ['level_geschafft', 'sterne_2']);
      expect(stimme.pausen.last, [300]);
      expect(find.text('+2 Mut-Sterne'), findsOneWidget);
      expect(find.textContaining('davon gefunden'), findsNothing);
      expect(audio.played.where((s) => s == Sound.pling), isEmpty);
      expect(find.bySemanticsLabel('Mut-Sterne: 2'), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('„Animationen entfernen“: sofort da, ohne Ton', (tester) async {
      animationenAusOverride = true;
      await kartePruefen(tester, r: 4, f: 2);
      await warte(tester, 2000);
      expect(audio.played.where((s) => s == Sound.pling), isEmpty);
      // Die Sprache läuft trotzdem (sie gehört nicht zu den Animationen).
      expect(stimme.gesagt.take(3), [
        'level_geschafft',
        'sterne_6',
        'sterne_gefunden_2',
      ]);
    });
  });

  group('L2-24: Mut-Buch-Plättchen', () {
    Profil profil() => testProfil(naechstesLevel: 5).copyWith(
      geschafft: [for (var i = 0; i < 16; i++) i < 4],
      sterneLevel: [4, 4, 4, 3, ...List.filled(12, 0)],
      fundeLevel: [0, 2, 2, 0, ...List.filled(12, 0)],
    );

    testWidgets('Semantik: „Level 3, 6 Mut-Sterne“ (Rätsel- plus gefundene)', (
      tester,
    ) async {
      final semantik = tester.ensureSemantics();
      final p = profil();
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              for (final l in [1, 2, 3, 4])
                MutBuchPlaettchen(s: 4, profil: p, level: l),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel('Level 3, 6 Mut-Sterne'), findsOneWidget);
      expect(find.bySemanticsLabel('Level 4, 3 Mut-Sterne'), findsOneWidget);
      expect(find.bySemanticsLabel('Level 1, 4 Mut-Sterne'), findsOneWidget);
      expect(find.bySemanticsLabel('Level 2, 6 Mut-Sterne'), findsOneWidget);
      semantik.dispose();
    });

    test('Raster 4 × 2, Block 19 × 9, Sterne 4 × 4 mit 1 px Abstand', () {
      expect(mutBuchBlockB, 19);
      expect(mutBuchBlockH, 9);
      expect(mutBuchSternPlaetze(), [
        (0, 0),
        (5, 0),
        (10, 0),
        (15, 0),
        (0, 5),
        (5, 5),
        (10, 5),
        (15, 5),
      ]);
    });
  });
}
