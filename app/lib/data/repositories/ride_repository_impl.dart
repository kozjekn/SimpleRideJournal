import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:ride_journal/core/network/api_exceptions.dart';
import 'package:ride_journal/core/utils/route_outline_encoder.dart';
import 'package:ride_journal/data/datasources/local/ride_cache_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/ride_outbox_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/sync_local_data_source.dart';
import 'package:ride_journal/data/datasources/remote/ride_remote_data_source.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_op.dart';
import 'package:ride_journal/data/models/ride_summary_model.dart';
import 'package:ride_journal/domain/entities/paged_result.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/entities/sync_outcome.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

class RideRepositoryImpl implements RideRepository {
  /// Bounds one push run, so a trigger fired as the app backgrounds cannot run
  /// for minutes before the OS suspends it. The next trigger continues from
  /// where this one stopped.
  static const int _maxPushesPerRun = 25;

  /// A transient failure that keeps recurring for one specific ride must not
  /// block the queue head forever.
  static const int _maxPushAttempts = 10;

  final RideOutboxLocalDataSource outbox;
  final RideCacheLocalDataSource cache;
  final RideRemoteDataSource remote;
  final SyncLocalDataSource syncMeta;

  /// Resolves the signed-in user id. Injected as a callback rather than an
  /// AuthRepository dependency, which would point the data layer at auth.
  final Future<String?> Function() currentUserId;

  RideRepositoryImpl({
    required this.outbox,
    required this.cache,
    required this.remote,
    required this.syncMeta,
    required this.currentUserId,
  });

  Future<SyncOutcome>? _inFlight;

  // ── Reads ────────────────────────────────────────────────────────────────

  @override
  Future<RidePageResult> getRidePage({
    required int skip,
    required int limit,
    bool rebuildCache = false,
  }) async {
    try {
      final page = await remote.getMyRides(skip: skip, limit: limit);

      // Write-through, so the list still renders with no connection.
      if (rebuildCache && skip == 0) {
        await cache.replaceSummaries(page.items);
      } else {
        await cache.upsertSummaries(page.items);
      }
      await cache.trimSummaries();

      return RidePageResult(
        page: await _applyPendingOps(page.map((m) => m.toEntity())),
        source: RideSource.server,
      );
    } on ApiException catch (e) {
      // Offline, or the server is down. Only page 0 can be served from the
      // cache: a cached "page 2" cannot be aligned with a server offset that was
      // never received, so serving one would duplicate or skip rows.
      if (skip != 0) {
        return RidePageResult(
          page: const PagedResult.empty(),
          source: RideSource.cache,
          error: e.message,
        );
      }

      final cached = await cache.getSummaries();
      return RidePageResult(
        page: await _applyPendingOps(
          PagedResult(
            items: cached.map((m) => m.toEntity()).toList(),
            // There are no further pages offline. A refresh restores paging once
            // the network is back.
            hasMore: false,
          ),
        ),
        source: RideSource.cache,
        error: e.message,
      );
    }
  }

  /// Re-applies queued edits on top of whatever the server returned.
  ///
  /// Without this an optimistic rename visibly reverts: the row was renamed
  /// locally, the change has not reached the server, and this fetch brings back
  /// the old name a moment later.
  Future<PagedResult<RideSummary>> _applyPendingOps(
    PagedResult<RideSummary> page,
  ) async {
    final ops = await outbox.getOps();
    if (ops.isEmpty) return page;

    final deleted = ops
        .where((o) => o.kind == RideOpKind.delete)
        .map((o) => o.rideId)
        .toSet();

    final meta = <String, RideOp>{};
    for (final op in ops.where((o) => o.kind == RideOpKind.meta)) {
      meta[op.rideId] = meta[op.rideId]?.mergedWith(op) ?? op;
    }

    return PagedResult(
      items: [
        for (final row in page.items)
          // A queued delete hides the row even though the server still has it.
          if (!deleted.contains(row.id))
            row.copyWith(
              name: meta[row.id]?.name,
              visibility: meta[row.id]?.visibility,
            ),
      ],
      // Deliberately not recomputed: hasMore describes the server's list, and a
      // page entirely hidden by queued deletes still has more behind it.
      hasMore: page.hasMore,
    );
  }

