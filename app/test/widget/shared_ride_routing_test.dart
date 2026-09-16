import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/routing/app_router.dart';
import 'package:ride_journal/core/theme/app_theme.dart';
import 'package:ride_journal/di/injection.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';
import 'package:ride_journal/domain/usecases/share_ride.dart';
import 'package:ride_journal/presentation/pages/shared_ride_page.dart';
import 'package:ride_journal/presentation/providers/shared_ride_provider.dart';

import '../mocks.dart';

void main() {
  late MockRideRepository repository;

  setUp(() {
    repository = MockRideRepository();
    sl
      ..registerLazySingleton<RideRepository>(() => repository)
      ..registerLazySingleton(() => ShareRide(sl<RideRepository>()))
      ..registerFactory(() => SharedRideProvider(sl<ShareRide>()));
  });

  tearDown(sl.reset);

  Widget app(String initialRoute) => MaterialApp(
        theme: AppTheme.darkTheme,
        initialRoute: initialRoute,
        onGenerateRoute: AppRouter.onGenerateRoute,
        onGenerateInitialRoutes: AppRouter.onGenerateInitialRoutes,
      );

  testWidgets('a share link opens the shared ride, not the login screen',
      (tester) async {
    // Navigator's default splits '/ride/tok123' into '/', '/ride' and
    // '/ride/tok123' and falls back to '/' when an intermediate returns null —
    // which is the shape of every share link. Without the override a visitor
    // lands on the auth gate, and that is only reproducible by loading a URL.
    await tester.pumpWidget(app('/ride/tok123'));
    await tester.pump();

    expect(find.byType(SharedRidePage), findsOneWidget);
  });

  testWidgets('an unknown token says the link is gone rather than erroring',
      (tester) async {
    // A revoked token and a never-issued one are the same 404 by design, so the
    // message cannot distinguish them either.
    await tester.pumpWidget(app('/ride/nope'));
    await tester.pumpAndSettle();

    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(find.byIcon(Icons.link_off), findsOneWidget);
  });

  testWidgets('a shared ride renders read-only', (tester) async {
    repository.sharedRide = Ride(
      id: 'r1',
      name: 'Morning Ride',
      distanceMeters: 15230,
      duration: const Duration(hours: 1, minutes: 15),
      avgSpeedKmh: 45.2,
      maxSpeedKmh: 82,
      elevationGainMeters: 120,
      startTime: DateTime(2026, 5, 4, 7),
      endTime: DateTime(2026, 5, 4, 8, 15),
      routePoints: const [],
      updatedAt: DateTime(2026, 5, 4, 8, 15),
    );

    await tester.pumpWidget(app('/ride/tok123'));
    await tester.pumpAndSettle();

    expect(find.text('Morning Ride'), findsOneWidget);
    // No editing affordances: a visitor holding a link is not the owner.
    expect(find.byIcon(Icons.ios_share), findsNothing);
    expect(find.byIcon(Icons.delete), findsNothing);
  });
}
