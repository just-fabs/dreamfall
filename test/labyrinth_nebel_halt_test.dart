import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:dreamfall/core/laternen_stand.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/components.dart';
import 'package:dreamfall/game/laternen.dart';
import 'package:dreamfall/game/nebel_form.dart';
import 'package:dreamfall/game/nebel_stau.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/laterne_sprite.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/laternen.dart';

/// Der Halt an einer Laterne im Bild (UX-Spec 11.3, Design-Spec 1.6): Stau,
/// eingedrückte Kante und Lichtglocke, gezeichnet ohne Spiel darum herum.

const _breite = 169, _hoehe = 190;

final _umriss = hex(nebelUmrissHex);
final _licht = hex('#fff6c2');
final _goldRand = hex('#d99a2b');

class _Bild {
  _Bild(this.daten, this.x0, this.y0);
  final ByteData daten;
  final int x0, y0;

  /// Farbe eines Welt-Pixels, `null` wo nichts gezeichnet ist.
  Color? farbe(int x, int y) {
    final v = daten.getUint32(((y - y0) * _breite + x - x0) * 4);
    return v & 0xFF == 0 ? null : Color(((v & 0xFF) << 24) | (v >> 8));
  }

  /// Oberster Umriss-Pixel in Spalte [x] zwischen [von] und [bis].
  int? umriss(int x, int von, int bis) {
    for (var y = von; y <= bis; y++) {
      if (farbe(x, y) == _umriss) return y;
    }
    return null;
  }
}

/// Eine Laterne, ihr Nebel und die vier Zeichner dazu.
class _Buehne {
  _Buehne({bool ruhig = false, int level = 2})
    : s = LevelSession(planMitLaternen(level, 1))
        ..started = true
        ..animationenAus = ruhig {
    animationenAusOverride = ruhig;
    l = s.laternen.first;
    layout = WorldLayout(s.plan.maze);
    final k = l.laterne.kreuzung;
    mitte = layout.cellCenter(k.x.toDouble(), k.y.toDouble());
    fog = FogComponent(
      s,
      layout,
      () => Rect.fromLTWH(mitte.dx - 82, mitte.dy - 90, 164, 180),
    );
    stau = NebelStauComponent(fog);
    LichtglockeComponent licht({bool flaeche = false}) => LichtglockeComponent(
      s,
      layout,
      DreamWorld.wolkenwiese,
      () => fog.form,
      flaeche: flaeche,
    );
    flaeche = licht(flaeche: true);
    glocke = licht();
  }

  final LevelSession s;
  late final LaternenStand l;
  late final WorldLayout layout;
  late final Offset mitte;
  late final FogComponent fog;
  late final NebelStauComponent stau;
  late final LichtglockeComponent flaeche, glocke;

  int get cx => mitte.dx.round();

  /// Haltelinie: 24 px unter der Kreuzungsmitte (E4).
  int get linie => mitte.dy.round() + 24;

  void schritt([double dt = 0.016]) {
    s.update(dt);
    fog.update(dt);
  }

  /// Zündet an und spielt bis zum ersten Bild des Halts.
  void bisHalt() {
    zuendeAn(s, l);
    nebelAuf(s, l.laterne.kreuzung.y - 0.64);
    while (!l.haeltNebel) {
      schritt();
    }
  }

  void bis(bool Function() fertig, [double dt = 0.016]) {
    for (var i = 0; !fertig(); i++) {
      expect(i, lessThan(5000), reason: 'kommt nicht zum Ende');
      schritt(dt);
    }
  }

  Future<_Bild> bild({
    bool mitNebel = true,
    bool mitStau = true,
    bool mitGlocke = true,
  }) async {
    final x0 = cx - 84, y0 = mitte.dy.round() - 95;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..translate(-x0.toDouble(), -y0.toDouble());
    if (mitStau) stau.render(c);
    if (mitGlocke) flaeche.render(c);
    if (mitNebel) fog.render(c);
    if (mitGlocke) glocke.render(c);
    final img = await rec.endRecording().toImage(_breite, _hoehe);
    return _Bild((await img.toByteData())!, x0, y0);
  }

  int phase(int x, int y) {
    final x01 = (x / layout.width).clamp(0.0, 1.0).toDouble();
    return animationenAus
        ? nebelPhaseStatisch(x01)
        : nebelPhaseAn(fog.zyklusT, x01, x, y);
  }

  /// Spalten ohne Grummel, der alles überdeckt.
  Iterable<int> spalten(_Bild b) sync* {
    for (var x = cx - 80; x <= cx + 80; x++) {
      if ((x - _grummelX).abs() > 24) yield x;
    }
  }