  @override
  Future<List<RideSummary>> getOutboxRides() async {
    final entries = await outbox.getRides();

    final rows = entries.map((entry) {
      final summary = entry.ride.toSummary(
        isPendingUpload: true,
        uploadError: entry.isRejected ? entry.lastError : null,
      );

      // The server has not evaluated this ride, so there is no outline to
      // fetch — but the track is right here. Derived once per read rather than
      // per scroll frame, which is the difference between a thumbnail and a
      // stutter.
      return summary.copyWith(
        routeOutline: RouteOutlineEncoder.fromRoutePoints(
          entry.ride.routePoints,
        ),
      );
    }).toList();

    rows.sort((a, b) => b.startTime.compareTo(a.startTime));
    return rows;
  }

  @override
  Future<RideDetailResult> getRideDetail(String id) async {
    // An outbox ride exists nowhere else, so there is no server copy to prefer.
    final pending = await outbox.getRide(id);
    if (pending != null) {
      return RideDetailResult(
        ride: pending.ride.toEntity(),
        source: RideSource.outbox,
      );
    }

    try {
      final fresh = await remote.getRideById(id);
      if (fresh == null) {
        // Gone server-side — another device deleted it. Drop the stale copies
        // and any queued op targeting it, so the app stops offering a ride that
        // is not there.
        await cache.removeSummary(id);
        await cache.removeDetail(id);
        await outbox.removeOpsFor(id);
        return const RideDetailResult(ride: null, source: RideSource.server);
      }

      await cache.putDetail(fresh);
      await cache.trimDetails();
      return RideDetailResult(
        ride: await _applyPendingOpsToRide(fresh.toEntity()),
        source: RideSource.server,
      );
    } on ApiException catch (e) {
      final cached = await cache.getDetail(id);
      return RideDetailResult(
        ride: cached == null
            ? null
            : await _applyPendingOpsToRide(cached.toEntity()),
        source: RideSource.cache,
        error: e.message,
      );
    }
  }

  Future<Ride?> _applyPendingOpsToRide(Ride ride) async {
    final ops = (await outbox.getOps()).where((o) => o.rideId == ride.id);
    if (ops.isEmpty) return ride;

    // A ride with a queued delete is already gone as far as the user is
    // concerned, even though the server has not been told yet.
    if (ops.any((o) => o.kind == RideOpKind.delete)) return null;

    var result = ride;
    for (final op in ops) {
      result = result.copyWith(name: op.name, visibility: op.visibility);
    }
    return result;
  }

  // ── Writes ───────────────────────────────────────────────────────────────

  @override
  Future<void> saveRide(Ride ride) async {
    // The outbox write must succeed: this is the only copy of a ride recorded
    // with no connection.
    await outbox.putRide(
      RideModel.fromEntity(ride.copyWith(updatedAt: DateTime.now())),
    );

    // Best effort. A failure leaves the ride queued, so any later trigger
    // retries it.
    unawaited(_pushBestEffort());
  }

  @override
  Future<void> updateRideMeta(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) async {
    final pending = await outbox.getRide(id);
    if (pending != null) {
      // Edited in place: the upload has not happened, so there is no server row
      // for a queued op to target.
      await outbox.putRide(
        RideModel.fromEntity(
          pending.ride.toEntity().copyWith(
            name: name,
            visibility: visibility,
            updatedAt: DateTime.now(),
          ),
        ),
      );
      unawaited(_pushBestEffort());
      return;
    }

    await outbox.enqueueOp(
      RideOp.meta(rideId: id, name: name, visibility: visibility),
    );
    // The caches are patched as well as the op being queued, so the change
    // survives a cold start before the op has replayed.
    await cache.patchSummary(id, name: name, visibility: visibility);
    await cache.patchDetail(id, name: name, visibility: visibility);
    unawaited(_pushBestEffort());
  }

