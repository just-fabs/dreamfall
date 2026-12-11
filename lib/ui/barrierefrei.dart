// Barrierefreiheit (ux-spec 2.5/2.7) an einer Stelle: Mindest-Trefferfläche
// und „Animationen entfernen“. Liegt bewusst außerhalb von buehne.dart, weil
// auch HUD und Minigames die Werte brauchen.

import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Test-Schalter: `null` = Systemwert, `true`/`false` erzwingt den Zustand.
/// Tests setzen ihn und räumen ihn im `tearDown` wieder auf.
bool? animationenAusOverride;

/// Wahr, wenn das Gerät „Animationen entfernen“ gesetzt hat (Android:
/// Bedienungshilfen). Dann ruhen Wackeln, Puls, Funkeln und Wolken; alles
/// bleibt per Tippen bedienbar (ux-spec 2.7).
///
/// Die Abfrage geht über den Plattform-Dispatcher, damit sie schon in
/// `initState` verfügbar ist — dort gibt es noch keine MediaQuery.
bool get animationenAus =>
    animationenAusOverride ??
    WidgetsBinding.instance.platformDispatcher.accessibilityFeatures
        .disableAnimations;

/// Kleinste Trefferfläche in Bühnen-Pixeln (ux-spec 2.5: 48 dp).
/// Bei [s] = 2,67 sind das 18, bei [s] = 2 (kleines Handy) 24 Bühnen-Pixel.
double mindestTreffer(double s) => (48 / s).ceilToDouble();

/// Kleinste Knopf-Kante: [gezeichnet] Bühnen-Pixel, aber nie unter
/// [mindestTreffer]. Damit Knöpfe, die dicht untereinander stehen, ihre
/// 48 dp schon durch die **Zeichnung** erreichen — dann braucht die
/// Trefferfläche keine Ausdehnung und die Lücke zum Nachbarn bleibt tot
/// (Review R3-02 / B19: zwei erweiterte Flächen überlappten sich, ein Tipp
/// in die Lücke löste den Nachbarn aus).
double knopfKante(double gezeichnet, double s) =>
    max(gezeichnet, mindestTreffer(s));

/// Vergrößert nur die *Trefferfläche* von [child] auf mindestens
/// [mindestTreffer] × [mindestTreffer] Bühnen-Pixel, ohne Layout oder Optik
/// zu ändern (Review R2b-06, ux-spec 2.5). Tippt das Kind knapp neben einen
/// kleinen Knopf, landet der Tipp trotzdem bei ihm.
///
/// Die Ausdehnung wächst mittig und ist standardmäßig unbegrenzt — bei
/// benachbarten Knöpfen mit weniger als 48 dp Abstand **überlappen** sich
/// die Flächen dann und der obere/untere Nachbar gewinnt (B19). Wo der freie
/// Raum bekannt ist, gibt der Aufrufer ihn über [maxAusdehnung] mit; besser
/// noch: der Knopf wird über [knopfKante] selbst groß genug gezeichnet, dann
/// bleibt die Lücke zwischen zwei Knöpfen ohne Treffer.
class Trefferflaeche extends SingleChildRenderObjectWidget {
  const Trefferflaeche({
    super.key,
    required this.s,
    this.maxAusdehnung,
    required super.child,
  });

  /// Bühnen-Skalierung (dp je Bühnen-Pixel).
  final double s;

  /// Höchstens so viele dp je Seite über den gezeichneten Knopf hinaus
  /// (halbe Lücke zum Nachbarn). `null` = so weit wie für 48 dp nötig.
  final double? maxAusdehnung;

  @override
  RenderTrefferflaeche createRenderObject(BuildContext context) =>
      RenderTrefferflaeche(mindestTreffer(s) * s)
        ..maxAusdehnung = maxAusdehnung;

  @override
  void updateRenderObject(
    BuildContext context,
    RenderTrefferflaeche renderObject,
  ) {
    renderObject.mindest = mindestTreffer(s) * s;
    renderObject.maxAusdehnung = maxAusdehnung;
  }
}

class RenderTrefferflaeche extends RenderProxyBox {
  RenderTrefferflaeche(this._mindest);

  double _mindest;

  /// Kleinste Kantenlänge der Trefferfläche in dp.
  double get mindest => _mindest;
  set mindest(double wert) {
    if (wert == _mindest) return;
    _mindest = wert;
    markNeedsLayout();
  }

  double? _maxAusdehnung;

  /// Obergrenze der Ausdehnung je Seite in dp (siehe [Trefferflaeche]).
  double? get maxAusdehnung => _maxAusdehnung;
  set maxAusdehnung(double? wert) {
    if (wert == _maxAusdehnung) return;
    _maxAusdehnung = wert;
    markNeedsLayout();
  }

  /// Ausdehnung je Seite in dp: halber Fehlbetrag, gedeckelt durch
  /// [maxAusdehnung].
  double _seite(double ist, double soll) {
    final fehlt = ist < soll ? (soll - ist) / 2 : 0.0;
    final grenze = _maxAusdehnung;
    return grenze == null ? fehlt : min(fehlt, grenze);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final kind = child;
    if (kind == null) return false;
    final rx = _seite(size.width, _mindest);
    final ry = _seite(size.height, _mindest);
    final erweitert = Rect.fromLTRB(
      -rx,
      -ry,
      size.width + rx,
      size.height + ry,
    );
    if (!erweitert.contains(position)) return false;
    // Position in die echte Fläche des Kindes schieben.
    final eingeklemmt = Offset(
      // Rechter/unterer Rand gehört nicht mehr zur Fläche des Kindes.
      position.dx.clamp(0.0, size.width - 0.01).toDouble(),
      position.dy.clamp(0.0, size.height - 0.01).toDouble(),
    );
    final treffer = result.addWithRawTransform(
      transform: Matrix4.translationValues(
        eingeklemmt.dx - position.dx,
        eingeklemmt.dy - position.dy,
        0,
      ),
      position: position,
      hitTest: (result, position) => kind.hitTest(result, position: position),
    );
    if (treffer) result.add(BoxHitTestEntry(this, position));
    return treffer;
  }
}
