import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ride_journal/core/theme/app_theme.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ride_journal/core/error/exceptions.dart';
import 'package:ride_journal/core/services/location_service.dart';
import 'package:ride_journal/di/injection.dart';
import 'package:ride_journal/presentation/pages/record_ride_page.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/entities/route_point.dart';
import 'package:ride_journal/domain/entities/sync_outcome.dart';
import 'package:ride_journal/domain/usecases/save_ride.dart';
import 'package:ride_journal/presentation/pages/fullscreen_map_page.dart';
import 'package:ride_journal/presentation/pages/ride_list_page.dart';
import 'package:ride_journal/presentation/providers/record_ride_provider.dart';
import 'package:ride_journal/presentation/providers/ride_list_provider.dart';
import 'package:ride_journal/presentation/providers/sync_provider.dart';
import 'package:ride_journal/presentation/widgets/ride_card.dart';
import 'package:ride_journal/presentation/widgets/ride_map_widget.dart';
import 'package:ride_journal/presentation/widgets/stat_tile.dart';

import 'mocks.dart';

/// A 1x1 transparent PNG, so `flutter_map`'s TileLayer gets a decodable image
/// instead of the test binding's blanket 400.
final _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
  'YPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _TransparentTileHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeHttpClient();
}

class _FakeHttpClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _FakeHttpClientRequest(url);

  // What flutter_map's NetworkTileProvider actually calls.
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpClientRequest(url);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest(this.uri);

  @override
  final Uri uri;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  // package:http's IOClient streams the (empty) request body before closing.
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<void> flush() async {}

  @override
  Future<HttpClientResponse> get done async => _FakeHttpClientResponse();

  @override
  Future<HttpClientResponse> close() async => _FakeHttpClientResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse implements HttpClientResponse {
  @override
  int get statusCode => HttpStatus.ok;

  @override
  int get contentLength => _transparentPng.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => 'OK';

  @override
  HttpHeaders get headers => _FakeHttpHeaders();

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_transparentPng).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

RideSummary _sampleRide() => RideSummary(
      id: 'ride-1',
      name: 'Morning Ride',
      distanceMeters: 15230,
      duration: const Duration(hours: 1, minutes: 15),
      avgSpeedKmh: 45.2,
      maxSpeedKmh: 82.0,
      elevationGainMeters: 120,
      startTime: DateTime(2026, 3, 15, 8, 30),
      updatedAt: DateTime(2026, 3, 15, 9, 45),
      serverUpdatedAt: DateTime(2026, 3, 15, 9, 46),
    );

/// A list row, with the fields a test cares about overridable.
RideSummary _summary({
  required String id,
  required String name,
  DateTime? startTime,
  bool isPendingUpload = false,
  String? uploadError,
}) =>
    RideSummary(
      id: id,
      name: name,
      distanceMeters: 1000,
      duration: const Duration(minutes: 10),
      avgSpeedKmh: 6,
      maxSpeedKmh: 12,
      elevationGainMeters: 0,
      startTime: startTime ?? DateTime(2026, 8, 3, 9),
      updatedAt: startTime ?? DateTime(2026, 8, 3, 10),
      isPendingUpload: isPendingUpload,
      uploadError: uploadError,
    );

