import 'dart:ui' as ui;

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/glitzerspur.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:flutter_test/flutter_test.dart';

/// RS-02 / LS-01: Die Arbeit der Spur je Bild wächst nicht mit der Zahl der
/// Strecken. Geprüft wird die Menge der Arbeit (Kopien, Zeichenaufrufe), nicht
/// die Zeit.

/// Zählt Zeichenaufrufe, zeichnet nichts.
class _ZaehlLeinwand implements ui.Canvas {
  final aufrufe = <String>[];

  @override
  dynamic noSuchMethod(Invocation i) {
    final name = i.memberName.toString();
    if (name.contains('draw')) aufrufe.add(name);
    return null;
  }
}

Future<List<int>> _pixel(void Function(ui.Canvas) zeichne) async {
  final rec = ui.PictureRecorder();
  zeichne(ui.Canvas(rec));
  final img = await rec.endRecording().toImage(40, 12);
  return (await img.toByteData())!.buffer.asUint8List().toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const kern = ui.Color(0xffb8772a);
  const glanz = ui.Color(0xfffff6c2);

  test('spur, reichweite und gefunden sind Sichten ohne Kopie', () {
    final s = LevelSession(LevelPlan.generate(level: 16, seed: 5));
    expect(identical(s.spur, s.spur), isTrue);
    expect(identical(s.reichweite, s.reichweite), isTrue);
    expect(identical(s.gefunden, s.gefunden), isTrue);
    // Die Sicht folgt der Logik und lässt sich von außen nicht ändern.
    s.steer(
      Direction.values.firstWhere(
        (d) => s.plan.maze.isOpen(s.plan.maze.start, d),
      ),
    );
    for (var i = 0; i < 60; i++) {
      s.update(1 / 60);
    }
    expect(s.spur, isNotEmpty);
    expect(s.reichweite.length, s.spur.length);
    expect(() => s.spur.clear(), throwsUnsupportedError);
    expect(() => s.reichweite.clear(), throwsUnsupportedError);
  });

  test('zeichneSpur: zwei Zeichenaufrufe für über tausend Körner', () {
    final viele = [
      for (var i = 0; i < 1100; i++)
        SpurKorn(
          (i % 50) * 4,
          (i ~/ 50) * 4,
          nurGlanz: i % 7 == 0,
          funkelt: i == 3,
        ),
    ];
    final c = _ZaehlLeinwand();
    zeichneSpur(c, viele, kern, glanz);
    expect(c.aufrufe.length, lessThanOrEqualTo(2));
    expect(c.aufrufe.length, greaterThan(0));
  });

  test('zeichneSpur: Bild wie Korn für Korn mit Rechtecken', () async {
    const koerner = [
      SpurKorn(1, 1),
      SpurKorn(5, 1, nurGlanz: true),
      SpurKorn(9, 1, funkelt: true),
      SpurKorn(13, 5),
    ];
    final neu = await _pixel((c) => zeichneSpur(c, koerner, kern, glanz));
    final alt = await _pixel((c) {
      final g = Px(c);
      for (final k in koerner) {
        if (k.funkelt) {
          g.rect(k.x, k.y, 2, 2, glanz);
        } else if (k.nurGlanz) {
          g.rect(k.x, k.y, 1, 1, glanz);
        } else {
          g.rect(k.x, k.y, 2, 2, kern);
          g.rect(k.x, k.y, 1, 1, glanz);
        }
      }
      g.flush();
    });
    expect(neu, alt);
    expect(neu.any((b) => b != 0), isTrue);
  });
}
