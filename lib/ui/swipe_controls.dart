import 'package:dreamfall/maze/maze.dart';
import 'package:flutter/widgets.dart';

/// Ein Wisch = eine Richtung. Löst schon während des Wischens aus,
/// sobald der Finger weit genug gewandert ist, damit es sich direkt anfühlt.
class SwipeControls extends StatefulWidget {
  const SwipeControls({super.key, required this.onSwipe, required this.child});

  final ValueChanged<Direction> onSwipe;
  final Widget child;

  @override
  State<SwipeControls> createState() => _SwipeControlsState();
}

class _SwipeControlsState extends State<SwipeControls> {
  static const _threshold = 24.0;
  Offset _delta = Offset.zero;
  bool _fired = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) {
        _delta = Offset.zero;
        _fired = false;
      },
      onPanUpdate: (details) {
        _delta += details.delta;
        if (_fired || _delta.distance < _threshold) return;
        _fired = true;
        final horizontal = _delta.dx.abs() > _delta.dy.abs();
        widget.onSwipe(
          horizontal
              ? (_delta.dx > 0 ? Direction.right : Direction.left)
              : (_delta.dy > 0 ? Direction.down : Direction.up),
        );
      },
      child: widget.child,
    );
  }
}
