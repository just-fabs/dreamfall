import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dreamfall/core/balancing.dart';
import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/level_plan.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/dreamfall_game.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/ui/hud.dart';
import 'package:dreamfall/ui/swipe_controls.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'schaefchen.dart';

/// Hilfen für die Tests von Grummels Versteck (UX-Spec 11.4).

/// Körperfarbe, die im Level nur Grummel hat.
final grummelKoerper = hex('#6b7599');

/// Welche Seiten der Zelle Wand sind.
enum Seite { links, rechts, beide }

Seite seiteVon(LevelPlan p) {
  final v = p.versteck!;
  final l = !p.maze.isOpen(v, Direction.left);
  final r = !p.maze.isOpen(v, Direction.right);
  return l && r ? Seite.beide : (l ? Seite.links : Seite.rechts);
}

/// Pläne von [level] mit Versteck.
Iterable<LevelPlan> plaeneMitVersteck(int level, {int seeds = 60}) sync* {
  for (var seed = 1; seed <= seeds; seed++) {
    final p = LevelPlan.generate(level: level, seed: seed);
    if (p.versteck != null) yield p;
  }
}

/// Wisch von unten ins offene Tor.
void insTor(LevelSession s) =>
    s.steer(richtung(s.plan.maze.torUnten!, s.plan.maze.torOben!));

/// Pixel eines Ausschnitts in Welt-Koordinaten.
class Pixel {
  Pixel(this.flaeche, this.daten);

  final Rect flaeche;
  final ByteData daten;

  static Future<Pixel> von(
    Rect flaeche,
    void Function(Canvas canvas) zeichne,
  ) async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..translate(-flaeche.left, -flaeche.top);
    zeichne(c);
    final img = await rec.endRecording().toImage(
      flaeche.width.round(),
      flaeche.height.round(),
    );
    final d = (await img.toByteData())!;
    img.dispose();
    return Pixel(flaeche, d);
  }

  /// `null`, wo nichts gezeichnet ist.
  Color? farbe(int x, int y) {
    final i =
        (y - flaeche.top.round()) * flaeche.width.round() +
        x -
        flaeche.left.round();
    final v = daten.getUint32(i * 4);
    return v & 0xFF == 0 ? null : Color(((v & 0xFF) << 24) | (v >> 8));
  }

  Iterable<(int, int)> get orte sync* {
    for (var y = flaeche.top.round(); y < flaeche.bottom.round(); y++) {
      for (var x = flaeche.left.round(); x < flaeche.right.round(); x++) {
        yield (x, y);
      }
    }
  }

  Iterable<(int, int)> mit(Color f) =>
      orte.where((o) => farbe(o.$1, o.$2) == f);
}

/// Das Spiel mit HUD und Steuerung, Grummel in der Stufe des Levels.
Future<DreamfallGame> starteSpiel(
  WidgetTester tester, {
  required int level,
  required int seed,
  GlobalKey? key,
  Gruselstufe gruselstufe = Gruselstufe.kuscheltier,
}) async {
  final g = DreamfallGame(
    seed: seed,
    startLevel: level,
    grummelStufe: stufeFuerLevel(level),
    gruselstufe: gruselstufe,
  );
  Widget leer(BuildContext _, DreamfallGame _) => const SizedBox.shrink();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        // Ohne Material zeichnet Flutter Texte gelb unterstrichen.
        builder: (_, child) =>
            Material(type: MaterialType.transparency, child: child),
        home: SwipeControls(
          onSwipe: g.steer,
          child: GameWidget<DreamfallGame>(
            game: g,
            overlayBuilderMap: {
              Overlays.hud: (context, game) => Hud(game: game),
              for (final o in [
                Overlays.puzzle,
                Overlays.atem,
                Overlays.pause,
                Overlays.caught,
                Overlays.ende,
                Overlays.won,
              ])
                o: leer,
            },
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  return g;
}

/// Unterkante der Zelle [c] in Welt-Pixeln.
int unterkante(WorldLayout l, Cell c) => l.tileY(l.cellTile(c).$1).round() + 16;
