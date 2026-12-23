// Grummel im Versteck (UX-Spec 11.4, Design-Spec 1.7 und 1.9).
//
// Wann er dort sitzt und seine Uhr stecken in `VersteckStand`. Hier steht
// nur, welches Bild dazu gehört und wo es liegt.

import 'dart:ui';

import 'package:dreamfall/core/grummel_entwicklung.dart';
import 'package:dreamfall/core/items.dart';
import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/grummel.dart';
import 'package:dreamfall/pixel/grummel_items.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sprites.dart';
import 'package:flame/components.dart';

/// So viele px liegt Grummels Mitte über der Unterkante der Zelle: Der Mund
/// ist frei, darunter noch eine Zeile Körper. Der Bauch ist hinter der Wand.
int versteckHub(int r) {
  final m = GrummelMass(0, 0, r, 0);
  return m.mundY + m.tief + 2;
}

/// Grummels Mitte im Versteck [platz] in Welt-Pixeln. Ein großer Grummel
/// rückt 2 px von der Wand neben ihm weg, damit kein Auge angeschnitten wird.
/// Kommt der Gang von oben, sind beide Seiten zu und er bleibt in der Mitte.
(int, int) versteckOrt(WorldLayout layout, Cell platz, int r) {
  final m = layout.cellCenter(platz.x.toDouble(), platz.y.toDouble());
  final links = !layout.maze.isOpen(platz, Direction.left);
  final rechts = !layout.maze.isOpen(platz, Direction.right);
  final weg = r <= 7 || links == rechts ? 0 : (links ? 2 : -2);
  return (m.dx.round() + weg, m.dy.round() + 8 - versteckHub(r));
}

/// Ansage des Verstecks, `null`, solange dort niemand sitzt. Nach dem Finden
/// bleibt sie bis zum Ende des Durchgangs.
String? versteckAnsage(LevelSession session) => session.versteck.gefunden
    ? 'Grummel gefunden'
    : session.versteck.lugt
    ? 'Da lugt jemand hervor'
    : null;

/// Zeichnet Grummel im Versteck unter den Wänden. Mit [oben] nur das, was
/// über die Zelle hinausragt und vor der oberen Wand liegt: Zipfelmütze,
/// Bommel und was er auf dem Kopf trägt.
class VersteckComponent extends Component {
  VersteckComponent(
    this.session,
    this.layout, {
    required this.stufe,
    this.begleiter,
    this.items = const {},
    this.oben = false,
  }) : super(priority: oben ? 0 : -1);

  final LevelSession session;
  final WorldLayout layout;

  /// Im Level sichtbare Entwicklungsstufe 0–8.
  final int stufe;
  final Begleiter? begleiter;
  final Map<ItemSlot, String> items;
  final bool oben;

  /// Radius im Versteck, wie sonst an der Nebelkante.
  int get radius => spriteRadius(session.grummelGroesse(stufe));

  @override
  void render(Canvas canvas) {
    final v = session.versteck, platz = v.platz;
    if (platz == null || !v.lugt) return;
    final r = radius;
    final (x, y) = versteckOrt(layout, platz, r);
    if (!oben) {
      _zeichne(canvas, x, y, r);
      return;
    }
    if (stufe < 6 && !items.containsKey(ItemSlot.kopf)) return;
    final zelle = layout.tileY(layout.cellTile(platz).$1);
    canvas
      ..save()
      // So breit wie die Mütze, die Schleife am Ohr bleibt hinter der Wand.
      ..clipRect(
        Rect.fromLTRB(x - 7.0, zelle - 16, x + 8.0, zelle),
        doAntiAlias: false,
      );
    _zeichne(canvas, x, y, r);
    canvas.restore();
  }

  void _zeichne(Canvas canvas, int x, int y, int r) {
    // Die Schleifen beginnen mit Blinzeln und Ohren. Um 200 ms versetzt sitzt
    // er zu Beginn ruhig da, „Animationen entfernen“ zeigt dieses Bild.
    final t = 0.2 + (session.animationenAus ? 0 : session.versteck.ms / 1000);
    final g = Px(canvas);
    drawGrummelStufe(
      g,
      x,
      y,
      r,
      stufe,
      t,
      begleiter: begleiter,
      items: items,
      ohneSaum: true,
      ohrenHoch: t % 2.4 < 0.2,
      versteckAugen: r == 7,
    );
    g.flush();
  }
}
