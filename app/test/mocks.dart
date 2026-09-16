import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ride_journal/core/error/exceptions.dart';
import 'package:ride_journal/core/services/location_capabilities.dart';
import 'package:ride_journal/core/services/location_service.dart';
import 'package:ride_journal/core/services/screen_wake_service.dart';
import 'package:ride_journal/data/datasources/local/active_ride_local_data_source.dart';
import 'package:ride_journal/domain/entities/paged_result.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/entities/route_point.dart';
import 'package:ride_journal/domain/entities/sync_outcome.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';
import 'package:ride_journal/presentation/providers/ride_list_provider.dart';

/// In-memory stand-in with the two stores the real repository has: an outbox of
/// rides the server has not accepted, and a server side it pages over.
class MockRideRepository implements RideRepository {
  final List<Ride> _outbox = [];
  final List<Ride> _server = [];

  /// What [pushOutbox] returns; set it to a failure to exercise error paths.
  SyncOutcome nextSyncOutcome = const SyncOutcome();
  int pushCallCount = 0;
  String? boundUserId;
  bool clearedAll = false;
  bool clearedCaches = false;

  /// Makes every read behave as if the network were down.
  bool offline = false;

  @override
  Future<RidePageResult> getRidePage({
    required int skip,
    required int limit,
    bool rebuildCache = false,
  }) async {
    if (offline) {
      return const RidePageResult(
        page: PagedResult.empty(),
        source: RideSource.cache,
        error: 'No internet connection',
      );
    }

    final sorted = [..._server]
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    final slice = sorted.skip(skip).take(limit).toList();

    return RidePageResult(
      page: PagedResult(
        items: slice.map(RideSummary.fromRide).toList(),
        hasMore: skip + slice.length < sorted.length,
      ),
      source: RideSource.server,
    );
  }

  @override
  Future<List<RideSummary>> getOutboxRides() async => _outbox
      .map((r) => RideSummary.fromRide(r, isPendingUpload: true))
      .toList();

  @override
  Future<RideDetailResult> getRideDetail(String id) async {
    final pending = _outbox.where((r) => r.id == id).firstOrNull;
    if (pending != null) {
      return RideDetailResult(ride: pending, source: RideSource.outbox);
    }
    final stored = _server.where((r) => r.id == id).firstOrNull;
    return RideDetailResult(
      ride: stored,
      source: RideSource.server,
      error: stored == null ? 'Ride not found' : null,
    );
  }

  @override
  Future<void> saveRide(Ride ride) async {
    _outbox.removeWhere((r) => r.id == ride.id);
    _outbox.add(ride);
  }

  @override
  Future<void> updateRideMeta(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    for (final list in [_outbox, _server]) {
      final index = list.indexWhere((r) => r.id == id);
      if (index < 0) continue;
      list[index] = list[index].copyWith(name: name, visibility: visibility);
    }
  }

  @override
  Future<void> deleteRide(String id) async {
    _outbox.removeWhere((r) => r.id == id);
    _server.removeWhere((r) => r.id == id);
  }

  @override
  Future<void> retryRejected(String id) async {}

  @override
  Future<SyncOutcome> pushOutbox() async {
    pushCallCount++;
    if (nextSyncOutcome.succeeded) {
      _server.addAll(_outbox);
      _outbox.clear();
    }
    return nextSyncOutcome;
  }

  @override
  Future<int> pendingRideCount() async => _outbox.length;

  @override
  Future<SyncStatus> syncStatus() async => SyncStatus(
        outboxRideIds: _outbox.map((r) => r.id).toList(),
        ridesOwnerUserId: boundUserId,
      );

  @override
  Future<void> bindToUser(String userId) async {
    if (boundUserId != userId) {
      _outbox.clear();
      _server.clear();
    }
    boundUserId = userId;
  }

  @override
  Future<void> clearCaches() async {
    _server.clear();
    clearedCaches = true;
  }