  // Die Figur steht am Ausgang, Grummel läuft 30 px daneben ein.
  int get _grummelX {
    final px = layout.cellCenter(s.mover.x, s.mover.y).dx;
    return (px + (px < layout.width / 2 ? 30 : -30)).round();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => animationenAusOverride = null);

  test('LA-32: Versatz der Kante nach der Tabelle in Design-Spec 1.6', () {
    expect([0, 8, 16, 20, 23, 24].map(nebelVersatz), [3, 3, 2, 2, 1, 0]);
    expect([25, 26, 27, 28, 29, 30, 31, 32].map(nebelVersatz), [
      -2,
      -3,
      -4,
      -6,
      -7,
      -7,
      -8,
      -8,
    ]);
    expect([34, 35, 40, 45, 50, 200].map(nebelVersatz), [
      -8,
      -7,
      -6,
      -5,
      -4,
      -4,
    ]);
    for (var u = 0; u < 200; u++) {
      expect(nebelVersatz(-u), nebelVersatz(u));
      expect(nebelVersatz(u), inInclusiveRange(-8, 3));
    }
  });

  test('LA-32: im Halt steht die Kante still in dieser Form, die Kreuzung und '
      'die Laterne bleiben frei', () async {
    final b = _Buehne()..bisHalt();
    b.bis(() => b.l.haltMs >= 200);
    final ort = laternenOrt(b.layout, b.l.laterne);
    var n = 0;
    while (b.l.zustand == LaternenZustand.haelt) {
      final bild = await b.bild(mitGlocke: false);
      for (final x in b.spalten(bild)) {
        final soll = b.linie + nebelVersatz(x - b.cx) - 1;
        // Fetzen steigen hinter der Kante auf, sie decken den Umriss nie zu.
        expect(
          bild.umriss(x, soll - 2, soll + 14),
          soll,
          reason: 'Spalte ${x - b.cx}, ${b.l.haltMs} ms',
        );
      }
      // Bis zur Kreuzungskachel bleiben 7 px frei.
      expect(b.fog.form!.kante(b.cx + 32) - 1, b.mitte.dy.round() + 8 + 7);
      expect(ort.dy + 14, lessThan(b.linie - nebelStauHoehe - 1));
      n++;
      b.bis(() => false == b.l.haeltNebel || n * 400 + 200 <= b.l.haltMs);
    }
    expect(n, greaterThan(3));
  });

  test('LA-32: die Lichtglocke reicht vom Glas bis auf die Kante, 49 px breit, '
      'mit heller Linie auf dem Umriss', () async {
    final b = _Buehne()..bisHalt();
    b.bis(() => b.l.haltMs >= 300);
    final bild = await b.bild(mitStau: false, mitNebel: false);
    final ort = laternenOrt(b.layout, b.l.laterne);
    final lx = ort.dx.round();
    // Der Rand läuft bis zur Haltelinie, 2 px darüber fehlt ihm links 1 px.
    for (var u = -23; u <= 23; u++) {
      final kante = b.linie + nebelVersatz(u);
      expect(bild.farbe(b.cx + u, kante - 2), _licht, reason: 'Fuß bei $u');
      expect(bild.farbe(b.cx + u, kante - 3), _licht, reason: 'Fuß bei $u');
      expect(bild.farbe(b.cx + u, kante - 1), isNull, reason: 'Umriss frei');
    }
    expect(bild.farbe(b.cx - 25, b.linie - 2), isNull);
    expect(bild.farbe(b.cx + 25, b.linie - 2), isNull);
    // Jede Zeile zwischen Laterne und Fuß hat Rand und Fläche.
    var links = lx, flaeche = 0;
    for (var y = ort.dy.round() + 15; y < b.linie - 4; y++) {
      final xs = [
        for (var x = b.cx - 30; x <= b.cx + 30; x++)
          if (bild.farbe(x, y) != null) x,
      ];
      expect(xs.first, lessThanOrEqualTo(links), reason: 'wird weiter');
      links = xs.first;
      for (final x in [xs.first, xs.last]) {
        expect(bild.farbe(x, y), y.isOdd ? _goldRand : _licht);
      }
      flaeche += xs.length - 2;
    }
    expect(flaeche, greaterThan(200));
    // Die Laterne liegt darüber, samt Dach.
    expect(bild.farbe(lx + 3, ort.dy.round() + 6), hex('#ffffff'));
    expect(bild.farbe(lx + 3, ort.dy.round() + 2), hex('#74492a'));
  });

