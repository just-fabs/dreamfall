// Sternchen im Level (UX-Spec 9.3): liegen, einsammeln in drei Phasen.
//
// Gezählt wird in `LevelSession` (Callback `onSternchenGefunden`). Hier steht
// nur die Darstellung: Zustand der Einsammel-Animation, das liegende
// Sternchen und der Hüpfer (Phase 1). Phase 2 (Flug) und Phase 3 (Ankommen)
// zeichnet das HUD, denn sie liegen auf der HUD-Ebene.

import 'dart:math';
import 'dart:ui';

import 'package:dreamfall/core/level_session.dart';
import 'package:dreamfall/game/world.dart';
import 'package:dreamfall/maze/maze.dart';
import 'package:dreamfall/pixel/px.dart';
import 'package:dreamfall/pixel/sternchen_sprite.dart';
import 'package:dreamfall/ui/barrierefrei.dart' show animationenAus;
import 'package:flame/components.dart';

/// Zeiten der Phasen in ms (9.3).
const sternHuepferMs = 200;
const sternFlugEndeMs = 700;
const sternAnkommenEndeMs = 900;

/// Schatten des Sternchens (Schlagschatten der Welt), 7 × 1 und 5 × 1.
void zeichneSternchen(
  Px g,
  num x,
  num y, {
  required Color schatten,
  int wippen = 0,
  int kreuzPaar = 0,
  bool mitSchatten = true,
}) {
  // (x, y) = obere linke Ecke der Kachel.
  if (mitSchatten) {
    g.rect(x + 5, y + 12, 7, 1, schatten);
    g.rect(x + 6, y + 13, 5, 1, schatten);
  }
  g.image(sternchenSprite.image, x + 4, y - wippen);
  // Zwei gegenüberliegende Funkel-Kreuze, Plätze relativ zur Kachelmitte.
  const plaetze = [(-7, -6), (7, -2), (5, -11), (-6, 1)];
  for (final i in [kreuzPaar * 2, kreuzPaar * 2 + 1]) {
    final (dx, dy) = plaetze[i];
    funkelKreuz(g, x + 8 + dx, y + 8 + dy);
  }
}

/// Ein Stern im Flug (Phase 2): Start auf dem Bildschirm und Zeit seit dem
/// Einsammeln. Das HUD zeichnet ihn.
class SternFlug {
  const SternFlug(this.startX, this.startY, this.ms);

  final double startX;
  final double startY;
  final int ms;

  @override
  bool operator ==(Object other) =>
      other is SternFlug &&
      other.startX == startX &&
      other.startY == startY &&
      other.ms == ms;

  @override
  int get hashCode => Object.hash(startX, startY, ms);
}

/// Eine laufende Einsammel-Animation.
class SternEinsammeln {
  SternEinsammeln(this.zelle);

  final Cell zelle;
  double ms = 0;

  /// Bildschirmort (in Welt-Pixeln der Bildschirmfläche, ohne
  /// Sicherheitsabstand), an dem der Flug beginnt. Der Hüpfer hält ihn
  /// bis zum Ende von Phase 1 nach.
  Offset? start;
}

/// Zustand aller Sternchen-Animationen eines Durchgangs.
class SternchenEffekte {
  /// Läuft gerade (Phase 1 bis 3).
  final List<SternEinsammeln> aktiv = [];

  /// Zahl im HUD-Zähler. Springt in Phase 3 (bei 700 ms) um 1.
  int angezeigt = 0;

  /// Millisekunden seit der letzten Ankunft, solange Phase 3 läuft.
  double? ankunftMs;

  /// Ein Sternchen wurde gefunden. Bei „Animationen entfernen“ verschwindet es
  /// sofort und die Zahl springt direkt.
  void start(Cell c, {required bool ruhig}) {
    if (ruhig) {
      angezeigt++;
      return;
    }
    aktiv.add(SternEinsammeln(c));
  }

  void update(double dtSekunden) {
    final ms = dtSekunden * 1000;
    final a = ankunftMs;
    if (a != null) {
      final n = a + ms;
      ankunftMs = n >= sternAnkommenEndeMs - sternFlugEndeMs ? null : n;
    }
    for (final e in [...aktiv]) {
      final davor = e.ms;
      e.ms += ms;
      if (davor < sternFlugEndeMs && e.ms >= sternFlugEndeMs) {
        angezeigt++;
        ankunftMs = e.ms - sternFlugEndeMs;
      }
      if (e.ms >= sternAnkommenEndeMs) aktiv.remove(e);
    }
  }

