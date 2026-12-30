import 'package:flutter/widgets.dart';

import 'radial_math.dart';

/// A box the user can drag anywhere on screen, with the same feel as the main
/// floating button: free placement (no snapping to edges), clamped inside the
/// safe area so it can never end up off screen or under the status / gesture
/// bars, and the drop position is reported so it can be remembered.
///
/// Only the [child] area takes pointers; the rest of the screen stays usable.
/// Taps on the child still work; a drag never reaches them.
///
/// Place it directly inside a [Stack] that fills the screen.
class DraggableFloat extends StatefulWidget {
  const DraggableFloat({
    super.key,
    required this.screen,
    required this.safe,
    required this.size,
    required this.defaultPosition,
    required this.child,
    this.position,
    this.onMoved,
  });

  final Size screen;
  final EdgeInsets safe;

  /// Size of the box (the touch area, at least 44x44).
  final Size size;

  /// Where the box starts when nothing was remembered yet.
  final Offset Function(Size screen, EdgeInsets safe, Size box) defaultPosition;

  /// Remembered top-left (session memory), or null.
  final Offset? position;

  /// Called with the clamped top-left when a drag ends.
  final ValueChanged<Offset>? onMoved;

  final Widget child;

  @override
  State<DraggableFloat> createState() => _DraggableFloatState();
}

class _DraggableFloatState extends State<DraggableFloat> {
  Offset? _pos;

  Offset _clamp(Offset p) =>
      RadialMath.clampBox(topLeft: p, screen: widget.screen, safe: widget.safe, box: widget.size);

  Offset get _current => _clamp(
    _pos ?? widget.position ?? widget.defaultPosition(widget.screen, widget.safe, widget.size),
  );

  @override
  Widget build(BuildContext context) {
    final p = _current;
    return Positioned(
      left: p.dx,
      top: p.dy,
      width: widget.size.width,
      height: widget.size.height,
      child: GestureDetector(
        onPanStart: (_) => _pos = _current,
        onPanUpdate: (d) => setState(() => _pos = _clamp((_pos ?? _current) + d.delta)),
        onPanEnd: (_) {
          final end = _pos;
          if (end != null) widget.onMoved?.call(end);
        },
        child: widget.child,
      ),
    );
  }
}
