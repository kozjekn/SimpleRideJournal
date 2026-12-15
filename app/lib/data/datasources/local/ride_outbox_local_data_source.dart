import 'package:hive/hive.dart';
import 'package:ride_journal/core/error/exceptions.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_op.dart';

/// A ride waiting to be uploaded, plus the bookkeeping that keeps one bad entry
/// from blocking everything behind it.
class OutboxEntry {
  final RideModel ride;
  final int attempts;
  final String? lastError;

  /// Set once the server has refused this ride in a way retrying cannot fix.
  final DateTime? rejectedAt;

  final DateTime enqueuedAt;

  const OutboxEntry({
    required this.ride,
    this.attempts = 0,
    this.lastError,
    this.rejectedAt,
    required this.enqueuedAt,
  });

  bool get isRejected => rejectedAt != null;

  factory OutboxEntry.fromMap(Map<dynamic, dynamic> map) => OutboxEntry(
    ride: RideModel.fromMap(map['ride'] as Map<dynamic, dynamic>),
    attempts: (map['attempts'] as num?)?.toInt() ?? 0,
    lastError: map['lastError'] as String?,
    rejectedAt: map['rejectedAt'] != null
        ? DateTime.fromMillisecondsSinceEpoch((map['rejectedAt'] as num).toInt())
        : null,
    enqueuedAt: map['enqueuedAt'] != null
        ? DateTime.fromMillisecondsSinceEpoch((map['enqueuedAt'] as num).toInt())
        : DateTime.now(),
  );

  Map<String, dynamic> toMap() => {
    'ride': ride.toMap(),
    'attempts': attempts,
    'lastError': lastError,
    'rejectedAt': rejectedAt?.millisecondsSinceEpoch,
    'enqueuedAt': enqueuedAt.millisecondsSinceEpoch,
  };

  OutboxEntry copyWith({
    RideModel? ride,
    int? attempts,
    String? lastError,
    DateTime? rejectedAt,
    bool clearRejected = false,
  }) => OutboxEntry(
    ride: ride ?? this.ride,
    attempts: attempts ?? this.attempts,
    lastError: lastError ?? this.lastError,
    rejectedAt: clearRejected ? null : (rejectedAt ?? this.rejectedAt),
    enqueuedAt: enqueuedAt,
  );
}

/// Rides recorded on this device that the server has not accepted, and edits to
/// server-side rides that have not reached it yet.
///
/// This is the only place an unsynced ride exists — there is no server copy to
/// fall back on — so every write here has to succeed before the caller reports
/// success to the user.
abstract class RideOutboxLocalDataSource {
  /// Oldest change first, so a partial push still makes forward progress.
  Future<List<OutboxEntry>> getRides();
  Future<OutboxEntry?> getRide(String id);

  /// Upserts, preserving attempt count and rejection state for an id already
  /// queued — editing a ride must not silently un-quarantine it.
  Future<void> putRide(RideModel ride);

  /// Returns whether the ride was actually there.
  Future<bool> removeRide(String id);

  Future<void> bumpAttempts(String id, {required String lastError});
  Future<void> markRejected(String id, {required String reason});
  Future<void> clearRejected(String id);

  Future<void> enqueueOp(RideOp op);

  /// Insertion order, which is the order the user made the changes in.
  Future<List<RideOp>> getOps();
  Future<void> removeOp(int opId);
  Future<void> removeOpsFor(String rideId);

  Future<void> clear();
}

class RideOutboxLocalDataSourceImpl implements RideOutboxLocalDataSource {
  static const String ridesBoxName = 'outbox_rides';
  static const String opsBoxName = 'outbox_ops';

  final Box<dynamic> _ridesBox;

  /// Keyed by Hive's auto-increment int, so insertion order comes for free —
  /// and it has to, because ops must replay in the order they were made
  /// (rename, rename, delete).
  final Box<dynamic> _opsBox;

  RideOutboxLocalDataSourceImpl(this._ridesBox, this._opsBox);

  @override
  Future<List<OutboxEntry>> getRides() async {
    try {
      final entries = _ridesBox.values
          .whereType<Map<dynamic, dynamic>>()
          .map(OutboxEntry.fromMap)
          .toList();
      entries.sort((a, b) => a.enqueuedAt.compareTo(b.enqueuedAt));
      return entries;
    } catch (e) {
      throw DatabaseException('Failed to read the ride outbox: $e');
    }
  }

