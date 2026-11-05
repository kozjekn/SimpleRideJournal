import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/theme/app_theme.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/entities/user_summary.dart';
import 'package:ride_journal/presentation/widgets/pending_sync_pill.dart';
import 'package:ride_journal/presentation/widgets/ride_card.dart';
import 'package:ride_journal/presentation/widgets/route_outline.dart';

void main() {
  RideSummary summary({
    String? routeOutline,
    bool isPendingUpload = false,
    String? uploadError,
    UserSummary? rider,
  }) =>
      RideSummary(
        id: 'r1',
        name: 'Morning Ride',
        startTime: DateTime(2026, 5, 4, 7),
        distanceMeters: 15230,
        duration: const Duration(hours: 1, minutes: 15),
        avgSpeedKmh: 45.2,
        maxSpeedKmh: 82,
        elevationGainMeters: 120,
        updatedAt: DateTime(2026, 5, 4, 8, 15),
        routeOutline: routeOutline,
        isPendingUpload: isPendingUpload,
        uploadError: uploadError,
        rider: rider,
      );

  Future<void> pump(WidgetTester tester, RideSummary row) => tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(body: RideCard(ride: row, onTap: () {})),
        ),
      );

  testWidgets('draws the route thumbnail when the server sent one',
      (tester) async {
    await pump(tester, summary(routeOutline: 'M0,100L40,60L100,0'));

    expect(find.byType(RouteOutline), findsOneWidget);
  });

  testWidgets('collapses the thumbnail when there is no outline',
      (tester) async {
    // A grey placeholder on every ride recorded before this feature is
    // permanent visual debt; an absent one is invisible.
    await pump(tester, summary());

    expect(find.byType(RouteOutline), findsNothing);
  });

  testWidgets('ignores a malformed outline rather than failing', (tester) async {
    // The value comes over the network on every list row.
    await pump(tester, summary(routeOutline: 'not a path'));

    expect(tester.takeException(), isNull);
    expect(find.byType(RouteOutline), findsNothing);
  });

  testWidgets('shows a readable pill while a ride waits to upload',
      (tester) async {
    // The old badge was a 14px glyph explained only by a tooltip, and a phone
    // has no hover to reveal one.
    await pump(tester, summary(isPendingUpload: true));

    expect(find.byType(PendingSyncPill), findsOneWidget);
    expect(find.text('Not synced'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
  });

  testWidgets('a permanently refused ride says so instead of "not synced"',
      (tester) async {
    // "Not synced" implies it still will be; this one will not without help.
    await pump(
      tester,
      summary(isPendingUpload: true, uploadError: 'Payload too large'),
    );

    expect(find.text('Failed'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('shows no pill for a ride the server has', (tester) async {
    await pump(tester, summary());

    expect(find.byType(PendingSyncPill), findsNothing);
  });

  testWidgets('does not overflow on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pump(
      tester,
      summary(routeOutline: 'M0,100L40,60L100,0', isPendingUpload: true),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('captions a feed row with the rider who rode it', (tester) async {
    await pump(
      tester,
      summary(
        rider: const UserSummary(id: 'u2', displayName: 'Ada Lovelace'),
      ),
    );

    expect(find.text('Ada Lovelace'), findsOneWidget);
    // The initial, not a photo: profilePictureBase64 is carried but never decoded.
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('leaves your own rides uncaptioned', (tester) async {
    // The whole point of driving the caption off `rider`: My Rides must not label
    // every row with the reader's own name.
    await pump(tester, summary());

    expect(find.byType(CircleAvatar), findsNothing);
  });

  testWidgets('a rider with no display name still renders', (tester) async {
    await pump(
      tester,
      summary(rider: const UserSummary(id: 'u2', displayName: '')),
    );

    expect(find.text('Unknown rider'), findsOneWidget);
    expect(find.text('?'), findsOneWidget);
  });
}
