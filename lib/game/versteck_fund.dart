// Grummel ist gefunden (UX-Spec 11.4, Design-Spec 1.7 und 1.9): Er kommt vor
// die Wand, hüpft, schrumpft im Licht und sinkt als Wölkchen in den Nebel.
//
// Die Uhr und alle Wirkungen stecken in `VersteckStand` und `LevelSession`.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/core/versteck_stand.dart';
import 'package:dreamfall/game/versteck.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/nebel_farben.dart';
import 'package:dreamfall/pixel/nebel_wolke.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flame/components.dart';

double _sanftRaus(double t) => 1 - (1 - t) * (1 - t);

/// Was von Grummel [ms] nach dem Finden zu sehen ist.
class FundAnsicht {
  const FundAnsicht({
    this.hub = 0,
    this.lacht = false,
    this.schritte = 0,
    this.funkelt = false,
    this.licht = 0,
    this.wolke,
    this.dichte = 16,
  });

  /// [ruhig]: „Animationen entfernen“, ein stilles Bild. [kleiner]: um so
  /// viele px schrumpft sein Radius insgesamt.
  factory FundAnsicht.bei(
    double ms, {
    required int kleiner,
    required bool ruhig,
  }) {
    if (ruhig) return const FundAnsicht(hub: 2);
    if (ms < 200) return FundAnsicht(hub: (2 * _sanftRaus(ms / 200)).round());
    if (ms < VersteckStand.lichtMs) {
      final t = (ms - 200) % 150 / 150;
      return FundAnsicht(hub: 2 + (8 * t * (1 - t)).round(), lacht: true);
    }
    if (ms < VersteckStand.wolkeMs) {
      const dauer = VersteckStand.wolkeMs - VersteckStand.lichtMs;
      final t = (ms - VersteckStand.lichtMs) / dauer;
      return FundAnsicht(
        hub: 2,
        // Bei einem einzigen Schritt wechselt der Radius in der Mitte.
        schritte: (kleiner * _sanftRaus(t) + 0.25).floor(),
        funkelt: true,
        licht: t < 0.5 ? 2 : 1,
      );
    }
    final seit = ms - VersteckStand.wolkeMs;
    return FundAnsicht(
      hub: 2,
      wolke: min(12, seit ~/ 50),
      dichte: seit < 200 ? 16 : (seit < 400 ? 8 : 4),
    );
  }

  /// So viele px steht er höher als beim Lugen.
  final int hub;
  final bool lacht;

  /// Um so viele px ist sein Radius schon kleiner.
  final int schritte;
  final bool funkelt;

  /// Dichte des Lichtstoßes: 0 keiner, 1 halb, 2 voll.
  final int licht;

  /// So viele px ist das Wölkchen gesunken, `null`, solange er Grummel ist.
  final int? wolke;

  /// So viele von 16 Pixeln des Wölkchens sind noch da.
  final int dichte;
}

/// Zeichnet Grummel, solange die Phasen nach dem Finden laufen, vor den
/// Wänden und dem Bett, aber hinter Schäfchen, Begleiter und Figur.
class VersteckFundComponent extends Component {
  VersteckFundComponent(
    this.session,
    this.layout, {
    required this.stufe,
    required this.phaseAn,
    this.begleiter,
    this.items = const {},
  }) : super(priority: 1);

  final LevelSession session;
  final WorldLayout layout;

  /// Im Level sichtbare Entwicklungsstufe 0–8.
  final int stufe;
  final Begleiter? begleiter;
  final Map<ItemSlot, String> items;

  /// Nebelphase an einem Welt-Pixel, für die Farben des Wölkchens.
  final NebelPhase Function(int x, int y) phaseAn;

  @override
  void render(Canvas canvas) {
    final v = session.versteck;
    if (!v.fundLaeuft) return;
    final vorher = groesseImLevel(stufe, session.solved.length);
    final r0 = spriteRadius(vorher);
    final a = FundAnsicht.bei(
      v.fundMs,
      kleiner: r0 - spriteRadius(vorher * fundFaktor),
      ruhig: session.animationenAus,
    );
    final (x, lugt) = versteckOrt(layout, v.platz!, r0);
    final y = lugt - a.hub;
    final g = Px(canvas);
    final wolke = a.wolke;
    if (wolke != null) {
      drawNebelWolke(
        g,
        x - 5,
        y - 4 + wolke,
        // Am festen Ort, sonst wechselte die Farbe beim Sinken hin und her.
        phaseAn(x, y),
        dichte: a.dichte,
      );
      g.flush();
      return;
    }
    if (a.licht > 0) _zeichneLicht(g, x, lugt, a.licht);
    // Beginnt nach dem Blinzeln und endet lange vor dem nächsten.
    final t = 0.2 + (session.animationenAus ? 0 : v.fundMs / 1000);
    final r = r0 - a.schritte;
    drawGrummelStufe(
      g,
      x,
      y,
      r,
      stufe,
      t,
      begleiter: begleiter,
      items: items,
      lachAugen: a.lacht,
      // Nur wer schon im Versteck so geschaut hat, sonst spränge der Blick.
      versteckAugen: r0 == 7 && r == 7,
    );
    if (a.funkelt) {
      for (var k = 0; k < 6; k++) {
        final w = t * 6 + k * 1.047;
        sparkle(
          g,
          (x + cos(w) * (r + 4)).round(),
          (y + sin(w) * (r + 2)).round(),
          k.isEven,
        );
      }
    }
    g.flush();
  }

  /// Kleiner Lichtstoß hinter ihm: Kern 8, Hof 17.
  void _zeichneLicht(Px g, int cx, int cy, int stufe) {
    for (var y = cy - 17; y <= cy + 17; y++) {
      for (var x = cx - 17; x <= cx + 17; x++) {
        final d = (x - cx) * (x - cx) + (y - cy) * (y - cy);
        if (d >= 17 * 17) continue;
        final kern = d < 8 * 8;
        if (2 * bayer[y & 3][x & 3] < (kern ? 9 : 5) * stufe) {
          g.px(x, y, kern ? _gold : _hell);
        }
      }
    }
    g.flush();
  }
}

final _gold = hex('#ffd25e');
final _hell = hex('#fff6c2');
