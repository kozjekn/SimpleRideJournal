import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/utils/route_outline_path.dart';
import 'package:ride_journal/domain/entities/route_point.dart';

void main() {
  group('parse', () {
    test('reads a well-formed path', () {
      final outline = RouteOutlinePath.parse('M0,61L4,58L9,52')!;

      expect(outline.points, hasLength(3));
      expect(outline.points.first, const Offset(0, 61));
      expect(outline.points.last, const Offset(9, 52));
    });

    test('accepts whitespace in place of commas', () {
      expect(RouteOutlinePath.parse('M 0 61 L 4 58')!.points, hasLength(2));
      expect(RouteOutlinePath.parse('M0,61 L4,58')!.points, hasLength(2));
      expect(RouteOutlinePath.parse('  M0,61L4,58\n')!.points, hasLength(2));
    });

    test('treats lowercase commands as absolute', () {
      // The server never emits relative commands, so a lowercase one is a
      // formatting difference rather than a different path.
      final outline = RouteOutlinePath.parse('m0,61l4,58')!;

      expect(outline.points, [const Offset(0, 61), const Offset(4, 58)]);
    });

    test('ignores a trailing close command', () {
      expect(RouteOutlinePath.parse('M0,0L10,10Z')!.points, hasLength(2));
    });

    test('computes bounds from the points', () {
      final outline = RouteOutlinePath.parse('M10,20L30,5L20,40')!;

      expect(outline.bounds.left, 10);
      expect(outline.bounds.top, 5);
      expect(outline.bounds.right, 30);
      expect(outline.bounds.bottom, 40);
    });

    // Everything below runs against a value fetched over the network on every
    // list row, so it has to degrade to "no thumbnail" rather than throw.
    test('returns null rather than throwing on anything unusable', () {
      expect(RouteOutlinePath.parse(null), isNull);
      expect(RouteOutlinePath.parse(''), isNull);
      expect(RouteOutlinePath.parse('garbage'), isNull);
      expect(RouteOutlinePath.parse('M'), isNull);
      expect(RouteOutlinePath.parse('M0,0'), isNull, reason: 'single point');
      expect(RouteOutlinePath.parse('M0,0L1'), isNull, reason: 'odd coordinate');
      expect(RouteOutlinePath.parse('Mx,y'), isNull);
      expect(RouteOutlinePath.parse(',' * 50000), isNull);
    });

    test('a straight horizontal route parses with zero-height bounds', () {
      // The painter scales by the smaller of the two fits, so a zero span must
      // not become a divide by zero.
      final outline = RouteOutlinePath.parse('M0,50L50,50L100,50')!;

      expect(outline.bounds.height, 0);
      expect(outline.bounds.width, 100);
    });
  });

  group('fromRoutePoints', () {
    RoutePoint at(double latitude, double longitude) => RoutePoint(
          latitude: latitude,
          longitude: longitude,
          altitude: 300,
          speed: 0,
          timestamp: DateTime(2026, 5, 4, 7),
        );

    test('returns null for a track too short to draw', () {
      expect(RouteOutlinePath.fromRoutePoints(const []), isNull);
      expect(RouteOutlinePath.fromRoutePoints([at(46, 14)]), isNull);
    });

    test('returns null when every fix is at one position', () {
      // A phone recording on a desk. There is no shape, and normalising would
      // divide by zero.
      expect(
        RouteOutlinePath.fromRoutePoints([at(46, 14), at(46, 14), at(46, 14)]),
        isNull,
      );
    });

    test('normalizes into the 0..100 box', () {
      final outline = RouteOutlinePath.fromRoutePoints([
        at(46.00, 14.00),
        at(46.05, 14.02),
        at(46.02, 14.05),
      ])!;

      for (final point in outline.points) {
        expect(point.dx, inInclusiveRange(0, 100));
        expect(point.dy, inInclusiveRange(0, 100));
      }
    });

    test('corrects for longitude convergence', () {
      // A square in degrees is not a square on the ground: at 46 degrees north a
      // degree of longitude is ~0.69 of a degree of latitude. Without the scale
      // the shape is stretched horizontally by nearly half.
      final outline = RouteOutlinePath.fromRoutePoints([
        at(46.00, 14.00),
        at(46.00, 14.01),
        at(46.01, 14.01),
        at(46.01, 14.00),
      ])!;

      final expected = math.cos(46 * math.pi / 180);
      expect(outline.bounds.width / outline.bounds.height,
          closeTo(expected, 0.02));
    });

    test('puts north at the top', () {
      // Screen y grows downward while latitude grows northward; without the flip
      // every route is drawn upside down.
      final outline = RouteOutlinePath.fromRoutePoints([
        at(46.00, 14.0),
        at(46.05, 14.0),
        at(46.10, 14.0),
      ])!;

      expect(outline.points.first.dy, closeTo(100, 0.01));
      expect(outline.points.last.dy, closeTo(0, 0.01));
    });
  });
}