  /// Das Level endet (geschafft oder eingeholt): Die Animationen stehen dann
  /// still (9.1). Was noch fliegt, landet sofort im Zähler, sonst bliebe der
  /// Stern am HUD hängen. Der Fund zählt ohnehin (Karte und Profil).
  void beenden() {
    for (final e in aktiv) {
      if (e.ms < sternFlugEndeMs) angezeigt++;
    }
    aktiv.clear();
    ankunftMs = null;
  }

  /// Neustart: nichts davon gilt für den nächsten Durchgang.
  void zuruecksetzen() {
    aktiv.clear();
    angezeigt = 0;
    ankunftMs = null;
  }
}

/// Die liegenden Sternchen (Ebene: Kristalle, Tür, Sternchen).
class SternchenComponent extends Component {
  SternchenComponent(this.session, this.layout, this.world)
    : super(priority: 2);

  final LevelSession session;
  final WorldLayout layout;
  final DreamWorld world;

  /// Eigene Uhr, steht bei Pause, Karte und Minigame still (9.1).
  double t = 0;

  bool get ruht =>
      session.paused ||
      session.activePuzzle != null ||
      session.status != LevelStatus.playing;

  @override
  void update(double dt) {
    if (!ruht) t += dt;
  }

  /// Wippbild (0 oder 1) und Kreuz-Paar (0 oder 1) zur Zeit [t].
  static (int, int) bilder(double t, {required bool ruhig}) {
    if (ruhig) return (0, 0);
    return ((t / 0.6).floor() % 2, (t / 0.3).floor() % 2);
  }

  @override
  void render(Canvas canvas) {
    final g = Px(canvas);
    final (wippen, paar) = bilder(t, ruhig: animationenAus);
    for (final c in session.sichtbareSternchen) {
      final (r, col) = layout.cellTile(c);
      zeichneSternchen(
        g,
        layout.tileX(col),
        layout.tileY(r),
        schatten: world.shadow,
        wippen: wippen,
        kreuzPaar: paar,
      );
    }
    g.flush();
  }
}

/// Phase 1: der Stern hüpft 4 px nach oben, der Schatten verschwindet, 8
/// Funkel-Pixel stieben von 6 auf 10 px Radius. Liegt über der Figur, aber
/// unter dem Nebel.
class SternHuepferComponent extends Component {
  SternHuepferComponent(this.effekte, this.layout, this.bildschirm)
    : super(priority: 5);

  final SternchenEffekte effekte;
  final WorldLayout layout;

  /// Rechnet einen Weltpunkt in den Bildschirm um (für den Flug-Start).
  final Offset Function(Offset welt) bildschirm;

  @override
  void render(Canvas canvas) {
    final g = Px(canvas);
    final hell = hex('#fff6c2'), weiss = hex('#ffffff');
    for (final e in effekte.aktiv) {
      if (e.ms >= sternHuepferMs) continue;
      final (r, c) = layout.cellTile(e.zelle);
      final x = layout.tileX(c), y = layout.tileY(r);
      final u = (e.ms / sternHuepferMs).clamp(0.0, 1.0);
      final hub = (4 * (1 - (1 - u) * (1 - u))).round();
      g.image(sternchenSprite.image, x + 4, y - hub);
      final mx = x + 8, my = y + 4 - hub;
      final radius = 6 + 4 * u;
      for (var k = 0; k < 8; k++) {
        final a = k * pi / 4;
        g.px(
          mx + (cos(a) * radius).round(),
          my + (sin(a) * radius).round(),
          k.isEven ? weiss : hell,
        );
      }
    }
    g.flush();
  }

  @override
  void update(double dt) {
    // Flug-Start laufend nachführen, solange Phase 1 läuft.
    for (final e in effekte.aktiv) {
      if (e.ms >= sternHuepferMs && e.start != null) continue;
      final (r, c) = layout.cellTile(e.zelle);
      final x = layout.tileX(c), y = layout.tileY(r);
      e.start = bildschirm(Offset(x + 4, y - 4));
    }
  }
}