  test('LA-32: Kante und Glocke kommen in 200 ms, ohne Sprung', () async {
    final b = _Buehne()..bisHalt();
    final xs = [for (var x = b.cx - 80; x <= b.cx + 80; x++) x];
    List<int> kante() => [for (final x in xs) b.fog.form!.kante(x)];
    final ziel = [for (final x in xs) b.linie + nebelVersatz(x - b.cx)];
    var vor = kante();
    final start = vor;
    expect(vor, isNot(ziel));
    var stufen = 0;
    while (b.l.haltMs < 200) {
      final a = LaternenAnsicht.von(b.l, ruhig: false);
      expect(a.glocke, b.l.haltMs < 100 ? 1 : 2);
      final bild = await b.bild(mitStau: false, mitNebel: false);
      final flaeche = [
        for (var x = b.cx - 8; x <= b.cx + 8; x++)
          if (bild.farbe(x, b.linie - 10) == hex('#ffd25e')) x,
      ];
      expect(flaeche.isEmpty, a.glocke == 1, reason: '${b.l.haltMs} ms');
      b.schritt();
      final neu = kante();
      for (var i = 0; i < xs.length; i++) {
        // Bis 13 px in 200 ms, also höchstens 2 px je Bild.
        expect((neu[i] - vor[i]).abs(), lessThanOrEqualTo(2));
        expect(
          (ziel[i] - neu[i]).abs(),
          lessThanOrEqualTo((ziel[i] - vor[i]).abs()),
        );
      }
      if ('$neu' != '$vor') stufen++;
      vor = neu;
    }
    expect(vor, ziel);
    expect(stufen, greaterThan(5), reason: 'Zwischenschritte');
    expect(start.reduce(max) - b.linie, lessThanOrEqualTo(5));
  });

  test('LA-32: in den letzten 300 ms sind Lichtkreis und Glocke weg, der '
      'Nebel steht noch und geht ohne Sprung in die Welle', () async {
    final b = _Buehne()..bisHalt();
    b.bis(() => b.l.haltRest <= 0.6);
    expect(LaternenAnsicht.von(b.l, ruhig: false).glocke, 1);
    b.bis(() => b.l.haltRest <= 0.3);
    final stand = b.s.fog.elapsed;
    final xs = [for (var x = b.cx - 80; x <= b.cx + 80; x++) x];
    List<int> kante() => [for (final x in xs) b.fog.form!.kante(x)];
    var vor = kante();
    while (true) {
      final a = LaternenAnsicht.von(b.l, ruhig: false);
      expect((a.licht, a.glocke, a.bild), (0, 0, LaternenBild.glut));
      expect(b.s.fog.elapsed, stand);
      final bild = await b.bild(mitStau: false, mitNebel: false);
      for (var y = b.linie - 40; y < b.linie + 5; y++) {
        expect(bild.farbe(b.cx, y), isNull);
      }
      b.schritt();
      if (!b.l.haeltNebel) break;
      final neu = kante();
      for (var i = 0; i < xs.length; i++) {
        expect((neu[i] - vor[i]).abs(), lessThanOrEqualTo(3));
      }
      vor = neu;
    }
    expect(b.l.zustand, LaternenZustand.glimmt);
    expect(b.fog.form, isNull);
    // Das erste Bild danach schließt an die Welle an.
    final danach = await b.bild();
    for (final x in b.spalten(danach)) {
      final y = danach.umriss(x, b.linie - 10, b.linie + 10)!;
      expect((y + 1 - vor[x - xs.first]).abs(), lessThanOrEqualTo(2));
    }
  });

  test('LA-33: „Animationen entfernen“: Kante und Glocke sofort ganz, bis zum '
      'Ende gleich, danach sofort weg', () async {
    final b = _Buehne(ruhig: true)..bisHalt();
    final ziel = [for (var u = -80; u <= 80; u++) b.linie + nebelVersatz(u)];
    final bilder = <String>{};
    while (b.l.haeltNebel) {
      final a = LaternenAnsicht.von(b.l, ruhig: true);
      expect(
        (a.bild, a.licht, a.glocke, a.kante),
        (LaternenBild.an1, 2, 2, 1.0),
      );
      expect((a.funkeHub, a.funkeDocht), (null, false));
      expect([
        for (var u = -80; u <= 80; u++) b.fog.form!.kante(b.cx + u),
      ], ziel);
      final bild = await b.bild(mitStau: false, mitNebel: false);
      bilder.add('${bild.daten.buffer.asUint8List()}');
      b.schritt(0.05);
    }
    expect(bilder, hasLength(1), reason: 'nichts bewegt sich');
    final a = LaternenAnsicht.von(b.l, ruhig: true);
    expect((a.bild, a.licht, a.glocke), (LaternenBild.glut, 0, 0));
    expect(b.fog.form, isNull);
  });

