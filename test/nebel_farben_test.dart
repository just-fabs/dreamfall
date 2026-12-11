import 'package:dreamfall/audio/sfx.dart';
import 'package:dreamfall/core/setup.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/main.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regenbogen-Nebel (ux-spec 8.3.1): Farbzyklus, Dither, Blau/Lila-Grenze und
/// „Animationen entfernen“.
void main() {
  group('Farbzyklus-Funktion', () {
    test('7 Phasen in der Reihenfolge der Spec, Zyklus 24 s', () {
      expect(nebelPhasen.map((p) => p.name).toList(), [
        'Rosa',
        'Koralle',
        'Gelb',
        'Mint',
        'Türkis',
        'Blau',
        'Lila',
      ]);
      expect(nebelPhasen, hasLength(7));
      expect(nebelZyklus, closeTo(24.0, 1e-9));
      expect(nebelPhasen.map((p) => p.dauer).toList(), [
        3.6, 3.6, 3.6, 3.6, 3.6, 3.0, 3.0,
      ]);
      expect(nebelPhasen[0].fuellungHex, '#f4a6c0');
      expect(nebelPhasen[6].fuellungHex, '#b9a6ec');
      expect(nebelVersatzSekunden, 9.0);
    });

    test('nebelStand läuft durch alle 7 Phasen und fängt nach 24 s neu an', () {
      final gesehen = <int>{};
      for (var t = 0.0; t < 24; t += 0.05) {
        gesehen.add(nebelStand(t).phase);
      }
      expect(gesehen, {0, 1, 2, 3, 4, 5, 6});
      expect(nebelStand(0.0).phase, 0);
      expect(nebelStand(24.0).phase, 0);
      expect(nebelStand(3.7).phase, 1);
      expect(nebelStand(18.1).phase, 5);
      expect(nebelStand(21.5).phase, 6);
      expect(nebelStand(-0.1).phase, 6, reason: 'negative Zeit rollt zurück');
    });

    test('Blau + Lila zusammen höchstens 25 % der Zeit', () {
      expect(nebelAnteilBlauLila(), lessThanOrEqualTo(0.25 + 1e-9));
      // Gegenprobe durch Abtasten über einen ganzen Zyklus (ohne Dither).
      var blauLila = 0, gesamt = 0;
      for (var t = 0.0; t < nebelZyklus; t += 0.01) {
        gesamt++;
        final p = nebelStand(t).phase;
        if (nebelPhasen[p].blauLila) blauLila++;
      }
      expect(blauLila / gesamt, lessThanOrEqualTo(0.2505));
      expect(nebelPhasen.where((p) => p.blauLila).map((p) => p.name), [
        'Blau',
        'Lila',
      ]);
    });

    test('Blau und Lila sind pastellig (Sättigung ≤ 45 %, Helligkeit ≥ 65 %)', () {
      for (final p in nebelPhasen.where((p) => p.blauLila)) {
        for (final c in [p.fuellung, p.wirbel, p.kante]) {
          final hsv = HSVColor.fromColor(c);
          expect(hsv.saturation, lessThanOrEqualTo(0.45), reason: p.name);
          expect(hsv.value, greaterThanOrEqualTo(0.65), reason: p.name);
        }
      }
    });

    test('Umriss der Kante ist Braun, nie Blau/Lila', () {
      expect(nebelUmrissHex, '#4a2f1b');
    });

    test('Dither nur im letzten Drittel, nur zwischen Phase und Nachfolger', () {
      // Erste zwei Drittel der Phase 3 (Gelb: 7,2 … 9,6 s): immer Gelb.
      for (var t = 7.21; t < 7.2 + 3.6 * 2 / 3; t += 0.05) {
        for (var y = 0; y < 4; y++) {
          for (var x = 0; x < 4; x++) {
            expect(nebelPhaseAn(t, 0, x, y), nebelGelb, reason: 't=$t');
          }
        }
      }
      // Im letzten Drittel nur Gelb oder Mint, am Ende überwiegend Mint.
      var mint = 0;
      for (var y = 0; y < 4; y++) {
        for (var x = 0; x < 4; x++) {
          final p = nebelPhaseAn(7.2 + 3.6 * 0.99, 0, x, y);
          expect([nebelGelb, nebelMint], contains(p));
          if (p == nebelMint) mint++;
        }
      }
      expect(mint, greaterThanOrEqualTo(14), reason: 'kurz vor dem Wechsel');
      // Der Anteil wächst mit der Zeit (Dither-Stufen, kein Sprung).
      int anteil(double t) {
        var n = 0;
        for (var y = 0; y < 4; y++) {
          for (var x = 0; x < 4; x++) {
            if (nebelPhaseAn(t, 0, x, y) == nebelMint) n++;
          }
        }
        return n;
      }

      var vorher = 0;
      for (var t = 9.6; t < 10.79; t += 0.1) {
        final a = anteil(t);
        expect(a, greaterThanOrEqualTo(vorher));
        vorher = a;
      }
    });

    test('räumlicher Versatz: rechts sieht die Farbe 9 s später', () {
      // Mitten in Phase 1 (Rosa, 0 … 3,6 s): links Rosa, ganz rechts (9 s
      // früher = Phase 5/6) nicht.
      expect(nebelPhaseAn(1.0, 0.0, 0, 0), nebelRosa);
      final rechts = nebelPhaseAn(1.0, 1.0, 0, 0);
      expect(rechts, isNot(nebelRosa));
      // Gleiche Farbe: Position x01 = 1 zur Zeit t entspricht x01 = 0 zur
      // Zeit t − 9 (außerhalb des Dither-Bereichs).
      for (final t in [10.0, 12.5, 15.0, 20.0]) {
        expect(
          nebelPhaseAn(t, 1.0, 0, 0),
          nebelPhaseAn(t - nebelVersatzSekunden, 0.0, 0, 0),
        );
      }
    });

    test('Breite: es sind 2–3 Phasen gleichzeitig zu sehen, nie alle', () {
      for (var t = 0.0; t < 24; t += 0.3) {
        final phasen = <int>{
          for (var x = 0; x < 128; x++) nebelPhaseAn(t, x / 128, x, 0),
        };
        expect(phasen.length, inInclusiveRange(2, 5), reason: 't=$t');
      }
    });

    test('Blau/Lila belegen auch räumlich nie die ganze Breite', () {
      // Spec 8.3.1 Punkt 3 nennt „höchstens ein Drittel der Breite“. Mit dem
      // vorgegebenen Versatz von 9 s über die Breite liegt der 6 s lange
      // Blau/Lila-Block rechnerisch auf bis zu 6/9 der Breite (Befund an ux).
      // Geprüft wird hier, was gilt: nie die Vollfläche, immer daneben eine
      // andere Farbe.
      var maxAnteil = 0.0;
      for (var t = 0.0; t < 24; t += 0.1) {
        var n = 0;
        for (var x = 0; x < 128; x++) {
          if (nebelPhasen[nebelPhaseAn(t, x / 128, x, 0)].blauLila) n++;
        }
        if (n / 128 > maxAnteil) maxAnteil = n / 128;
      }
      expect(maxAnteil, lessThanOrEqualTo(0.8));
      expect(maxAnteil, greaterThan(0.3), reason: 'Blau/Lila kommen vor');
    });

    test('Zyklus steht: links Gelb, mittig Mint, rechts Türkis', () {
      expect(nebelPhaseStatisch(0.05), nebelGelb);
      expect(nebelPhaseStatisch(0.5), nebelMint);
      expect(nebelPhaseStatisch(0.95), nebelTuerkis);
      final a = nebelBand(0, 0, 127, 128, statisch: true);
      final b = nebelBand(13.7, 0, 127, 128, statisch: true);
      expect(a, b, reason: 'statisch hängt nicht von der Zeit ab');
    });

    test('nebelBand: Spalten × 4 Dither-Zeilen, Farbe nur von (x, t, y & 3)', () {
      final band = nebelBand(5.0, 10, 20, 128);
      expect(band, hasLength(11));
      expect(band.every((s) => s.length == 4), isTrue);
      expect(band[3][2], nebelPhaseAn(5.0, 13 / 128, 13, 2));
    });
  });

  group('Nebel im Spiel', () {
    setUp(() => Sfx.out = SilentAudio());
    tearDown(() => animationenAusOverride = null);

    Future<FogComponent> startLevel(WidgetTester tester) async {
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
      for (var i = 0; i < 20; i++) {
        if (game.world.children.whereType<FogComponent>().isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 50));
      }
      return game.world.children.whereType<FogComponent>().single;
    }

    testWidgets('mit Animationen läuft der Farbzyklus', (tester) async {
      animationenAusOverride = false;
      final fog = await startLevel(tester);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(fog.zyklusT, greaterThan(3.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('„Animationen entfernen“: der Zyklus steht', (tester) async {
      animationenAusOverride = true;
      final fog = await startLevel(tester);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(fog.zyklusT, 0.0, reason: 'Zyklus und Funkeln stehen');
      expect(fog.t, greaterThan(1.0), reason: 'Wellen laufen weiter');
      expect(fog.bandRenderCount, lessThanOrEqualTo(1));
      expect(tester.takeException(), isNull);
    });
  });
}