  @override
  Future<OutboxEntry?> getRide(String id) async {
    try {
      final raw = _ridesBox.get(id);
      if (raw is! Map<dynamic, dynamic>) return null;
      return OutboxEntry.fromMap(raw);
    } catch (e) {
      throw DatabaseException('Failed to read outbox ride $id: $e');
    }
  }

  @override
  Future<void> putRide(RideModel ride) async {
    try {
      final existing = await getRide(ride.id);
      final entry = existing == null
          ? OutboxEntry(ride: ride, enqueuedAt: DateTime.now())
          // Keeps the queue position and the failure history: editing the name
          // of a ride the server keeps refusing should not send it to the back
          // of the queue, nor make it look like a fresh first attempt.
          : existing.copyWith(ride: ride);
      await _ridesBox.put(ride.id, entry.toMap());
    } catch (e) {
      throw DatabaseException('Failed to queue ride ${ride.id}: $e');
    }
  }

  @override
  Future<bool> removeRide(String id) async {
    try {
      if (!_ridesBox.containsKey(id)) return false;
      await _ridesBox.delete(id);
      return true;
    } catch (e) {
      throw DatabaseException('Failed to remove outbox ride $id: $e');
    }
  }

  @override
  Future<void> bumpAttempts(String id, {required String lastError}) async {
    final existing = await getRide(id);
    if (existing == null) return;
    await _ridesBox.put(
      id,
      existing
          .copyWith(attempts: existing.attempts + 1, lastError: lastError)
          .toMap(),
    );
  }

  @override
  Future<void> markRejected(String id, {required String reason}) async {
    final existing = await getRide(id);
    if (existing == null) return;
    await _ridesBox.put(
      id,
      existing
          .copyWith(rejectedAt: DateTime.now(), lastError: reason)
          .toMap(),
    );
  }

  @override
  Future<void> clearRejected(String id) async {
    final existing = await getRide(id);
    if (existing == null) return;
    // Attempts reset too, or a ride the user explicitly retried would be
    // skipped again by the attempt cap it had already hit.
    await _ridesBox.put(
      id,
      existing.copyWith(attempts: 0, clearRejected: true).toMap(),
    );
  }

  @override
  Future<void> enqueueOp(RideOp op) async {
    try {
      if (op.kind == RideOpKind.delete) {
        // Renaming something that is about to be deleted is not worth a round
        // trip, and a rename replayed *after* its delete would 404 and be
        // counted as a spurious drop.
        await removeOpsFor(op.rideId);
        await _opsBox.add(op.toMap());
        return;
      }

      final existing = (await getOps()).where(
        (o) => o.kind == RideOpKind.meta && o.rideId == op.rideId,
      );
      if (existing.isEmpty) {
        await _opsBox.add(op.toMap());
        return;
      }

      // Coalesce into the op already queued, so three keystrokes in a rename
      // field stay one PATCH.
      final merged = existing.first.mergedWith(op);
      await _opsBox.put(merged.id, merged.toMap());
    } catch (e) {
      throw DatabaseException('Failed to queue op for ride ${op.rideId}: $e');
    }
  }

  @override
  Future<List<RideOp>> getOps() async {
    try {
      final ops = <RideOp>[];
      // Int keys ascending is insertion order.
      final keys = _opsBox.keys.whereType<int>().toList()..sort();
      for (final key in keys) {
        final raw = _opsBox.get(key);
        if (raw is! Map<dynamic, dynamic>) continue;
        final op = RideOp.fromMap(key, raw);
        // Unreadable entries are skipped, not thrown on: one op written by a
        // future build must not wedge every op queued behind it.
        if (op != null) ops.add(op);
      }
      return ops;
    } catch (e) {
      throw DatabaseException('Failed to read the op queue: $e');
    }
  }

  @override
  Future<void> removeOp(int opId) async => _opsBox.delete(opId);

  @override
  Future<void> removeOpsFor(String rideId) async {
    final doomed = (await getOps())
        .where((o) => o.rideId == rideId)
        .map((o) => o.id!)
        .toList();
    await _opsBox.deleteAll(doomed);
  }

  @override
  Future<void> clear() async {
    await _ridesBox.clear();
    await _opsBox.clear();
  }
}