  @override
  Future<void> clearAll() async {
    _outbox.clear();
    _server.clear();
    clearedAll = true;
  }

  @override
  Future<String> createShareLink(String rideId) async =>
      'https://rides.example/ride/token-$rideId';

  @override
  Future<void> revokeShareLink(String rideId) async {}

  /// Returned by [getSharedRide]; null stands in for a revoked or unknown link.
  Ride? sharedRide;

  @override
  Future<Ride?> getSharedRide(String token) async => sharedRide;

  /// Queues a ride as not-yet-uploaded.
  void addPendingRide(Ride ride) => _outbox.add(ride);

  /// Places a ride on the server side, as if it had already uploaded.
  void addServerRide(Ride ride) => _server.add(ride);

  void clear() {
    _outbox.clear();
    _server.clear();
  }
}

class MockRideListProvider extends ChangeNotifier
    implements RideListProvider {
  List<RideSummary> _rides = [];
  bool _isLoading = false;
  bool _isRefreshing = false;
  final bool _isLoadingMore = false;
  bool _isStale = false;
  bool _hasMore = false;
  String? _error;
  String? _syncError;

  @override
  List<RideSummary> get rides => _rides;

  @override
  bool get isLoading => _isLoading;

  @override
  bool get isRefreshing => _isRefreshing;

  @override
  bool get isLoadingMore => _isLoadingMore;

  @override
  bool get isStale => _isStale;

  @override
  bool get hasMore => _hasMore;

  @override
  String? get error => _error;

  @override
  String? get syncError => _syncError;

  @override
  int get pendingCount =>
      _rides.where((r) => r.isPendingUpload && r.uploadError == null).length;

  @override
  int get rejectedCount => _rides.where((r) => r.uploadError != null).length;

  void setRides(List<RideSummary> rides) {
    _rides = rides;
    notifyListeners();
  }

  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void setStale(bool stale) {
    _isStale = stale;
    notifyListeners();
  }

  void setHasMore(bool hasMore) {
    _hasMore = hasMore;
    notifyListeners();
  }

  void setError(String? error) {
    _error = error;
    notifyListeners();
  }

  void setSyncError(String? error) {
    _syncError = error;
    notifyListeners();
  }

  /// How many times the page asked for a full load.
  int loadCallCount = 0;

  /// How many times it asked for the next page.
  int loadMoreCallCount = 0;

  /// How many times an upload prompted a first-page merge.
  int uploadsCompletedCallCount = 0;

  /// Handed over by the next [load]. Stands in for rides the server returns.
  List<RideSummary>? stagedRides;

  @override
  Future<void> load() async {
    loadCallCount++;
    final staged = stagedRides;
    if (staged != null) {
      _rides = staged;
      stagedRides = null;
      // The staged list is the whole answer, exactly as the real provider sets
      // hasMore from the server's response. Leaving it armed after reset() would
      // keep the trailing page spinner on screen — and an indeterminate spinner
      // never settles, so every pumpAndSettle in the suite would time out.
      _hasMore = false;
    }
    notifyListeners();
  }

  @override
  Future<void> loadMore() async {
    loadMoreCallCount++;
    notifyListeners();
  }

  @override
  Future<void> onUploadsCompleted() async {
    uploadsCompletedCallCount++;
    final staged = stagedRides;
    if (staged != null) {
      _rides = staged;
      stagedRides = null;
    }
    notifyListeners();
  }

  @override
  void reset() {
    _rides = [];
    _hasMore = true;
    _isStale = false;
    notifyListeners();
  }

  @override
  Future<void> refresh() async {
    _isRefreshing = false;
    notifyListeners();
  }

  /// Ids passed to [deleteRide], so tests can assert the confirmation dialog
  /// actually gates the delete.
  final List<String> deletedIds = [];

  @override
  Future<void> deleteRide(String id) async {
    deletedIds.add(id);
    _rides.removeWhere((r) => r.id == id);
    notifyListeners();
  }
}

