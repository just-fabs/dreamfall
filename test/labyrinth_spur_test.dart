import 'dart:ui' as ui;

import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/glitzerspur.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:dreamfall/ui/barrierefrei.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stufe 2b, Glitzerspur (UX-Spec 9.2): Körner, Erscheinen, Funkeln, Farben.

const _dt = 1 / 60;

class _Rig {
  _Rig({int level = 5, int seed = 13}) {
    plan = LevelPlan.generate(level: level, seed: seed);
    session = LevelSession(plan);
    layout = WorldLayout(plan.maze);
    spur = GlitzerSpur(session, layout);
  }

  late final LevelPlan plan;
  late final LevelSession session;
  late final WorldLayout layout;
  late final GlitzerSpur spur;

  /// Ein Bild lang laufen.
  void schritt() {
    session.update(_dt);
    spur.update(_dt);
  }

  /// Läuft zu [ziel]; Rätsel sind sofort gelöst. [proFrame] sieht jeden Frame.
  void laufe(Cell ziel, {void Function()? proFrame}) {
    var schutz = 0;
    while (session.mover.cell != ziel && schutz++ < 20000) {
      if (session.activePuzzle != null) session.solvePuzzle();
      if (!session.mover.isMoving) {
        final weg = plan.maze.shortestPath(session.mover.cell, ziel);
        session.steer(Maze.directionTo(weg[0], weg[1]));
      }
      schritt();
      proFrame?.call();
    }
    expect(session.mover.cell, ziel);
  }

  /// Ein paar Frames Stillstand.
  void warte(int frames) {
    for (var i = 0; i < frames; i++) {
      schritt();
    }
  }
}

Set<(int, int)> _punkte(GlitzerSpur s) => {
  for (final k in s.sichtbar) (k.x, k.y),
};

