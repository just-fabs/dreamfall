import 'dart:ui';

import 'package:dreamfall/game/components.dart' show FogComponent;
import 'package:flame/components.dart';

/// Der gestaute Nebel über der Haltelinie (UX-Spec 11.3, LA-34). Er liegt
/// unter Begleiter und Figur: Für „eingeholt“ zählt die Haltelinie, also darf
/// der Stau niemanden verdecken, der noch darüber steht. Gezeichnet wird er
/// mit Farbband und Uhr von [FogComponent], darum gibt es keine Naht.
class NebelStauComponent extends Component {
  NebelStauComponent(this.fog) : super(priority: 2);

  final FogComponent fog;

  @override
  void render(Canvas canvas) => fog.zeichneStau(canvas);
}
