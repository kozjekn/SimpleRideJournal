import 'package:ride_journal/core/network/api_exceptions.dart';
import 'package:ride_journal/data/datasources/local/ride_cache_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/ride_outbox_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/sync_local_data_source.dart';
import 'package:ride_journal/data/datasources/remote/ride_remote_data_source.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_op.dart';
import 'package:ride_journal/data/models/ride_summary_model.dart';
import 'package:ride_journal/domain/entities/paged_result.dart';
import 'package:ride_journal/domain/entities/ride.dart';

/// Hand-written rather than generated: these fakes need scripted per-call
/// behaviour (fail once then succeed, run something mid-request), which is
/// exactly what the tests using them are about.
class FakeRideOutbox implements RideOutboxLocalDataSource {
  final Map<String, OutboxEntry> rides = {};
  final Map<int, RideOp> ops = {};
  int _nextOpId = 1;

  @override
  Future<List<OutboxEntry>> getRides() {
    final entries = rides.values.toList()
      ..sort((a, b) => a.enqueuedAt.compareTo(b.enqueuedAt));
    return Future.value(entries);
  }

  @override
  Future<OutboxEntry?> getRide(String id) async => rides[id];

  @override
  Future<void> putRide(RideModel ride) async {
    final existing = rides[ride.id];
    rides[ride.id] = existing == null
        ? OutboxEntry(
            ride: ride,
            // Distinct increasing stamps, so insertion order is deterministic.
            enqueuedAt: DateTime(2026).add(Duration(seconds: rides.length)),
          )
        : existing.copyWith(ride: ride);
  }

  @override
  Future<bool> removeRide(String id) async => rides.remove(id) != null;

  @override
  Future<void> bumpAttempts(String id, {required String lastError}) async {
    final existing = rides[id];
    if (existing == null) return;
    rides[id] = existing.copyWith(
      attempts: existing.attempts + 1,
      lastError: lastError,
    );
  }

  @override
  Future<void> markRejected(String id, {required String reason}) async {
    final existing = rides[id];
    if (existing == null) return;
    rides[id] =
        existing.copyWith(rejectedAt: DateTime(2026), lastError: reason);
  }

  @override
  Future<void> clearRejected(String id) async {
    final existing = rides[id];
    if (existing == null) return;
    rides[id] = existing.copyWith(attempts: 0, clearRejected: true);
  }

  @override
  Future<void> enqueueOp(RideOp op) async {
    if (op.kind == RideOpKind.delete) {
      await removeOpsFor(op.rideId);
      final id = _nextOpId++;
      ops[id] = RideOp(
        id: id,
        kind: op.kind,
        rideId: op.rideId,
        queuedAt: op.queuedAt,
      );
      return;
    }

    final existing = ops.values
        .where((o) => o.kind == RideOpKind.meta && o.rideId == op.rideId)
        .firstOrNull;
    if (existing != null) {
      ops[existing.id!] = existing.mergedWith(op);
      return;
    }

    final id = _nextOpId++;
    ops[id] = RideOp(
      id: id,
      kind: op.kind,
      rideId: op.rideId,
      name: op.name,
      visibility: op.visibility,
      queuedAt: op.queuedAt,
    );
  }

  @override
  Future<List<RideOp>> getOps() async {
    final keys = ops.keys.toList()..sort();
    return keys.map((k) => ops[k]!).toList();
  }

  @override
  Future<void> removeOp(int opId) async => ops.remove(opId);

  @override
  Future<void> removeOpsFor(String rideId) async =>
      ops.removeWhere((_, op) => op.rideId == rideId);

  @override
  Future<void> clear() async {
    rides.clear();
    ops.clear();
  }
}

class FakeRideCache implements RideCacheLocalDataSource {
  final Map<String, RideSummaryModel> summaries = {};
  final Map<String, RideModel> details = {};

  /// Least-recently-touched first. Stands in for the real store's openedAt
  /// stamp, so the LRU trim can be asserted.
  final List<String> accessOrder = [];

  int replaceCallCount = 0;

  @override
  Future<List<RideSummaryModel>> getSummaries() async {
    final rows = summaries.values.toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    return rows;
  }

  @override
  Future<void> upsertSummary(RideSummaryModel row) async =>
      summaries[row.id] = row;

  @override
  Future<void> upsertSummaries(List<RideSummaryModel> rows) async {
    for (final row in rows) {
      summaries[row.id] = row;
    }
  }

  @override
  Future<void> patchSummary(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    final row = summaries[id];
    if (row == null) return;
    summaries[id] = RideSummaryModel.fromEntity(
      row.toEntity().copyWith(name: name, visibility: visibility),
    );
  }

  @override
  Future<void> removeSummary(String id) async => summaries.remove(id);

  @override
  Future<void> replaceSummaries(List<RideSummaryModel> rows) async {
    replaceCallCount++;
    summaries.clear();
    await upsertSummaries(rows);
  }

  @override
  Future<void> trimSummaries({int keep = 300}) async {
    final rows = await getSummaries();
    for (final row in rows.skip(keep)) {
      summaries.remove(row.id);
    }
  }

  @override
  Future<RideModel?> getDetail(String id) async {
    final ride = details[id];
    if (ride != null) {
      accessOrder
        ..remove(id)
        ..add(id);
    }
    return ride;
  }

  @override
  Future<void> putDetail(RideModel ride) async {
    details[ride.id] = ride;
    accessOrder
      ..remove(ride.id)
      ..add(ride.id);
  }