void main() {
  tearDown(() => animationenAusOverride = null);

  group('L2-01: Körner auf der Gangmitte, 4 px Abstand', () {
    test('jede besuchte Strecke trägt ihre Körnerreihe, sonst nichts', () {
      final r = _Rig();
      expect(r.spur.sichtbar, isEmpty, reason: 'unbesucht: nichts');
      r.laufe(r.plan.sternchen.first);
      r.warte(30);
      final erwartet = <(int, int)>{};
      final m = r.session.mover;
      final f = r.layout.cellCenter(m.x, m.y);
      for (final s in r.session.spur) {
        for (final k in r.spur.koerner(s)) {
          // Was weniger als 6 px hinter der stehenden Figur liegt, erscheint
          // erst, wenn sie weiterläuft (L2-03).
          if ((ui.Offset(k.$1 + 1.0, k.$2 + 1.0) - f).distance >= 6) {
            erwartet.add(k);
          }
        }
      }
      expect(erwartet, isNotEmpty);
      expect(_punkte(r.spur), erwartet);
    });

    test('Körner liegen auf der Mittellinie (Pixel 7–8) im Raster 4 px', () {
      final r = _Rig();
      r.laufe(r.plan.sternchen.first);
      for (final s in r.session.spur) {
        final koerner = r.spur.koerner(s);
        final waagrecht = s.a.y == s.b.y;
        for (final k in koerner) {
          final quer = waagrecht ? k.$2 - r.layout.sky : k.$1 - r.layout.side;
          final laengs = waagrecht ? k.$1 - r.layout.side : k.$2 - r.layout.sky;
          expect(quer.round() % 16, 7, reason: 'Mittellinie ($k)');
          expect(laengs.round() % 4, 3, reason: 'Raster 4 px ($k)');
        }
        for (var i = 1; i < koerner.length; i++) {
          final d = waagrecht
              ? koerner[i].$1 - koerner[i - 1].$1
              : koerner[i].$2 - koerner[i - 1].$2;
          expect(d.abs() % 4, 0);
        }
      }
    });

    test('eine freie Strecke hat neun Körner, in der Kachel bei 3, 7, 11, 15', () {
      // Eine Strecke ohne Start/Kristall/Tür an den Enden suchen.
      final r = _Rig();
      final maze = r.plan.maze;
      for (var x = 0; x < maze.width; x++) {
        for (var y = 0; y < maze.height; y++) {
          final a = Cell(x, y), b = Cell(x + 1, y);
          if (x + 1 >= maze.width || !maze.isOpen(a, Direction.right)) continue;
          if (r.session.ohneKoerner.contains(a) ||
              r.session.ohneKoerner.contains(b)) {
            continue;
          }
          final k = r.spur.koerner(Strecke(a, b));
          expect(k.length, 9);
          final (_, ca) = r.layout.cellTile(a);
          final x0 = r.layout.tileX(ca).round();
          expect(
            [for (final p in k) p.$1 - x0],
            [7, 11, 15, 19, 23, 27, 31, 35, 39],
          );
          return;
        }
      }
      fail('keine freie Strecke gefunden');
    });

    test('keine Körner auf Start-, Kristall- und Tür-Kachel (auch kein Pixel)', () {
      for (final (level, seed) in [(5, 13), (9, 4), (13, 7), (2, 2)]) {
        final r = _Rig(level: level, seed: seed);
        final sperr = {
          for (final c in r.session.ohneKoerner) r.layout.cellTile(c),
        };
        // Alle Strecken des Labyrinths prüfen, nicht nur die gelaufenen.
        final maze = r.plan.maze;
        for (var x = 0; x < maze.width; x++) {
          for (var y = 0; y < maze.height; y++) {
            for (final d in [Direction.right, Direction.up]) {
              final a = Cell(x, y), b = maze.neighbor(a, d);
              if (!maze.isOpen(a, d)) continue;
              for (final k in r.spur.koerner(Strecke(a, b))) {
                for (final (px, py) in [
                  (k.$1, k.$2),
                  (k.$1 + 1, k.$2 + 1),
                ]) {
                  final c = ((px - r.layout.side) / 16).floor();
                  final rr = ((py - r.layout.sky) / 16).floor();
                  expect(sperr.contains((rr, c)), isFalse);
                }
              }
            }
          }
        }
      }
    });
  });

  group('L2-03: kein Korn unter der Figur', () {
    test('im Moment des Erscheinens ist die Figurmitte ≥ 6 px entfernt', () {
      for (final (level, seed) in [(5, 13), (9, 4), (13, 7), (16, 3)]) {
        final r = _Rig(level: level, seed: seed);
        var bekannt = <(int, int)>{};
        var neu = 0;
        void pruefe() {
          final jetzt = _punkte(r.spur);
          final m = r.session.mover;
          final f = r.layout.cellCenter(m.x, m.y);
          for (final p in jetzt.difference(bekannt)) {
            neu++;
            final d = (ui.Offset(p.$1 + 1.0, p.$2 + 1.0) - f).distance;
            expect(
              d,
              greaterThanOrEqualTo(6 - 1e-6),
              reason: 'Level $level: Korn $p erscheint bei Abstand $d',
            );
          }
          bekannt = jetzt;
        }

        for (final z in [r.plan.sternchen.first, ...r.plan.crystals]) {
          r.laufe(z, proFrame: pruefe);
          r.warte(20);
          pruefe();
        }
        expect(neu, greaterThan(20));
      }
    });
  });

  group('Erscheinen: frisch, nur Glanz 80 ms', () {
    test('neues Korn zeigt 80 ms nur den Glanz-Pixel', () {
      final r = _Rig();
      r.laufe(r.plan.sternchen.first);
      r.warte(60);
      final alle = r.spur.sichtbar;
      expect(alle.where((k) => k.nurGlanz), isEmpty, reason: 'später: ganz');
      // Von vorn: frisch gesetzte Körner sind 0–80 ms nur Glanz.
      final r2 = _Rig();
      var gesehen = false;
      var frischMs = 0.0;
      SpurKorn? merk;
      r2.laufe(
        r2.plan.sternchen.first,
        proFrame: () {
          for (final k in r2.spur.sichtbar) {
            if (k.nurGlanz && !gesehen) {
              gesehen = true;
              merk = k;
            }
          }
          if (merk != null) {
            final jetzt = r2.spur.sichtbar.firstWhere(
              (k) => k.x == merk!.x && k.y == merk!.y,
            );
            if (jetzt.nurGlanz) frischMs += _dt * 1000;
          }
        },
      );
      expect(gesehen, isTrue);
      expect(frischMs, inInclusiveRange(60, 100));
    });
  });

  group('L2-05: Funkeln', () {
    test('höchstens ein Korn, 150 ms, alle 1500 ms', () {
      final r = _Rig();
      r.laufe(r.plan.sternchen.first);
      r.warte(10);
      var frames = 0, maxGleichzeitig = 0, beginne = 0, vorher = false;
      const n = 60 * 30; // 30 s
      for (var i = 0; i < n; i++) {
        // Nebel bleibt weg: nur Spur-Uhr voranbringen.
        r.spur.update(_dt);
        final anzahl = r.spur.sichtbar.where((k) => k.funkelt).length;
        if (anzahl > maxGleichzeitig) maxGleichzeitig = anzahl;
        if (anzahl > 0) frames++;
        if (anzahl > 0 && !vorher) beginne++;
        vorher = anzahl > 0;
      }
      // Das Level läuft hier nicht, weil nur die Spur-Uhr tickt.
      expect(r.session.status, LevelStatus.playing);
      expect(maxGleichzeitig, 1);
      expect(beginne, inInclusiveRange(19, 21), reason: '30 s / 1,5 s = 20');
      // 150 ms sind 9 Bilder je Funkeln, ± 1 Bild.
      expect(frames / beginne, inInclusiveRange(8, 10));
    });

    test('„Animationen entfernen“: nichts funkelt, Körner sofort ganz', () {
      animationenAusOverride = true;
      final r = _Rig();
      var nurGlanz = false;
      r.laufe(
        r.plan.sternchen.first,
        proFrame: () {
          nurGlanz = nurGlanz || r.spur.sichtbar.any((k) => k.nurGlanz);
        },
      );
      for (var i = 0; i < 60 * 10; i++) {
        r.spur.update(_dt);
        expect(r.spur.sichtbar.where((k) => k.funkelt), isEmpty);
      }
      expect(nurGlanz, isFalse);
      expect(r.spur.sichtbar, isNotEmpty);
    });

    test('Pause: die Spur-Uhr steht, nichts funkelt neu', () {
      final r = _Rig();
      r.laufe(r.plan.sternchen.first);
      r.warte(10);
      r.session.paused = true;
      final z = r.spur.zeit;
      for (var i = 0; i < 600; i++) {
        r.spur.update(_dt);
      }
      expect(r.spur.zeit, z);
    });
  });

  group('L2-06 / L2-07: verweht und Neustart in der Zeichnung', () {
    test('Nebel löscht die Körner einer Strecke gemeinsam', () {
      final r = _Rig();
      r.laufe(r.plan.sternchen.first);
      r.warte(30);
      final vorher = _punkte(r.spur);
      expect(vorher, isNotEmpty);
      // Nebel über die untere Hälfte, Figur bleibt oben (nicht eingeholt).
      final kante = r.session.mover.y - 2;
      r.session.fog.elapsed =
          (kante + 1) * r.plan.timeLimit / r.plan.maze.height;
      r.session.update(_dt);
      r.spur.update(_dt);
      final nachher = _punkte(r.spur);
      final erwartet = <(int, int)>{};
      for (final s in r.session.spur) {
        erwartet.addAll([for (final k in r.spur.koerner(s)) (k.$1, k.$2)]);
      }
      expect(r.session.status, LevelStatus.playing);
      expect(nachher.length, lessThan(vorher.length));
      expect(nachher.difference(erwartet), isEmpty);
    });

  });

  group('L2-08: Kontrast Kern : Boden (WCAG)', () {
    test('1,7 : 1 bis 2,5 : 1 in jeder Welt, beide Bodenfarben', () {
      for (final w in DreamWorld.values) {
        final f = SpurFarben.von(w);
        for (final boden in [f.bodenA, f.bodenB]) {
          final k = wcagKontrast(hex(f.kern), hex(boden));
          expect(k, inInclusiveRange(1.7, 2.5), reason: '${w.label} $boden');
        }
      }
    });

    test('die Tabelle nennt dieselben Bodenfarben wie die Zeichnung', () {
      // Aus world.dart (Wiese, Spielzimmer) und world_tiles.dart (3, 4).
      const soll = {
        DreamWorld.wolkenwiese: ('#82c68b', '#89cb91'),
        DreamWorld.spielzimmer: ('#e9c08a', '#e3b882'),
        DreamWorld.unterwasser: ('#efdcae', '#e8d3a0'),
        DreamWorld.suesswald: ('#f6e7c9', '#f2dfbc'),
      };
      for (final e in soll.entries) {
        final f = SpurFarben.von(e.key);
        expect((f.bodenA, f.bodenB), e.value);
      }
    });

    test('Rechenprobe: Schwarz auf Weiß ist 21 : 1', () {
      expect(
        wcagKontrast(hex('#000000'), hex('#ffffff')),
        closeTo(21, 1e-9),
      );
    });
  });

  group('L2-02 / L2-04: Pixel', () {
    Future<List<int>> pixel(
      void Function(ui.Canvas) zeichne,
      int w,
      int h,
    ) async {
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec)..drawColor(const ui.Color(0x00000000), ui.BlendMode.src);
      zeichne(c);
      final img = await rec.endRecording().toImage(w, h);
      final bytes = (await img.toByteData())!;
      return bytes.buffer.asUint8List().toList();
    }

    int at(List<int> b, int w, int x, int y) {
      final i = (y * w + x) * 4;
      return (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
    }

    int rgba(String h) {
      final c = hex(h);
      return (c.r * 255).round() << 24 |
          (c.g * 255).round() << 16 |
          (c.b * 255).round() << 8 |
          255;
    }

    testWidgets('ein Korn: 1 px Glanz oben links, 3 px Kern, kein Umriss', (
      tester,
    ) async {
      await tester.runAsync(() async {
        for (final w in DreamWorld.values) {
          final f = SpurFarben.von(w);
          final b = await pixel(
            (c) => zeichneSpur(c, [const SpurKorn(4, 4)], hex(f.kern), hex(f.glanz)),
            10,
            10,
          );
          expect(at(b, 10, 4, 4), rgba(f.glanz), reason: w.label);
          expect(at(b, 10, 5, 4), rgba(f.kern));
          expect(at(b, 10, 4, 5), rgba(f.kern));
          expect(at(b, 10, 5, 5), rgba(f.kern));
          // Umriss: nichts außerhalb des 2 × 2-Felds.
          var gefuellt = 0;
          for (var y = 0; y < 10; y++) {
            for (var x = 0; x < 10; x++) {
              if (at(b, 10, x, y) & 0xff != 0) gefuellt++;
            }
          }
          expect(gefuellt, 4, reason: '${w.label}: genau 2 × 2 px');
        }
      });
    });

    testWidgets('L2-04: Kristall mit und ohne Spur hat gleiche Pixel', (
      tester,
    ) async {
      final r = _Rig(level: 5, seed: 13);
      // Laufen bis alle Kristall-Nachbarstrecken in der Spur sind.
      for (final z in r.plan.crystals) {
        r.laufe(z);
      }
      r.warte(30);
      expect(r.spur.sichtbar, isNotEmpty);
      final w = r.layout.width.ceil(), h = r.layout.height.ceil();
      final ebenen = renderStaticLayers(r.layout, r.plan, DreamWorld.forLevel(5), const []);
      final farben = SpurFarben.von(DreamWorld.forLevel(5));

      await tester.runAsync(() async {
        Future<List<int>> bild(bool mitSpur) => pixel((c) {
          c.drawImage(ebenen.boden, ui.Offset.zero, ui.Paint());
          if (mitSpur) {
            zeichneSpur(c, r.spur.sichtbar, hex(farben.kern), hex(farben.glanz));
          }
          c.drawImage(ebenen.oben, ui.Offset.zero, ui.Paint());
          final g = Px(c);
          for (final k in r.plan.crystals) {
            final (rr, cc) = r.layout.cellTile(k);
            g.image(crystalOpen.image, r.layout.tileX(cc), r.layout.tileY(rr) - 1);
          }
          g.flush();
        }, w, h);

        final mit = await bild(true), ohne = await bild(false);
        expect(mit, isNot(ohne), reason: 'die Spur ist im Bild');
        for (final k in r.plan.crystals) {
          final (rr, cc) = r.layout.cellTile(k);
          final x0 = r.layout.tileX(cc).round(), y0 = r.layout.tileY(rr).round() - 1;
          for (var y = y0; y < y0 + 17; y++) {
            for (var x = x0; x < x0 + 16; x++) {
              expect(
                at(mit, w, x, y),
                at(ohne, w, x, y),
                reason: 'Kristall $k, Pixel ($x, $y)',
              );
            }
          }
        }
      });
    });
  });

  group('Umkehr mitten auf einer Strecke (Zusatzpunkt 6)', () {
    test('gesehene Körner bleiben liegen, ungesehene kommen nicht dazu', () {
      for (final (level, seed) in [(5, 13), (9, 4), (13, 7)]) {
        final r = _Rig(level: level, seed: seed);
        final start = r.plan.maze.start;
        final dir = Direction.values.firstWhere(
          (d) => r.plan.maze.isOpen(start, d),
        );
        final strecke = Strecke(start, r.plan.maze.neighbor(start, dir));
        r.session.steer(dir);
        // 20 px in die Strecke (eine Zelle = 32 px).
        var schutz = 0;
        while (r.session.mover.progress * 32 < 20 && schutz++ < 1000) {
          r.schritt();
        }
        expect(r.session.mover.moving, dir);
        final umkehr = r.session.mover.progress * 32;
        final alle = r.spur.koerner(strecke);
        double dist(Korn k) {
          final (ra, ca) = r.layout.cellTile(start);
          final ax = r.layout.tileX(ca).round() + 7;
          final ay = r.layout.tileY(ra).round() + 7;
          return ((k.$1 - ax).abs() + (k.$2 - ay).abs()).toDouble();
        }

        final gesehen = {
          for (final k in alle)
            if (dist(k) <= umkehr - 6) (k.$1, k.$2),
        };
        final nie = {
          for (final k in alle)
            if (dist(k) > umkehr) (k.$1, k.$2),
        };
        expect(gesehen, isNotEmpty, reason: 'Level $level: Testlage');
        expect(nie, isNotEmpty, reason: 'Level $level: Testlage');
        expect(_punkte(r.spur), containsAll(gesehen));

        // Umkehren und zurück zur Startzelle.
        r.session.steer(dir.opposite);
        schutz = 0;
        while (r.session.mover.cell != start && schutz++ < 1000) {
          r.schritt();
          expect(_punkte(r.spur), containsAll(gesehen), reason: 'nie weg');
        }
        expect(r.session.spur, contains(strecke));
        r.warte(30);
        expect(_punkte(r.spur), containsAll(gesehen));
        for (final p in nie) {
          expect(_punkte(r.spur), isNot(contains(p)), reason: 'ungesehen $p');
        }
      }
    });
  });
}
