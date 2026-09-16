import 'package:ride_journal/core/utils/distance_calculator.dart';
import 'package:ride_journal/domain/entities/route_point.dart';

/// One chart sample: [x] is elapsed seconds, [y] is in the series' own unit.
class ChartPoint {
  final double x;
  final double y;

  const ChartPoint(this.x, this.y);
}

/// Turns a recorded track into something a line chart can draw.
///
/// Pure Dart with no charting import, so it can be unit-tested without the
/// package and `core/` stays free of a UI dependency — the same split the
/// distance and elevation calculators already use.
class RideSeries {
  RideSeries._();

  /// Roughly 2-4 device pixels per sample on a 300px plot, which is below what
  /// anyone can resolve, and keeps the path build and the touch hit-test linear
  /// in something small instead of in 11k.
  static const int targetSamples = 300;

  /// 1 Hz GPS speed is noisy enough that the raw trace reads as static.
  /// Display only — the Max Speed tile still comes from the unsmoothed track.
  static const int smoothingWindow = 5;

  /// Speed in km/h against elapsed time.
  ///
  /// Prefers the sensor's own speed and falls back to distance over elapsed time
  /// between fixes: several Android devices and most browsers report zero for
  /// the sensor field, and a chart built on it alone would be a flat line.
  static List<ChartPoint> speedOverTime(List<RoutePoint> points) {
    if (points.length < 2) return const [];

    final start = points.first.timestamp;
    final hasSensorSpeed = points.any((p) => p.speed > 0);

    final samples = <ChartPoint>[];
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final elapsed =
          point.timestamp.difference(start).inMilliseconds / 1000.0;

      double kmh;
      if (hasSensorSpeed) {
        kmh = point.speed * 3.6;
      } else if (i == 0) {
        kmh = 0;
      } else {
        final previous = points[i - 1];
        final seconds =
            point.timestamp.difference(previous.timestamp).inMilliseconds /
                1000.0;
        // Two fixes with identical timestamps would divide by zero and put an
        // infinity into the chart's y-range, blanking the whole plot.
        kmh = seconds <= 0
            ? (samples.isEmpty ? 0 : samples.last.y)
            : DistanceCalculator.between(previous, point) / seconds * 3.6;
      }

      samples.add(ChartPoint(elapsed, kmh));
    }

    return _monotonic(samples);
  }

  /// Altitude in metres against elapsed time.
  static List<ChartPoint> elevationOverTime(List<RoutePoint> points) {
    if (points.length < 2) return const [];

    final start = points.first.timestamp;
    return _monotonic([
      for (final point in points)
        ChartPoint(
          point.timestamp.difference(start).inMilliseconds / 1000.0,
          point.altitude,
        ),
    ]);
  }

  /// Largest-Triangle-Three-Buckets.
  ///
  /// Stride sampling would drop exactly the peaks that make a speed trace worth
  /// looking at. LTTB keeps, from each bucket, the point forming the largest
  /// triangle with its neighbours, so extrema survive. O(n), and the first and
  /// last samples are always kept so the x-range is exact.
  static List<ChartPoint> downsample(List<ChartPoint> series, int target) {
    if (target < 2) return series.isEmpty ? series : [series.first, series.last];
    if (series.length <= target) return series;

    final sampled = <ChartPoint>[series.first];
    // Buckets span everything between the fixed first and last samples.
    final bucketSize = (series.length - 2) / (target - 2);

    var previous = 0;
    for (var i = 0; i < target - 2; i++) {
      final avgStart = ((i + 1) * bucketSize).floor() + 1;
      var avgEnd = ((i + 2) * bucketSize).floor() + 1;
      if (avgEnd >= series.length) avgEnd = series.length;

      var avgX = 0.0;
      var avgY = 0.0;
      final avgCount = avgEnd - avgStart;
      for (var j = avgStart; j < avgEnd; j++) {
        avgX += series[j].x;
        avgY += series[j].y;
      }
      if (avgCount > 0) {
        avgX /= avgCount;
        avgY /= avgCount;
      }

      final rangeStart = (i * bucketSize).floor() + 1;
      final rangeEnd = ((i + 1) * bucketSize).floor() + 1;

      final anchor = series[previous];
      var bestArea = -1.0;
      var bestIndex = rangeStart;

      for (var j = rangeStart; j < rangeEnd && j < series.length; j++) {
        final area = ((anchor.x - avgX) * (series[j].y - anchor.y) -
                (anchor.x - series[j].x) * (avgY - anchor.y))
            .abs();
        if (area > bestArea) {
          bestArea = area;
          bestIndex = j;
        }
      }

      sampled.add(series[bestIndex]);
      previous = bestIndex;
    }

    sampled.add(series.last);
    return sampled;
  }

  /// Centred moving average, with the window clamped at both ends.
  ///
  /// Clamped rather than zero-padded: padding puts a false dive at t=0 on every
  /// speed chart, which is the first thing anyone looks at.
  static List<ChartPoint> smooth(
    List<ChartPoint> series, {
    int window = smoothingWindow,
  }) {
    if (series.length < 3 || window < 2) return series;

    final half = window ~/ 2;
    return [
      for (var i = 0; i < series.length; i++)
        ChartPoint(
          series[i].x,
          _mean(series, (i - half).clamp(0, series.length - 1),
              (i + half).clamp(0, series.length - 1)),
        ),
    ];
  }

  /// Spread of the y values. Used to decide whether a series is worth drawing at
  /// all — web geolocation routinely reports altitude 0 for a whole ride, and a
  /// dead-flat line at zero reads as a bug rather than as flat terrain.
  static double range(List<ChartPoint> series) {
    if (series.isEmpty) return 0;

    var min = series.first.y;
    var max = series.first.y;
    for (final point in series) {
      if (point.y < min) min = point.y;
      if (point.y > max) max = point.y;
    }
    return max - min;
  }

  static double _mean(List<ChartPoint> series, int from, int to) {
    var sum = 0.0;
    for (var i = from; i <= to; i++) {
      sum += series[i].y;
    }
    return sum / (to - from + 1);
  }

  /// Drops any sample whose x goes backwards.
  ///
  /// The recorder stamps points with the OS fix time and batches its writes, so
  /// a late batch can interleave. A non-monotonic x makes the chart double back
  /// on itself.
  static List<ChartPoint> _monotonic(List<ChartPoint> series) {
    final result = <ChartPoint>[];
    for (final point in series) {
      if (result.isNotEmpty && point.x < result.last.x) continue;
      result.add(point);
    }
    return result;
  }
}
