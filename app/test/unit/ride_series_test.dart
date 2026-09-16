import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/utils/ride_series.dart';
import 'package:ride_journal/domain/entities/route_point.dart';

void main() {
  RoutePoint point({
    required int atSecond,
    double latitude = 46.0,
    double altitude = 300,
    double speed = 0,
  }) =>
      RoutePoint(
        latitude: latitude,
        longitude: 14.0,
        altitude: altitude,
        speed: speed,
        timestamp: DateTime(2026, 5, 4, 7).add(Duration(seconds: atSecond)),
      );

  group('speedOverTime', () {
    test('returns nothing for a track too short to plot', () {
      expect(RideSeries.speedOverTime(const []), isEmpty);
      expect(RideSeries.speedOverTime([point(atSecond: 0)]), isEmpty);
    });

    test('uses the sensor speed when the device reports one', () {
      final series = RideSeries.speedOverTime([
        point(atSecond: 0, speed: 10),
        point(atSecond: 10, speed: 20),
      ]);

      expect(series.first.y, closeTo(36, 0.01));
      expect(series.last.y, closeTo(72, 0.01));
    });

    test('falls back to distance over time when the sensor reports nothing',
        () {
      // Several Android devices and most browsers never populate the speed
      // field, and a chart built on it alone would be a flat zero line.
      final series = RideSeries.speedOverTime([
        point(atSecond: 0, latitude: 46.0),
        // 0.001 degrees of latitude is ~111.19 m; in 10 s that is ~40 km/h.
        point(atSecond: 10, latitude: 46.001),
      ]);

      expect(series.last.y, closeTo(40, 0.5));
    });

    test('x is elapsed seconds from the first fix', () {
      final series = RideSeries.speedOverTime([
        point(atSecond: 0, speed: 1),
        point(atSecond: 30, speed: 1),
        point(atSecond: 90, speed: 1),
      ]);

      expect(series.map((p) => p.x), [0, 30, 90]);
    });

    test('two fixes at the same instant do not produce infinity', () {
      // A divide-by-zero here puts an infinity into the chart's y-range and
      // blanks the entire plot.
      final series = RideSeries.speedOverTime([
        point(atSecond: 0, latitude: 46.0),
        point(atSecond: 0, latitude: 46.001),
        point(atSecond: 10, latitude: 46.002),
      ]);

      expect(series.every((p) => p.y.isFinite), isTrue);
    });

    test('drops fixes that go backwards in time', () {
      // The recorder batches its writes and stamps points with the OS fix time,
      // so a late batch can interleave — and a non-monotonic x makes the chart
      // double back on itself.
      final series = RideSeries.speedOverTime([
        point(atSecond: 0, speed: 1),
        point(atSecond: 30, speed: 1),
        point(atSecond: 10, speed: 1),
        point(atSecond: 60, speed: 1),
      ]);

      expect(series.map((p) => p.x), [0, 30, 60]);
    });
  });

  group('elevationOverTime', () {
    test('plots altitude against elapsed seconds', () {
      final series = RideSeries.elevationOverTime([
        point(atSecond: 0, altitude: 300),
        point(atSecond: 60, altitude: 350),
      ]);

      expect(series.map((p) => p.x), [0, 60]);
      expect(series.map((p) => p.y), [300, 350]);
    });
  });

  group('downsample', () {
    List<ChartPoint> ramp(int count) =>
        [for (var i = 0; i < count; i++) ChartPoint(i.toDouble(), i.toDouble())];

    test('leaves a series already within the budget alone', () {
      final series = ramp(50);
      expect(RideSeries.downsample(series, 300), same(series));
    });

    test('reduces a long track to the target', () {
      expect(RideSeries.downsample(ramp(11000), 300), hasLength(300));
    });

    test('keeps the first and last samples exactly', () {
      final series = ramp(11000);
      final reduced = RideSeries.downsample(series, 300);

      expect(reduced.first.x, series.first.x);
      expect(reduced.last.x, series.last.x);
    });

    test('a lone spike survives an 11000 to 300 reduction', () {
      // The whole reason for LTTB over stride sampling: stride would drop
      // exactly the peaks that make a speed trace worth looking at, and it would
      // do it silently.
      final series = ramp(11000);
      series[5000] = const ChartPoint(5000, 9999);

      final reduced = RideSeries.downsample(series, 300);

      expect(reduced.any((p) => p.y == 9999), isTrue);
    });

    test('a target below two degrades to the endpoints', () {
      expect(RideSeries.downsample(ramp(100), 1), hasLength(2));
    });

    test('an empty series stays empty', () {
      expect(RideSeries.downsample(const [], 300), isEmpty);
    });
  });

  group('smooth', () {
    test('flattens a step without shifting it', () {
      final series = [
        for (var i = 0; i < 20; i++)
          ChartPoint(i.toDouble(), i < 10 ? 0.0 : 100.0),
      ];

      final smoothed = RideSeries.smooth(series);

      expect(smoothed, hasLength(series.length));
      // The transition is gradual rather than a cliff.
      expect(smoothed[9].y, greaterThan(0));
      expect(smoothed[10].y, lessThan(100));
    });

    test('clamps the window at the edges instead of padding with zeros', () {
      // A zero-padded window puts a false dive at t=0 on every speed chart —
      // the first thing anyone looks at.
      final series = [for (var i = 0; i < 20; i++) ChartPoint(i.toDouble(), 50)];

      final smoothed = RideSeries.smooth(series);

      expect(smoothed.first.y, closeTo(50, 0.001));
      expect(smoothed.last.y, closeTo(50, 0.001));
    });

    test('leaves a series too short to smooth alone', () {
      final series = [const ChartPoint(0, 1), const ChartPoint(1, 2)];
      expect(RideSeries.smooth(series), same(series));
    });
  });

  group('range', () {
    test('is the spread of the y values', () {
      expect(
        RideSeries.range(const [ChartPoint(0, 10), ChartPoint(1, 40)]),
        30,
      );
    });

    test('is zero for an empty series', () {
      expect(RideSeries.range(const []), 0);
    });
  });
}