  @override
  Future<void> deleteRide(String id) async {
    // An outbox ride has never reached the server, so queuing a delete for an id
    // the server has never seen would 404 on every replay, forever.
    if (await outbox.removeRide(id)) {
      await outbox.removeOpsFor(id);
      return;
    }

    // Queue the op *before* clearing the caches, so a crash between the two
    // still leaves something to retry from.
    await outbox.enqueueOp(RideOp.delete(id));
    await cache.removeSummary(id);
    await cache.removeDetail(id);
    unawaited(_pushBestEffort());
  }

  @override
  Future<void> retryRejected(String id) async => outbox.clearRejected(id);

  // ── Push ─────────────────────────────────────────────────────────────────

  Future<void> _pushBestEffort() async {
    try {
      final outcome = await pushOutbox();
      if (!outcome.succeeded) {
        debugPrint('Background push did not complete: ${outcome.error}');
      }
    } catch (e) {
      debugPrint('Background push threw: $e');
    }
  }

  @override
  Future<SyncOutcome> pushOutbox() {
    // Single-flight. Several triggers can fire at once (save, app resume,
    // reconnect, pull-to-refresh), and overlapping runs would upload the same
    // ride twice and race on removing it from the outbox.
    final existing = _inFlight;
    if (existing != null) return existing;

    final run = _pushImpl().whenComplete(() => _inFlight = null);
    _inFlight = run;
    return run;
  }

  Future<SyncOutcome> _pushImpl() async {
    final userId = await currentUserId();
    if (userId == null) return const SyncOutcome.failed('Not signed in.');

    final owner = await syncMeta.getRidesOwnerUserId();
    if (owner != userId) {
      // Refuse rather than upload rides that may belong to another account.
      return const SyncOutcome.failed(
        'Local rides are not bound to the signed-in account.',
      );
    }

    var pushed = 0;
    var opsApplied = 0;
    var opsDropped = 0;
    var rejected = 0;

    try {
      // 1. Ops first. Deletes are cheap, and getting them out ahead of a
      //    possibly slow multi-megabyte upload means a row the user removed
      //    stops coming back from the server as soon as possible.
      for (final op in await outbox.getOps()) {
        try {
          switch (op.kind) {
            case RideOpKind.delete:
              await remote.deleteRide(op.rideId);
            case RideOpKind.meta:
              final stored = await remote.patchRide(
                op.rideId,
                name: op.name,
                visibility: op.visibility,
              );
              // Replace the optimistic local copy with what was actually
              // stored, so any server-side normalisation shows up.
              await cache.putDetail(stored);
              await cache.upsertSummary(
                RideSummaryModel.fromEntity(stored.toSummary()),
              );
          }
          await outbox.removeOp(op.id!);
          opsApplied++;
        } on ApiException catch (e) {
          if (e.statusCode == 404 || e.statusCode == 403) {
            // Already gone, or never ours. Nothing left to retry.
            await outbox.removeOp(op.id!);
            opsDropped++;
          } else {
            // Includes 401: ApiClient has already tried refresh-and-replay and
            // lost, so every remaining call would 401 too. Abort rather than
            // burn a doomed request per queued item.
            rethrow;
          }
        }
      }

      // 2. Upload rides, oldest change first so a partial run still makes
      //    forward progress. One request per ride: POST /api/rides is idempotent
      //    on the client-generated id, so a retry after an ambiguous timeout
      //    converges rather than duplicating.
      final queued = await outbox.getRides();
      for (final entry in queued.take(_maxPushesPerRun)) {
        if (entry.isRejected || entry.attempts >= _maxPushAttempts) continue;

        try {
          final stored = await remote.createRide(entry.ride);

          // The user may have deleted this ride while the request was in flight.
          // It is on the server now, so dropping the outbox row is not enough —
          // the server copy has to go too, or it reappears on the next fetch.
          if (await outbox.getRide(entry.ride.id) == null) {
            await outbox.enqueueOp(RideOp.delete(entry.ride.id));
            continue;
          }

          await outbox.removeRide(entry.ride.id);
          // Seed the caches from the response, so the row does not blink out of
          // the list between acceptance and the next page fetch.
          await cache.upsertSummary(
            RideSummaryModel.fromEntity(stored.toSummary()),
          );
          await cache.putDetail(stored);
          pushed++;
        } on ApiException catch (e) {
          if (_isPermanent(e)) {
            // Re-sending byte-identical content will never succeed. Quarantine
            // and report it, rather than spinning on every trigger forever.
            await outbox.markRejected(entry.ride.id, reason: e.message);
            rejected++;
          } else {
            // Network down, 5xx or 401 — none of which are about this
            // particular ride, so the rest would fail identically.
            await outbox.bumpAttempts(entry.ride.id, lastError: e.message);
            rethrow;
          }
        }
      }

      await syncMeta.saveLastPushAt(userId, DateTime.now());
      return SyncOutcome(
        pushed: pushed,
        opsApplied: opsApplied,
        opsDropped: opsDropped,
        rejected: rejected,
      );
    } on ApiException catch (e) {
      return SyncOutcome(
        pushed: pushed,
        opsApplied: opsApplied,
        opsDropped: opsDropped,
        rejected: rejected,
        error: e.message,
      );
    } catch (e) {
      return SyncOutcome(
        pushed: pushed,
        opsApplied: opsApplied,
        opsDropped: opsDropped,
        rejected: rejected,
        error: e.toString(),
      );
    }
  }