/// Feeds a scripted position stream so tracking behaviour is testable without a
/// device.
class MockLocationService implements LocationService {
  MockLocationService({
    this.throwOnPermissions,
    LocationCapabilities? capabilities,
  }) : _capabilities = capabilities ??
            const LocationCapabilities(
              tracksWithScreenOff: true,
              hasForegroundService: true,
              canOpenSystemSettings: true,
              platformLabel: 'test',
            );

  final Object? throwOnPermissions;
  final LocationCapabilities _capabilities;

  final StreamController<Position> controller =
      StreamController<Position>.broadcast();

  Position? currentPosition;

  /// Takes precedence over [currentPosition], so a test can hold
  /// getCurrentPosition open and assert on what the UI shows while it waits.
  Future<Position>? positionOverride;
  int permissionCallCount = 0;
  final List<LocationFailure> openedSettingsFor = [];

  @override
  LocationCapabilities get capabilities => _capabilities;

  @override
  Future<void> ensurePermissions() async {
    permissionCallCount++;
    final failure = throwOnPermissions;
    if (failure != null) throw failure;
  }

  @override
  Future<Position> getCurrentPosition({Duration? timeout}) async {
    final pending = positionOverride;
    if (pending != null) return pending;
    final position = currentPosition;
    if (position == null) throw Exception('No position configured');
    return position;
  }

  @override
  Future<void> openSystemSettings(LocationFailure reason) async {
    openedSettingsFor.add(reason);
  }

  @override
  Stream<Position> positionStream() => controller.stream;

  void emit(Position position) => controller.add(position);
  void emitError(Object error) => controller.addError(error);
  Future<void> close() => controller.close();
}

class MockScreenWakeService implements ScreenWakeService {
  MockScreenWakeService({this.acquireResult = true});

  /// Set false to simulate an installed iOS PWA below 18.4, where the request
  /// succeeds but no lock is actually held.
  final bool acquireResult;

  bool held = false;
  int acquireCount = 0;
  int releaseCount = 0;

  @override
  Future<bool> acquire() async {
    acquireCount++;
    held = acquireResult;
    return acquireResult;
  }

  @override
  Future<void> release() async {
    releaseCount++;
    held = false;
  }

  @override
  Future<bool> get isHeld async => held;
}

/// In-memory stand-in for the append-only Hive active-ride store.
class MockActiveRideLocalDataSource implements ActiveRideLocalDataSource {
  final List<List<RoutePoint>> chunks = [];
  String? id;
  String? name;
  DateTime? startTime;
  int clearCount = 0;

  /// Snapshot returned by [load]; set it to simulate a recoverable ride.
  ActiveRideSnapshot? snapshot;

  @override
  Future<void> begin({
    required String id,
    required String name,
    required DateTime startTime,
    int startingChunk = 0,
  }) async {
    this.id = id;
    this.name = name;
    this.startTime = startTime;
    if (startingChunk == 0) chunks.clear();
  }

  @override
  Future<void> appendPoints(List<RoutePoint> points) async {
    if (points.isEmpty) return;
    chunks.add(List.of(points));
  }

  @override
  Future<ActiveRideSnapshot?> load() async => snapshot;

  @override
  Future<void> clear() async {
    clearCount++;
    chunks.clear();
    snapshot = null;
  }

  List<RoutePoint> get allPoints => chunks.expand((c) => c).toList();
}

/// Builds a [Position] with sensible defaults so tests only state what matters.
Position testPosition({
  required double latitude,
  required double longitude,
  double altitude = 100,
  double speed = 10,
  double accuracy = 5,
  DateTime? timestamp,
}) {
  return Position(
    latitude: latitude,
    longitude: longitude,
    timestamp: timestamp ?? DateTime(2026, 8, 3, 12),
    accuracy: accuracy,
    altitude: altitude,
    altitudeAccuracy: 1,
    heading: 0,
    headingAccuracy: 1,
    speed: speed,
    speedAccuracy: 1,
  );
}