  for (final ruhig in [false, true]) {
    test('LA-34: Stau über, Nebel unter der Haltelinie, ohne Naht'
        '${ruhig ? ' (ruhig)' : ''}', () async {
      final b = _Buehne(ruhig: ruhig)..bisHalt();
      for (var i = 0; i < 12; i++) {
        b.bis(() => b.l.haltMs >= 250 + i * 130, 0.013);
        final oben = await b.bild(mitNebel: false, mitGlocke: false);
        final unten = await b.bild(mitStau: false, mitGlocke: false);
        final ganz = await b.bild(mitGlocke: false);
        final wirbel = {
          for (final (dx, dy) in nebelStauWirbel)
            for (final (x, y) in [(0, 0), (1, 0), (0, 1), (1, 1)])
              (b.cx + dx + x, b.linie + dy + y):
                  nebelPhasen[b.phase(b.cx + dx, b.linie + dy)].wirbel,
        };
        for (var x = b.cx - 80; x <= b.cx + 80; x++) {
          for (var y = b.linie; y < b.linie + 60; y++) {
            expect(oben.farbe(x, y), isNull, reason: 'Stau nur darüber');
          }
        }
        for (final x in b.spalten(ganz)) {
          final top = b.linie + nebelVersatz(x - b.cx);
          for (var y = b.linie - 40; y < b.linie; y++) {
            expect(unten.farbe(x, y), isNull, reason: 'Nebel nur darunter');
          }
          final flanke =
              b.linie +
              max(nebelVersatz(x - b.cx - 1), nebelVersatz(x - b.cx + 1)) -
              2;
          // Bis 6 px unter die Linie, darunter liegen Wirbel und Funkel.
          for (var y = top - 1; y <= b.linie + 6; y++) {
            final p = nebelPhasen[b.phase(x, y)];
            expect(
              ganz.farbe(x, y),
              wirbel[(x, y)] ??
                  (y == top - 1 || y <= flanke
                      ? _umriss
                      : y < top + 2
                      ? p.kante
                      : p.fuellung),
              reason: 'Spalte ${x - b.cx}, Zeile ${y - b.linie}',
            );
          }
        }
      }
    });
  }

  test('LA-34: „eingeholt“ zählt mit der Haltelinie, nicht mit dem Stau', () {
    // Die Figurmitte liegt 19 px unter der Kreuzung, 5 px über der Linie:
    // ihre Füße stehen im Stau (bis 8 px höher).
    double eingeholtNach({required bool zeichnen}) {
      final b = _Buehne()..bisHalt();
      final k = b.l.laterne.kreuzung;
      b.s.mover
        ..cell = k
        ..moving = null;
      final y = k.y - 19 / 32;
      expect(b.layout.cellCenter(0, y).dy + 5, b.linie);
      expect(b.fog.form!.linie + nebelVersatz(32), lessThan(b.linie - 5));
      var t = 0.0;
      while (!b.s.fog.covers(y)) {
        b.s.fog.update(0.016);
        t += 0.016;
        if (zeichnen) {
          b.fog.update(0.016);
          final c = Canvas(ui.PictureRecorder());
          b.stau.render(c);
          b.flaeche.render(c);
          b.fog.render(c);
          b.glocke.render(c);
        }
      }
      expect(b.l.zustand, LaternenZustand.glimmt, reason: 'erst nach dem Halt');
      return t;
    }

    expect(eingeholtNach(zeichnen: true), eingeholtNach(zeichnen: false));
  });

  for (final ruhig in [false, true]) {
    test('Ohne Halt bleibt die Kante wie vorher, auch neben einer brennenden '
        'Laterne${ruhig ? ' (ruhig)' : ''}', () async {
      final b = _Buehne(ruhig: ruhig);
      zuendeAn(b.s, b.l);
      nebelAuf(b.s, b.l.laterne.kreuzung.y - 1.2);
      var wellenT = 0.0;
      final kanten = {for (final p in nebelPhasen) p.kante};
      for (var i = 0; i < 40; i++) {
        b.schritt(0.07);
        wellenT += 0.07;
        expect(b.l.zustand, LaternenZustand.brennt);
        final linie = b.fog.fogTop.round();
        final bild = await b.bild(mitStau: false, mitGlocke: false);
        final alles = await b.bild();
        var verdeckt = 0;
        for (final x in b.spalten(bild)) {
          final top =
              linie +
              (sin((x + wellenT * 7) / 9) * 3.5 +
                      sin((x - wellenT * 4) / 5) * 1.5)
                  .round();
          // Ein aufsteigender Fetzen darf über der Kante liegen.
          final rand = bild.farbe(x, top - 1);
          if (kanten.contains(rand)) {
            verdeckt++;
            continue;
          }
          expect(rand, _umriss);
          for (var y = top; y < top + 2; y++) {
            expect(bild.farbe(x, y), nebelPhasen[b.phase(x, y)].kante);
          }
          expect(
            bild.farbe(x, top + 2),
            nebelPhasen[b.phase(x, top + 2)].fuellung,
          );
        }
        expect(verdeckt, lessThanOrEqualTo(6 * 3));
        expect(
          alles.daten.buffer.asUint8List(),
          bild.daten.buffer.asUint8List(),
          reason: 'Stau und Glocke zeichnen nichts',
        );
      }
    });
  }

