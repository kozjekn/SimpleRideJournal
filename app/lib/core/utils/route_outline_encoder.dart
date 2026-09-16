import 'dart:math' as math;

import 'package:ride_journal/domain/entities/route_point.dart';

/// Builds the same outline string the server produces, for a ride it has not
/// seen yet.
///
/// Emits a string rather than a parsed path so it travels through the same field
/// as the server's — the list row does not need to know which one it got, and a
/// ride's thumbnail does not change shape the moment it uploads.
class RouteOutlineEncoder {
  RouteOutlineEncoder._();

  /// Matches the server's vertex budget, so a locally drawn outline has the same
  /// level of detail as the one that replaces it.
  static const int maxPoints = 64;
  static const double boxSize = 100.0;

  static String? fromRoutePoints(List<RoutePoint> points) {
    if (points.length < 2) return null;

    final meanLatitude =
        points.map((p) => p.latitude).reduce((a, b) => a + b) / points.length;
    // cos(latitude), as the server does: at 46°N a degree of longitude is only
    // ~0.69 of a degree of latitude, so raw lat/lon stretches the shape.
    final longitudeScale = math.cos(meanLatitude * math.pi / 180.0);

    final xs = [for (final p in points) p.longitude * longitudeScale];
    final ys = [for (final p in points) p.latitude];

    final minX = xs.reduce(math.min);
    final maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min);
    final maxY = ys.reduce(math.max);

    final spanX = maxX - minX;
    final spanY = maxY - minY;
    if (spanX <= 0 && spanY <= 0) return null;

    // One scale for both axes so the aspect ratio survives; y flipped because
    // latitude grows north while screen y grows down.
    final scale = boxSize / math.max(spanX, spanY);

    // Stride rather than the server's Douglas-Peucker: this runs on the phone
    // for a ride that is about to upload and be replaced, so a simpler
    // reduction that keeps the overall shape is the right trade. The endpoints
    // are kept explicitly so the route still starts and ends where it did.
    final step = (points.length / maxPoints).ceil();
    final buffer = StringBuffer();
    var first = true;

    for (var i = 0; i < points.length; i += step) {
      _append(buffer, first, (xs[i] - minX) * scale, (maxY - ys[i]) * scale);
      first = false;
    }
    if ((points.length - 1) % step != 0) {
      _append(buffer, false, (xs.last - minX) * scale, (maxY - ys.last) * scale);
    }

    return buffer.toString();
  }

  static void _append(StringBuffer buffer, bool isFirst, double x, double y) {
    buffer
      ..write(isFirst ? 'M' : 'L')
      ..write(_round(x))
      ..write(',')
      ..write(_round(y));
  }

  /// One decimal in a 0..100 box is below a pixel at any thumbnail size, and
  /// halves the string.
  static String _round(double value) {
    final rounded = (value * 10).round() / 10;
    return rounded == rounded.roundToDouble()
        ? rounded.toStringAsFixed(0)
        : rounded.toStringAsFixed(1);
  }
}
