import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/theme/app_theme.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/presentation/widgets/ride_stats_card.dart';

void main() {
  Ride ride({Duration? movingTime, DateTime? evaluatedAt}) => Ride(
        id: 'r1',
        name: 'Morning Ride',
        distanceMeters: 31400,
        duration: const Duration(hours: 1, minutes: 30),
        avgSpeedKmh: 25.1,
        maxSpeedKmh: 61.3,
        elevationGainMeters: 420,
        startTime: DateTime(2026, 5, 4, 7),
        endTime: DateTime(2026, 5, 4, 8, 30),
        routePoints: const [],
        updatedAt: DateTime(2026, 5, 4, 8, 30),
        movingTime: movingTime,
        evaluatedAt: evaluatedAt,
      );

  Ride evaluated() => ride(
        movingTime: const Duration(hours: 1, minutes: 15),
        evaluatedAt: DateTime(2026, 5, 4, 8, 31),
      );

  Future<void> pump(WidgetTester tester, Ride value) => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(child: RideStatsCard(ride: value)),
          ),
        ),
      );

  testWidgets('an evaluated ride leads with moving time and shows the rest',
      (tester) async {
    await pump(tester, evaluated());

    expect(find.text('MOVING TIME'), findsOneWidget);
    expect(find.text('1h 15m'), findsOneWidget);
    expect(find.text('31.40'), findsOneWidget);
    expect(find.text('ELEV GAIN'), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.text('15m 0s'), findsOneWidget);
    expect(find.textContaining('still being calculated'), findsNothing);
  });

  testWidgets('an unevaluated ride substitutes total time in the hero',
      (tester) async {
    // A hero row rendering "—" for its middle number looks broken rather than
    // pending, so the one number that IS known stands in.
    await pump(tester, ride());

    expect(find.text('TOTAL TIME'), findsOneWidget);
    expect(find.text('1h 30m'), findsOneWidget);
  });

  testWidgets('an unevaluated ride drops the stopped-time row for a hint',
      (tester) async {
    await pump(tester, ride());

    expect(find.text('Stopped'), findsNothing);
    expect(find.textContaining('still being calculated'), findsOneWidget);
    // Static, not a spinner: nothing polls, so an animation would promise
    // progress the app is not watching.
    expect(find.byIcon(Icons.hourglass_empty), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('average speed is labelled for what it measures', (tester) async {
    // It changes meaning when evaluation lands — total-time average before,
    // moving-time average after — so the label changes with it.
    await pump(tester, ride());
    expect(find.text('Avg Speed'), findsOneWidget);

    await pump(tester, evaluated());
    expect(find.text('Moving Avg'), findsOneWidget);
  });

  testWidgets('does not overflow on a narrow phone', (tester) async {
    // The stats used to be bare tiles in a spaceEvenly row, with nothing
    // stopping a long value from overflowing it.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pump(tester, evaluated());

    expect(tester.takeException(), isNull);
  });
}