  test(
    'Die Kante der Delle bleibt geschlossen, auch wenn das Kind so steht, '
    'dass Grummel sonst davor säße',
    () async {
      final b = _Buehne()..bisHalt();
      // Grummel 30 px neben dem Kind, das in der Spalte der Kreuzung steht.
      b.s.mover.cell = Cell(b.l.laterne.kreuzung.x, b.l.laterne.kreuzung.y + 2);
      for (var i = 0; i < 200; i++) {
        b.fog.update(0.05);
      }
      b.bis(() => b.l.haltMs > 250);
      expect((b._grummelX - b.cx).abs(), 30);
      final bild = await b.bild(mitGlocke: false);
      for (var u = -22; u <= 22; u++) {
        final top = b.linie + nebelVersatz(u);
        expect(bild.farbe(b.cx + u, top - 1), _umriss, reason: 'Spalte $u');
        for (var y = top; y < top + 2; y++) {
          final p = nebelPhasen[b.phase(b.cx + u, y)];
          expect(bild.farbe(b.cx + u, y), p.kante, reason: 'Spalte $u');
        }
      }
    },
  );

  test('Das Farbband wird im Halt nicht öfter gerendert als sonst', () async {
    int baender(_Buehne b) {
      final vorher = b.fog.bandRenderCount;
      for (var i = 0; i < 120; i++) {
        b.schritt();
        final c = Canvas(ui.PictureRecorder());
        b.stau.render(c);
        b.flaeche.render(c);
        b.fog.render(c);
        b.glocke.render(c);
      }
      return b.fog.bandRenderCount - vorher;
    }

    final halt = _Buehne()..bisHalt();
    final frei = _Buehne()..bisHalt();
    nebelAuf(frei.s, frei.l.laterne.kreuzung.y - 1.6);
    expect(frei.fog.form, isNull);
    final n = baender(halt);
    expect(halt.l.haeltNebel, isTrue);
    expect(n, lessThan(120), reason: 'nicht in jedem Bild');
    expect(n, baender(frei));

    final ruhig = _Buehne(ruhig: true)..bisHalt();
    expect(baender(ruhig), lessThanOrEqualTo(1));
  });

  test('Aufwand je Bild im Halt gegen ohne Halt', () async {
    const n = bool.fromEnvironment('MESSUNG') ? 3000 : 20;
    Future<(double, double)> messe(_Buehne b) async {
      final uhr = Stopwatch();
      for (var i = 0; i < n; i++) {
        b.fog.update(0.016);
        final c = Canvas(ui.PictureRecorder());
        uhr.start();
        b.stau.render(c);
        b.flaeche.render(c);
        b.fog.render(c);
        b.glocke.render(c);
        uhr.stop();
      }
      // Mit Rastern: das fertige Bild auslesen.
      final ganz = Stopwatch();
      for (var i = 0; i < n ~/ 10; i++) {
        b.fog.update(0.016);
        ganz.start();
        await b.bild();
        ganz.stop();
      }
      return (
        uhr.elapsedMicroseconds / n,
        ganz.elapsedMicroseconds / (n ~/ 10),
      );
    }

    final halt = _Buehne()..bisHalt();
    halt.bis(() => halt.l.haltMs > 300);
    final frei = _Buehne()..bisHalt();
    nebelAuf(frei.s, frei.l.laterne.kreuzung.y - 0.64);
    expect(frei.fog.form, isNull);
    await messe(halt); // warm laufen
    await messe(frei);
    for (final (name, b) in [('ohne Halt', frei), ('im Halt', halt)]) {
      final (zeichnen, ganz) = await messe(b);
      // ignore: avoid_print
      print(
        'MESSUNG $name: zeichnen ${zeichnen.toStringAsFixed(0)} µs, '
        'mit Rastern und Auslesen ${ganz.toStringAsFixed(0)} µs',
      );
    }
  });
}
