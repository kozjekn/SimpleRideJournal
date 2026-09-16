import 'package:flutter/material.dart';
import 'package:ride_journal/core/utils/route_outline_path.dart';

/// The route's shape, drawn from the server's normalized path.
///
/// Deliberately not a map: a thumbnail on every list row would mean a tile
/// request per row, and the shape alone is what makes a ride recognisable in a
/// list.
class RouteOutline extends StatelessWidget {
  final RouteOutlinePath outline;
  final double size;
  final Color? color;

  const RouteOutline({
    super.key,
    required this.outline,
    this.size = 56,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RouteOutlinePainter(
          outline: outline,
          color: color ?? Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _RouteOutlinePainter extends CustomPainter {
  final RouteOutlinePath outline;
  final Color color;

  const _RouteOutlinePainter({required this.outline, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = outline.bounds;

    // Leaves room for the stroke, which is centred on the path and would
    // otherwise be clipped at the edges of the box.
    const inset = 3.0;
    final available = Size(size.width - inset * 2, size.height - inset * 2);
    if (available.width <= 0 || available.height <= 0) return;

    // A route that runs due north or due east has zero span on one axis. Falling
    // back to the other axis' scale keeps it a line rather than dividing by
    // zero, and `min` is what letterboxes rather than stretching.
    final scaleX =
        bounds.width > 0 ? available.width / bounds.width : double.infinity;
    final scaleY =
        bounds.height > 0 ? available.height / bounds.height : double.infinity;
    final scale = scaleX < scaleY ? scaleX : scaleY;
    if (!scale.isFinite || scale <= 0) return;

    // Centred in whichever direction it does not fill.
    final dx = inset + (available.width - bounds.width * scale) / 2;
    final dy = inset + (available.height - bounds.height * scale) / 2;

    canvas
      ..save()
      ..translate(dx, dy)
      ..scale(scale)
      ..translate(-bounds.left, -bounds.top)
      ..drawPath(
        outline.path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          // Divided by the scale so the stroke is a constant width on screen
          // rather than being scaled along with the path.
          ..strokeWidth = 2.0 / scale
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_RouteOutlinePainter oldDelegate) =>
      oldDelegate.outline != outline || oldDelegate.color != color;
}
