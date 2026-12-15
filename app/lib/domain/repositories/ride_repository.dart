import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/entities/sync_outcome.dart';

abstract class RideRepository {
  /// One page of the signed-in user's server-side rides, with any queued edits
  /// re-applied on top.
  ///
  /// [skip] and [limit] address the *server* list only. Rides still in the
  /// outbox are pinned by the caller and are deliberately not counted here — an
  /// offset computed over a mixed list skips a page of real rides every time.
  ///
  /// [rebuildCache] is pull-to-refresh: it rebuilds the cache from this page, so
  /// a ride deleted on another device stops appearing offline. A plain paging
  /// read only upserts, or scrolling back to the top would demolish everything
  /// the user had already cached.
  Future<RidePageResult> getRidePage({
    required int skip,
    required int limit,
    bool rebuildCache = false,
  });

  /// Rides recorded on this device that the server has not accepted, newest
  /// first.
  Future<List<RideSummary>> getOutboxRides();

  /// The full ride with its track. Outbox first — an unaccepted ride exists
  /// nowhere else — then the server, then the cache.
  Future<RideDetailResult> getRideDetail(String id);

  /// Queues a newly recorded ride and attempts to push it.
  ///
  /// The local write must succeed: until the server accepts it, this is the only
  /// copy of the ride.
  Future<void> saveRide(Ride ride);

  /// Renames a ride or changes its visibility.
  ///
  /// Edits an outbox ride in place; for a server-side ride, queues the change and
  /// applies it to the cache optimistically so it survives a cold start.
  Future<void> updateRideMeta(
    String id, {
    String? name,
    RideVisibility? visibility,
  });

  Future<void> deleteRide(String id);

  /// Clears the quarantine on a permanently-rejected ride so the next push tries
  /// it again.
  Future<void> retryRejected(String id);

  /// Drains the outbox: replays queued edits, then uploads rides.
  /// Single-flight — concurrent callers share one run.
  Future<SyncOutcome> pushOutbox();

  Future<int> pendingRideCount();

  Future<SyncStatus> syncStatus();

  /// Associates local ride data with [userId], clearing it first if it belonged
  /// to someone else. Must be called on every authentication.
  Future<void> bindToUser(String userId);

  /// Drops the disposable caches and keeps the outbox. Safe at any time.
  Future<void> clearCaches();

  /// Wipes everything, outbox included. Sign-out only.
  Future<void> clearAll();

  /// Issues (or re-reads) the ride's public share link.
  Future<String> createShareLink(String rideId);

  Future<void> revokeShareLink(String rideId);

  /// Reads a ride by share token, unauthenticated. Null when the link is unknown
  /// or has been revoked.
  Future<Ride?> getSharedRide(String token);
}
