import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/versteck_augen.dart';

/// Schalter von `drawGrummelStufe` für das Versteck (Design-Spec 1.7).

const _breite = 96, _mitte = 48;

Future<Uint8List> _bild(void Function(Px g) zeichne) async {
  final rec = ui.PictureRecorder();
  final g = Px(Canvas(rec));
  zeichne(g);
  g.flush();
  final img = await rec.endRecording().toImage(_breite, _breite);
  final daten = await img.toByteData();
  img.dispose();
  return daten!.buffer.asUint8List();
}

/// FNV-1a, 32 Bit.
int _summe(int h, Uint8List daten) {
  var x = h;
  for (final b in daten) {
    x = ((x ^ b) * 16777619) & 0xFFFFFFFF;
  }
  return x;
}

/// Prüfsummen je Stufe 0–8, aufgenommen vor den neuen Schaltern.
const _vorher = <int>[
  2003763049, 1132507959, 1688193391, 420008924, 928305286, //
  3533140167, 1016208011, 42111177, 2651783180,
];

void main() {
  test('Ohne neue Schalter ist Grummel Pixel für Pixel wie vorher', () async {
    final jetzt = <int>[];
    for (var stufe = 0; stufe <= 8; stufe++) {
      var h = 2166136261;
      for (final r in [4, 6, 7, 8, 9, 10, 14, 20, 28]) {
        for (final (t, schlaeft, nebel) in [
          (0.05, false, null),
          (0.5, false, null),
          (1.7, false, hex('#e8a0b0')),
          (2.9, true, hex('#e8a0b0')),
        ]) {
          h = _summe(
            h,
            await _bild(
              (g) => drawGrummelStufe(
                g,
                _mitte,
                _mitte,
                r,
                stufe,
                t,
                sleeping: schlaeft,
                nebel: nebel == null ? null : (_, _) => nebel,
              ),
            ),
          );
        }
      }
      jetzt.add(h);
    }
    expect(jetzt, _vorher);
  });

  group('Augen im Versteck', () {
    Future<Uint8List> bild(
      int r,
      int stufe, {
      bool versteckAugen = true,
      bool lachAugen = false,
      bool schlaeft = false,
      bool lugt = false,
      double t = 0.5,
    }) => _bild(
      (g) => drawGrummelStufe(
        g,
        _mitte,
        _mitte,
        r,
        stufe,
        t,
        sleeping: schlaeft,
        ohneSaum: lugt,
        ohrenHoch: lugt,
        lachAugen: lachAugen,
        versteckAugen: versteckAugen,
      ),
    );

    test('N1-1: Radius 7, beide Augen nach dem Raster der Design-Spec 1.7, '
        'der Glanzpunkt nicht gespiegelt', () async {
      for (var stufe = 1; stufe <= 7; stufe++) {
        for (final lugt in [false, true]) {
          for (final (raster, neu) in [
            (augenNeu, true),
            (augenBisher, false),
          ]) {
            final d = await bild(7, stufe, versteckAugen: neu, lugt: lugt);
            pruefeAugen(
              (x, y) {
                final i = ((_mitte + y) * _breite + _mitte + x) * 4;
                return Color.fromARGB(d[i + 3], d[i], d[i + 1], d[i + 2]);
              },
              raster,
              stufe: stufe,
              wo: 'neu $neu, lugt $lugt,',
            );
          }
        }
      }
    });

    test('N1-1: Außerhalb der Augen ändert der Schalter keinen '
        'Pixel', () async {
      for (var stufe = 0; stufe <= 8; stufe++) {
        final neu = await bild(7, stufe);
        final alt = await bild(7, stufe, versteckAugen: false);
        for (var i = 0; i < neu.length; i++) {
          final x = (i ~/ 4) % _breite - _mitte, y = i ~/ 4 ~/ _breite - _mitte;
          // Der Rand der bisherigen Augen reicht bis Spalte 7 und Zeile 1.
          if (x.abs() <= 7 && y >= -4 && y <= 1) continue;
          expect(neu[i], alt[i], reason: 'Stufe $stufe, $x $y');
        }
      }
    });

    test('N1-2: Jeder andere Radius bleibt auch mit Schalter gleich', () async {
      for (var stufe = 0; stufe <= 8; stufe++) {
        for (final r in [4, 5, 6, 8, 9, 10, 14, 20]) {
          expect(
            await bild(r, stufe),
            await bild(r, stufe, versteckAugen: false),
            reason: 'Radius $r, Stufe $stufe',
          );
        }
      }
    });

    test('Blinzeln, Schlafen und Lach-Augen gehen vor', () async {
      for (var stufe = 0; stufe <= 8; stufe++) {
        for (final (t, schlaeft, lacht) in [
          (0.05, false, false),
          (0.5, true, false),
          (0.5, false, true),
        ]) {
          Future<Uint8List> mit(bool neu) => bild(
            7,
            stufe,
            t: t,
            schlaeft: schlaeft,
            lachAugen: lacht,
            versteckAugen: neu,
          );
          expect(await mit(true), await mit(false), reason: '$stufe $t $lacht');
        }
      }
    });
  });

  group('Neue Schalter', () {
    const r = 9;
    Future<Color? Function(int x, int y)> grummel({
      bool ohneSaum = false,
      bool ohrenHoch = false,
      bool lachAugen = false,
      double t = 0.5,
    }) async {
      final d = await _bild(
        (g) => drawGrummelStufe(
          g,
          _mitte,
          _mitte,
          r,
          1,
          t,
          ohneSaum: ohneSaum,
          ohrenHoch: ohrenHoch,
          lachAugen: lachAugen,
        ),
      );
      return (int x, int y) {
        final i = ((_mitte + y) * _breite + _mitte + x) * 4;
        return d[i + 3] == 0
            ? null
            : Color.fromARGB(255, d[i], d[i + 1], d[i + 2]);
      };
    }

    test('ohne Saum: Der Körper endet in jeder Spalte bei Mitte + r, oben '
        'bleibt alles gleich', () async {
      final mit = await grummel(), ohne = await grummel(ohneSaum: true);
      for (var x = -r; x <= r; x++) {
        expect(ohne(x, r), isNotNull);
        expect(ohne(x, r + 1), isNull);
        for (var y = -r - 3; y <= 2; y++) {
          expect(ohne(x, y), mit(x, y), reason: '$x $y');
        }
      }
    });

    test('Ohren 1 px höher, das Gesicht bleibt', () async {
      final normal = await grummel(), hoch = await grummel(ohrenHoch: true);
      int oben(Color? Function(int, int) b) => [
        for (var y = -15; y < 0; y++)
          if (b(-5, y) != null) y,
      ].first;
      expect(oben(hoch), oben(normal) - 1);
      for (var y = -4; y <= r; y++) {
        for (var x = -r; x <= r; x++) {
          expect(hoch(x, y), normal(x, y), reason: '$x $y');
        }
      }
    });

    test('Lach-Augen je Radius Pixel für Pixel nach der Design-Spec 1.7, '
        'gleich in jeder Stufe', () async {
      // Rechtes Auge ab Grummels Mitte, das linke ist gespiegelt.
      const rechts = {
        6: [(2, -2), (1, -1), (3, -1)],
        7: [(2, -2), (3, -2), (1, -1), (4, -1)],
        8: [(2, -3), (3, -3), (4, -3), (1, -2), (5, -2), (1, -1), (5, -1)],
        9: [(3, -3), (4, -3), (5, -3), (2, -2), (6, -2), (2, -1), (6, -1)],
      };
      final umriss = hex('#2b2420');
      for (final MapEntry(key: r, value: auge) in rechts.entries) {
        for (var stufe = 0; stufe <= 7; stufe++) {
          final d = await _bild(
            (g) => drawGrummelStufe(
              g,
              _mitte,
              _mitte,
              r,
              stufe,
              0.5,
              lachAugen: true,
            ),
          );
          final soll = {
            for (final (x, y) in auge) ...[(x, y), (-x, y)],
          };
          // Innen, ohne den Umriss des Körpers und was er trägt.
          for (var y = -3; y <= 0; y++) {
            for (var x = -r + 2; x <= r - 2; x++) {
              final i = ((_mitte + y) * _breite + _mitte + x) * 4;
              final f = Color.fromARGB(d[i + 3], d[i], d[i + 1], d[i + 2]);
              expect(
                f == umriss,
                soll.contains((x, y)),
                reason: 'Radius $r, Stufe $stufe, $x $y',
              );
            }
          }
        }
      }
    });

    test('Lach-Augen: Bögen statt Kulleraugen, kein Weiß', () async {
      final lacht = await grummel(lachAugen: true);
      final umriss = hex('#2b2420');
      // Augen bei ± 4, halbe Breite 2.
      for (final ex in [-4, 4]) {
        expect(lacht(ex, -3), umriss);
        expect(lacht(ex - 2, -1), umriss);
        expect(lacht(ex + 2, -1), umriss);
      }
      for (var y = -r; y <= r; y++) {
        for (var x = -r; x <= r; x++) {
          expect(
            lacht(x, y),
            isNot(anyOf(hex('#ffffff'), hex('#fbf7ee'), hex('#ffd25e'))),
          );
        }
      }
    });
  });
}
