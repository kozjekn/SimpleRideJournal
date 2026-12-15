import 'dart:math' as math;
import 'dart:ui' show Offset, Path, Rect;

import 'package:ride_journal/domain/entities/route_point.dart';

/// A parsed route thumbnail.
///
/// Holds a [Path] built once in the server's 0..100 coordinate space; the
/// painter scales it at paint time, so panning the list never re-parses.
class RouteOutlinePath {
  final List<Offset> points;
  final Rect bounds;
  final Path path;

  const RouteOutlinePath._(this.points, this.bounds, this.path);

  /// Parses the server's `M x,y L x,y …` subset.
  ///
  /// Returns null — never throws — for anything that would not paint as a
  /// recognisable route. This runs against a value fetched over the network on
  /// every list row, so a malformed one has to degrade to "no thumbnail" rather
  /// than take the screen down.
  static RouteOutlinePath? parse(String? data) {
    if (data == null || data.isEmpty) return null;

    final points = <Offset>[];
    // Absolute M/L only, comma or whitespace separated. Lowercase accepted and
    // treated as absolute: the server never emits relative commands, so a
    // lowercase one is a formatting difference rather than a different path.
    final matches = RegExp(
      r'[MmLl]\s*(-?\d+(?:\.\d+)?)[\s,]+(-?\d+(?:\.\d+)?)',
    ).allMatches(data);

    for (final match in matches) {
      final x = double.tryParse(match.group(1)!);
      final y = double.tryParse(match.group(2)!);
      if (x == null || y == null) return null;
      points.add(Offset(x, y));
    }

    if (points.length < 2) return null;
    return _build(points);
  }

  /// Derives an outline from a locally recorded track.
  ///
  /// For a ride still in the outbox: the server has not evaluated it, so there is
  /// no outline to fetch, but the points are right here.
  static RouteOutlinePath? fromRoutePoints(List<RoutePoint> routePoints) {
    if (routePoints.length < 2) return null;

    final meanLatitude =
        routePoints.map((p) => p.latitude).reduce((a, b) => a + b) /
            routePoints.length;
    // Same cos(latitude) correction the server applies: at 46°N a degree of
    // longitude is only ~0.69 of a degree of latitude, so raw lat/lon stretches
    // every route horizontally.
    final longitudeScale = math.cos(meanLatitude * math.pi / 180.0);

    final projected = [
      for (final point in routePoints)
        Offset(point.longitude * longitudeScale, point.latitude),
    ];

    final minX = projected.map((p) => p.dx).reduce(math.min);
    final maxX = projected.map((p) => p.dx).reduce(math.max);
    final minY = projected.map((p) => p.dy).reduce(math.min);
    final maxY = projected.map((p) => p.dy).reduce(math.max);

    final spanX = maxX - minX;
    final spanY = maxY - minY;
    // Every fix at one position: no shape to draw, and normalising would divide
    // by zero.
    if (spanX <= 0 && spanY <= 0) return null;

    // One scale for both axes, so the aspect ratio survives; y flipped because
    // latitude grows north while screen y grows down.
    final scale = 100.0 / math.max(spanX, spanY);
    return _build([
      for (final point in projected)
        Offset((point.dx - minX) * scale, (maxY - point.dy) * scale),
    ]);
  }

  static RouteOutlinePath _build(List<Offset> points) {
    var minX = points.first.dx;
    var maxX = points.first.dx;
    var minY = points.first.dy;
    var maxY = points.first.dy;

    for (final point in points) {
      minX = math.min(minX, point.dx);
      maxX = math.max(maxX, point.dx);
      minY = math.min(minY, point.dy);
      maxY = math.max(maxY, point.dy);
    }

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }

    // Bounds come from the points rather than from a declared aspect field, so
    // the drawn box cannot disagree with the path — and nothing extra has to be
    // sent alongside it.
    return RouteOutlinePath._(
      points,
      Rect.fromLTRB(minX, minY, maxX, maxY),
      path,
    );
  }
}
