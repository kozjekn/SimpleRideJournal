/// Result of one attempt to drain the outbox.
///
/// There is no `pulled` count and no cursor: nothing is pulled any more. The
/// ride list is fetched from the server on demand rather than mirrored into
/// local storage, so the only direction left is up.
class SyncOutcome {
  /// Rides the server accepted, which therefore left the outbox.
  final int pushed;

  /// Queued renames, visibility changes and deletes that were replayed.
  final int opsApplied;

  /// Ops dropped because the ride was already gone or was never ours. Not
  /// failures — there is nothing left to retry.
  final int opsDropped;

  /// Rides the server refused permanently. Surfaced so the user is told, rather
  /// than left with a row that silently never uploads.
  final int rejected;

  final String? error;

  const SyncOutcome({
    this.pushed = 0,
    this.opsApplied = 0,
    this.opsDropped = 0,
    this.rejected = 0,
    this.error,
  });

  const SyncOutcome.failed(String message) : this(error: message);

  bool get succeeded => error == null;

  bool get didAnything =>
      pushed > 0 || opsApplied > 0 || opsDropped > 0 || rejected > 0;
}

/// What the outbox still has to do, for the diagnostics screen.
class SyncStatus {
  final List<String> outboxRideIds;
  final List<String> rejectedRideIds;
  final int queuedOpCount;
  final int cachedSummaryCount;
  final int cachedDetailCount;
  final DateTime? lastPushAt;
  final String? ridesOwnerUserId;

  const SyncStatus({
    this.outboxRideIds = const [],
    this.rejectedRideIds = const [],
    this.queuedOpCount = 0,
    this.cachedSummaryCount = 0,
    this.cachedDetailCount = 0,
    this.lastPushAt,
    this.ridesOwnerUserId,
  });
}