  /// 400/413/422 are the server saying "this content is wrong", not "try later".
  ///
  /// 413 in particular means the reverse proxy's body limit is below a long
  /// ride's payload — nginx defaults to 1 MB and a 3 h ride is ~1.6 MB. Retrying
  /// cannot fix any of them, and retrying forever hides the problem.
  static bool _isPermanent(ApiException e) =>
      e.statusCode == 400 || e.statusCode == 413 || e.statusCode == 422;

  // ── Lifecycle ────────────────────────────────────────────────────────────

  @override
  Future<int> pendingRideCount() async => (await outbox.getRides()).length;

  @override
  Future<SyncStatus> syncStatus() async {
    final owner = await syncMeta.getRidesOwnerUserId();
    final entries = await outbox.getRides();

    return SyncStatus(
      outboxRideIds: entries.map((e) => e.ride.id).toList(),
      rejectedRideIds:
          entries.where((e) => e.isRejected).map((e) => e.ride.id).toList(),
      queuedOpCount: (await outbox.getOps()).length,
      cachedSummaryCount: (await cache.getSummaries()).length,
      cachedDetailCount: 0,
      lastPushAt: owner == null ? null : await syncMeta.getLastPushAt(owner),
      ridesOwnerUserId: owner,
    );
  }

  @override
  Future<void> bindToUser(String userId) async {
    final stored = await syncMeta.getRidesOwnerUserId();
    if (stored == userId) return;

    // Covers both a normal account switch and the crash case where sign-out
    // never ran: a non-empty store with no owner marker cannot be proven to
    // belong to this user, so it is not kept.
    await outbox.clear();
    await cache.clear();
    if (stored != null) await syncMeta.clearLastPushAt(stored);
    await syncMeta.clearLastPushAt(userId);
    await syncMeta.saveRidesOwnerUserId(userId);
  }

  @override
  Future<void> clearCaches() async => cache.clear();

  @override
  Future<void> clearAll() async {
    await outbox.clear();
    await cache.clear();
    await syncMeta.clear();
  }

  // ── Sharing ──────────────────────────────────────────────────────────────

  @override
  Future<String> createShareLink(String rideId) async {
    final link = await remote.createShareLink(rideId);
    return link.url;
  }

  @override
  Future<void> revokeShareLink(String rideId) => remote.revokeShareLink(rideId);

  @override
  Future<Ride?> getSharedRide(String token) async =>
      (await remote.getSharedRide(token))?.toEntity();
}