  @override
  Future<void> patchDetail(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    final ride = details[id];
    if (ride == null) return;
    details[id] = RideModel.fromEntity(
      ride.toEntity().copyWith(name: name, visibility: visibility),
    );
  }

  @override
  Future<void> removeDetail(String id) async {
    details.remove(id);
    accessOrder.remove(id);
  }

  @override
  Future<void> trimDetails({int keep = 20}) async {
    while (accessOrder.length > keep) {
      details.remove(accessOrder.removeAt(0));
    }
  }

  @override
  Future<void> clear() async {
    summaries.clear();
    details.clear();
    accessOrder.clear();
  }
}

class FakeRideRemote implements RideRemoteDataSource {
  /// What the server holds, keyed by id.
  final Map<String, RideModel> server = {};

  final List<String> createdIds = [];
  final List<String> deletedIds = [];
  final List<String> patchedIds = [];
  final List<Map<String, int>> pageRequests = [];

  /// Thrown by the next matching call, then cleared — so a test can script
  /// "fail once, then succeed".
  ApiException? failCreateOnce;
  ApiException? failDeleteOnce;
  ApiException? failPatchOnce;

  /// Thrown by every call until cleared — for "stay offline for this whole
  /// scenario", as opposed to the one-shot fields above.
  ApiException? failListWith;
  ApiException? failDetailWith;
  ApiException? failPatchWith;

  /// Runs just before [createRide] returns, so a test can simulate the user
  /// deleting a ride while its upload is in flight.
  Future<void> Function(String rideId)? onCreateInFlight;

  @override
  Future<PagedResult<RideSummaryModel>> getMyRides({
    int skip = 0,
    int limit = 20,
  }) async {
    pageRequests.add({'skip': skip, 'limit': limit});
    final failure = failListWith;
    if (failure != null) throw failure;

    final sorted = server.values.toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    final slice = sorted.skip(skip).take(limit).toList();

    return PagedResult(
      items:
          slice.map((r) => RideSummaryModel.fromEntity(r.toSummary())).toList(),
      hasMore: skip + slice.length < sorted.length,
    );
  }

  @override
  Future<RideModel?> getRideById(String id) async {
    final failure = failDetailWith;
    if (failure != null) throw failure;
    return server[id];
  }

  @override
  Future<RideModel> createRide(RideModel ride) async {
    final failure = failCreateOnce;
    if (failure != null) {
      failCreateOnce = null;
      throw failure;
    }

    createdIds.add(ride.id);
    // Idempotent on the id, exactly as the real endpoint is.
    server[ride.id] = ride;
    await onCreateInFlight?.call(ride.id);
    return ride;
  }

  @override
  Future<RideModel> patchRide(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    final persistent = failPatchWith;
    if (persistent != null) throw persistent;

    final failure = failPatchOnce;
    if (failure != null) {
      failPatchOnce = null;
      throw failure;
    }

    patchedIds.add(id);
    final existing = server[id];
    if (existing == null) throw ApiException('Not found', statusCode: 404);

    final updated = RideModel.fromEntity(
      existing.toEntity().copyWith(name: name, visibility: visibility),
    );
    server[id] = updated;
    return updated;
  }

  @override
  Future<void> deleteRide(String id) async {
    final failure = failDeleteOnce;
    if (failure != null) {
      failDeleteOnce = null;
      throw failure;
    }
    deletedIds.add(id);
    server.remove(id);
  }

  @override
  Future<PagedResult<RideSummaryModel>> getFeed({
    int skip = 0,
    int limit = 20,
  }) async =>
      const PagedResult.empty();

  @override
  Future<PagedResult<RideSummaryModel>> getPublicRides(
    String userId, {
    int skip = 0,
    int limit = 20,
  }) async =>
      const PagedResult.empty();

  @override
  Future<ShareLink> createShareLink(String rideId) async =>
      ShareLink(token: 'tok-$rideId', url: 'https://x/ride/tok-$rideId');

  @override
  Future<void> revokeShareLink(String rideId) async {}

  @override
  Future<RideModel?> getSharedRide(String token) async => null;
}

/// The real SyncLocalDataSource needs a Hive box.
class FakeSyncMeta implements SyncLocalDataSource {
  String? owner;
  final Map<String, DateTime> pushes = {};

  @override
  Future<void> clear() async {
    owner = null;
    pushes.clear();
  }

  @override
  Future<void> clearLastPushAt(String userId) async => pushes.remove(userId);

  @override
  Future<DateTime?> getLastPushAt(String userId) async => pushes[userId];

  @override
  Future<String?> getRidesOwnerUserId() async => owner;

  @override
  Future<void> saveLastPushAt(String userId, DateTime pushedAt) async =>
      pushes[userId] = pushedAt;

  @override
  Future<void> saveRidesOwnerUserId(String userId) async => owner = userId;
}

/// A ride with sensible defaults, so tests only state what matters.
RideModel buildRideModel({
  required String id,
  String name = 'Ride',
  DateTime? startTime,
  RideVisibility visibility = RideVisibility.private_,
}) {
  final start = startTime ?? DateTime(2026, 5, 4, 7);
  return RideModel(
    id: id,
    name: name,
    distanceMeters: 1000,
    duration: const Duration(minutes: 10),
    avgSpeedKmh: 6,
    maxSpeedKmh: 12,
    elevationGainMeters: 0,
    startTime: start,
    endTime: start.add(const Duration(minutes: 10)),
    routePoints: const [],
    visibility: visibility,
    updatedAt: start.add(const Duration(minutes: 10)),
  );
}