void main() {
  group('RideCard Widget', () {
    testWidgets('displays ride name, distance, duration, speed', (
      WidgetTester tester,
    ) async {
      final ride = RideSummary(
        id: '1',
        name: 'Morning Ride',
        distanceMeters: 15230,
        duration: const Duration(hours: 1, minutes: 15),
        avgSpeedKmh: 45.2,
        maxSpeedKmh: 82.0,
        elevationGainMeters: 120,
        startTime: DateTime(2025, 3, 15, 8, 30),
        updatedAt: DateTime(2025, 3, 15, 9, 45),
      );

      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: RideCard(ride: ride, onTap: () => tapped = true),
          ),
        ),
      );

      expect(find.text('Morning Ride'), findsOneWidget);
      expect(find.text('15.23 km'), findsOneWidget);
      // Compact on a card: the seconds in the long form are unreadable at a
      // glance and push the three chips into each other.
      expect(find.text('1h 15m'), findsOneWidget);
      expect(find.text('45.2 km/h'), findsOneWidget);

      await tester.tap(find.byType(InkWell));
      expect(tapped, isTrue);
    });
  });

  group('StatTile Widget', () {
    testWidgets('displays icon, label, and value', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: StatTile(
              icon: Icons.speed,
              label: 'Avg Speed',
              value: '45.2 km/h',
            ),
          ),
        ),
      );

      expect(find.text('45.2 km/h'), findsOneWidget);
      expect(find.text('Avg Speed'), findsOneWidget);
      expect(find.byIcon(Icons.speed), findsOneWidget);
    });
  });

  group('RideMapWidget fullscreen', () {
    setUp(() {
      // flutter_map fetches OSM tiles, and the test binding answers every HTTP
      // request with a 400 — 18 uncaught ClientExceptions that fail the test
      // before it can assert anything. Serve a 1x1 PNG instead; these tests are
      // about the expand/close affordances, not tile rendering.
      final original = HttpOverrides.current;
      HttpOverrides.global = _TransparentTileHttpOverrides();
      addTearDown(() => HttpOverrides.global = original);
    });

    // Two points so the bounds-fitting path is exercised, not the degenerate
    // single-point one.
    final route = [
      RoutePoint(
        latitude: 46.05,
        longitude: 14.50,
        altitude: 300,
        speed: 5,
        timestamp: DateTime(2026, 3, 15, 8, 30),
      ),
      RoutePoint(
        latitude: 46.06,
        longitude: 14.52,
        altitude: 320,
        speed: 6,
        timestamp: DateTime(2026, 3, 15, 8, 40),
      ),
    ];

    Widget wrapMap({required List<RoutePoint> points, bool expandable = true}) {
      return MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: RideMapWidget(
            routePoints: points,
            height: 250,
            expandable: expandable,
            title: 'Morning Ride',
          ),
        ),
      );
    }

    testWidgets('expand button opens fullscreen and the X closes it',
        (tester) async {
      await tester.pumpWidget(wrapMap(points: route));
      await tester.pump();

      expect(find.byIcon(Icons.fullscreen), findsOneWidget);

      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(FullscreenMapPage), findsOneWidget);
      expect(find.text('Morning Ride'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(FullscreenMapPage), findsNothing);
      expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    });

    testWidgets('the fullscreen map really fills the screen', (tester) async {
      await tester.pumpWidget(wrapMap(points: route));
      await tester.pump();

      final inline = tester.getSize(find.byType(FlutterMap));

      await tester.tap(find.byIcon(Icons.fullscreen));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // Scoped to the pushed page: the inline map is still mounted underneath.
      final fullscreen = tester.getSize(
        find.descendant(
          of: find.byType(FullscreenMapPage),
          matching: find.byType(FlutterMap),
        ),
      );

      // A Stack sizes to its non-positioned children, and Scaffold hands its body
      // loose constraints — so an unpositioned overlay used to collapse this page
      // to the height of the close button, leaving the map a thin strip.
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(fullscreen, screen);
      expect(fullscreen.height, greaterThan(inline.height));
    });

    testWidgets('no expand affordance without a route', (tester) async {
      await tester.pumpWidget(wrapMap(points: const []));
      await tester.pump();

      expect(find.text('No route data available'), findsOneWidget);
      expect(find.byIcon(Icons.fullscreen), findsNothing);
    });

    // The close button's position is purely geometric: no unit test can see it,
    // and the previous layout passed every other assertion here while sitting
    // visibly — and variably — inside the right edge.
    //
    // The cause was two flex-1 children in one Row. The title's Flexible is
    // loose, so it left part of its half unclaimed, and the Row's default
    // start alignment placed that slack to the RIGHT of the button. The longer
    // the title, the less slack, so the bug was worst with a short one.
    for (final testCase in const [
      ('a long title', 'A Very Long Morning Ride Through The Hills'),
      ('a short title', 'Trip'),
      ('no title', null),
    ]) {
      testWidgets('the close button stays at the right edge with '
          '${testCase.$1}', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: FullscreenMapPage(
              routePoints: [
                RoutePoint(
                  latitude: 46.05,
                  longitude: 14.50,
                  altitude: 290,
                  speed: 10,
                  timestamp: DateTime(2026, 8, 3, 9),
                ),
                RoutePoint(
                  latitude: 46.06,
                  longitude: 14.51,
                  altitude: 300,
                  speed: 12,
                  timestamp: DateTime(2026, 8, 3, 9, 1),
                ),
              ],
              title: testCase.$2,
            ),
          ),
        );
        await tester.pump();

        final closeButton = find.ancestor(
          of: find.byIcon(Icons.close),
          matching: find.byType(FloatingActionButton),
        );
        final screenWidth =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;

        expect(
          tester.getTopRight(closeButton).dx,
          closeTo(screenWidth - 8, 2),
          reason: 'it should sit 8pt from the edge regardless of the title',
        );
      });
    }
  });

  group('RideListPage Widget', () {
    /// The page reads RecordRideProvider (unfinished-ride banner) and
    /// SyncProvider (post-delete / post-recording upload) too, so all three have
    /// to be in scope. SyncProvider has no bound user here, so sync() no-ops.
    Widget wrap(MockRideListProvider listProvider, {SyncProvider? sync}) {
      return MaterialApp(
        theme: AppTheme.darkTheme,
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<RideListProvider>.value(value: listProvider),
            // .value for an injected instance: the test owns its disposal.
            if (sync != null)
              ChangeNotifierProvider<SyncProvider>.value(value: sync)
            else
              ChangeNotifierProvider<SyncProvider>(
                create: (_) =>
                    SyncProvider(MockRideRepository(), observeLifecycle: false),
              ),
            ChangeNotifierProvider<RecordRideProvider>(
              create: (_) => RecordRideProvider(
                saveRide: SaveRide(MockRideRepository()),
                locationService: MockLocationService(),
                screenWakeService: MockScreenWakeService(),
                activeRideStore: MockActiveRideLocalDataSource(),
                observeLifecycle: false,
              ),
            ),
          ],
          child: const RideListPage(),
        ),
      );
    }

    testWidgets('a sign-in reaches the list without a pull-to-refresh',
        (tester) async {
      // The reported bug: signing in on a fresh device fetched the account's
      // rides, but nothing told the list, so it stayed empty until the user
      // pulled to refresh.
      final listProvider = MockRideListProvider();
      final repo = MockRideRepository();
      final sync = SyncProvider(repo, observeLifecycle: false);
      addTearDown(sync.dispose);

      await tester.pumpWidget(wrap(listProvider, sync: sync));
      await tester.pumpAndSettle();
      expect(find.text('No rides yet'), findsOneWidget);

      // What the account's first fetch returns.
      repo.nextSyncOutcome = const SyncOutcome(pushed: 1);
      listProvider.stagedRides = [
        _summary(id: 'pulled-1', name: 'Server Ride'),
      ];

      await sync.onSignedIn('user-1');
      await tester.pumpAndSettle();

      // ...and the page shows it on its own.
      expect(find.text('Server Ride'), findsOneWidget);
      expect(find.text('No rides yet'), findsNothing);
    });

    testWidgets('shows empty state when no rides', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(MockRideListProvider()));
      await tester.pumpAndSettle();

      expect(find.text('No rides yet'), findsOneWidget);
      expect(find.text('Start Ride'), findsOneWidget);
    });

    testWidgets('empty state is still pull-to-refreshable', (tester) async {
      // A second device starts with zero local rides, so the empty state must
      // offer a way to pull them from the server.
      await tester.pumpWidget(wrap(MockRideListProvider()));
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsOneWidget);
    });

    testWidgets('shows a pending-upload banner and a cloud-off badge',
        (tester) async {
      final listProvider = MockRideListProvider()
        ..setRides([
          _summary(
            id: 'pending-1',
            name: 'Unsynced Ride',
            isPendingUpload: true,
          ),
        ]);

      await tester.pumpWidget(wrap(listProvider));
      await tester.pumpAndSettle();

      expect(find.text('1 ride not uploaded yet'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    });

    testWidgets('swiping a card asks before deleting, and Cancel keeps it',
        (tester) async {
      final listProvider = MockRideListProvider()..setRides([_sampleRide()]);

      await tester.pumpWidget(wrap(listProvider));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(RideCard), const Offset(-500, 0));
      await tester.pumpAndSettle();

      expect(find.text('Delete ride?'), findsOneWidget);
      expect(listProvider.deletedIds, isEmpty);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Delete ride?'), findsNothing);
      expect(listProvider.deletedIds, isEmpty);
      expect(find.text('Morning Ride'), findsOneWidget);
    });

    testWidgets('confirming the dialog deletes the ride', (tester) async {
      final listProvider = MockRideListProvider()..setRides([_sampleRide()]);

      await tester.pumpWidget(wrap(listProvider));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(RideCard), const Offset(-500, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(listProvider.deletedIds, ['ride-1']);
      expect(find.text('Morning Ride'), findsNothing);
    });

    testWidgets('shows no pending banner once rides are uploaded', (tester) async {
      final listProvider = MockRideListProvider()
        ..setRides([_summary(id: 'synced-1', name: 'Synced Ride')]);

      await tester.pumpWidget(wrap(listProvider));
      await tester.pumpAndSettle();

      expect(find.textContaining('not uploaded yet'), findsNothing);
      expect(find.byIcon(Icons.cloud_off), findsNothing);
    });
  });

  group('RecordRidePage location gate', () {
    late MockLocationService location;

    setUp(() {
      // The page resolves LocationService through get_it, so the locator has to
      // hand it the mock rather than the real geolocator-backed impl.
      location = MockLocationService();
      if (sl.isRegistered<LocationService>()) {
        sl.unregister<LocationService>();
      }
      sl.registerSingleton<LocationService>(location);
      addTearDown(() => sl.unregister<LocationService>());

      final original = HttpOverrides.current;
      HttpOverrides.global = _TransparentTileHttpOverrides();
      addTearDown(() => HttpOverrides.global = original);
    });

    Widget wrap() {
      return MaterialApp(
        theme: AppTheme.darkTheme,
        home: ChangeNotifierProvider<RecordRideProvider>(
          create: (_) => RecordRideProvider(
            saveRide: SaveRide(MockRideRepository()),
            locationService: location,
            screenWakeService: MockScreenWakeService(),
            activeRideStore: MockActiveRideLocalDataSource(),
            observeLifecycle: false,
          ),
          child: const RecordRidePage(),
        ),
      );
    }

    testWidgets('holds the map and Start Ride back until a fix arrives',
        (tester) async {
      final fix = Completer<Position>();
      location.positionOverride = fix.future;

      await tester.pumpWidget(wrap());
      await tester.pump();

      // The whole point of the change: no map to mislead the rider, and no
      // button to start recording from an unknown position.
      expect(find.text('Getting your location…'), findsOneWidget);
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.text('Start Ride'), findsNothing);

      fix.complete(testPosition(latitude: 46.05, longitude: 14.50));
      await tester.pumpAndSettle();

      expect(find.text('Getting your location…'), findsNothing);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Start Ride'), findsOneWidget);
    });

    testWidgets('opens the map on the rider, not the fallback', (tester) async {
      location.currentPosition = testPosition(latitude: 51.5074, longitude: -0.1278); // London

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.options.initialCenter.latitude, closeTo(51.5074, 0.0001));
      expect(map.options.initialCenter.longitude, closeTo(-0.1278, 0.0001));
    });

    testWidgets('a permission denial offers a way to grant it, not a map',
        (tester) async {
      location = MockLocationService(
        throwOnPermissions: const LocationException(
          'Location access is required to record a ride.',
          reason: LocationFailure.permissionDenied,
        ),
      );
      sl.unregister<LocationService>();
      sl.registerSingleton<LocationService>(location);

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      expect(find.text('Having trouble getting your location'), findsOneWidget);
      expect(find.text('Allow location access'), findsOneWidget);
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.text('Start Ride'), findsNothing);

      // Tapping re-prompts rather than sending the rider to system settings —
      // the permission is denied, not permanently denied.
      final before = location.permissionCallCount;
      await tester.tap(find.text('Allow location access'));
      await tester.pumpAndSettle();
      expect(location.permissionCallCount, greaterThan(before));
      expect(location.openedSettingsFor, isEmpty);
    });

    testWidgets('a permanent denial sends the rider to system settings',
        (tester) async {
      location = MockLocationService(
        throwOnPermissions: const LocationException(
          'Location access is permanently denied.',
          reason: LocationFailure.permissionDeniedForever,
        ),
      );
      sl.unregister<LocationService>();
      sl.registerSingleton<LocationService>(location);

      await tester.pumpWidget(wrap());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();

      expect(location.openedSettingsFor,
          contains(LocationFailure.permissionDeniedForever));
    });

    testWidgets('a ride already recording is never gated', (tester) async {
      // Resuming a recovered ride pushes this page mid-recording; blocking on a
      // fresh fix there would stall an active ride.
      location.currentPosition = testPosition(latitude: 46.05, longitude: 14.50);
      final provider = RecordRideProvider(
        saveRide: SaveRide(MockRideRepository()),
        locationService: location,
        screenWakeService: MockScreenWakeService(),
        activeRideStore: MockActiveRideLocalDataSource(),
        observeLifecycle: false,
      );
      await provider.startRecording();
      addTearDown(provider.dispose);

      // Nothing can resolve from here on, so a gate would hang forever.
      location.positionOverride = Completer<Position>().future;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: ChangeNotifierProvider<RecordRideProvider>.value(
            value: provider,
            child: const RecordRidePage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text('Stop Ride'), findsOneWidget);

      // The provider's 1s tick runs until the ride ends, and the binding fails
      // any test that leaves a timer pending. runAsync: stopRecording awaits
      // real stream teardown, which never completes on the fake clock.
      await tester.runAsync(() => provider.stopRecording());
    });
  });
}
