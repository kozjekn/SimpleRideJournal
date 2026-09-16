import 'package:ride_journal/data/models/visibility_codec.dart';
import 'package:ride_journal/domain/entities/ride.dart';

enum RideOpKind { delete, meta }

/// A queued mutation against a ride that already lives on the server.
///
/// Applied optimistically to the caches so the UI is immediately correct, then
/// replayed on the next push. Dropped on 404/403 — the ride is gone, or was
/// never ours, so there is nothing left to retry.
///
/// A persistence detail of the outbox, so it lives in `data` rather than in the
/// domain.
class RideOp {
  /// The outbox's auto-increment key. Null before the op has been stored.
  final int? id;

  final RideOpKind kind;
  final String rideId;
  final String? name;
  final RideVisibility? visibility;
  final DateTime queuedAt;

  const RideOp({
    this.id,
    required this.kind,
    required this.rideId,
    this.name,
    this.visibility,
    required this.queuedAt,
  });

  RideOp.delete(this.rideId, {this.id, DateTime? queuedAt})
      : kind = RideOpKind.delete,
        name = null,
        visibility = null,
        queuedAt = queuedAt ?? DateTime.now();

  RideOp.meta({
    required this.rideId,
    this.name,
    this.visibility,
    this.id,
    DateTime? queuedAt,
  })  : kind = RideOpKind.meta,
        queuedAt = queuedAt ?? DateTime.now();

  /// Returns null for an op this build cannot interpret.
  ///
  /// Skipping rather than throwing matters: the queue is replayed as a unit, and
  /// one unreadable entry written by a future build would otherwise block every
  /// op behind it forever.
  static RideOp? fromMap(int key, Map<dynamic, dynamic> map) {
    final kindName = map['kind'] as String?;
    final kind = RideOpKind.values
        .where((k) => k.name == kindName)
        .firstOrNull;
    if (kind == null) return null;

    final rideId = map['rideId'] as String?;
    if (rideId == null) return null;

    return RideOp(
      id: key,
      kind: kind,
      rideId: rideId,
      name: map['name'] as String?,
      visibility: map['visibility'] == null
          ? null
          : parseVisibility(map['visibility']),
      queuedAt: map['queuedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch((map['queuedAt'] as num).toInt())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
    'kind': kind.name,
    'rideId': rideId,
    'name': name,
    'visibility': visibility?.index,
    'queuedAt': queuedAt.millisecondsSinceEpoch,
  };

  /// Field-wise merge, newest wins.
  ///
  /// Without this, three keystrokes in a rename field become three PATCH
  /// requests, and a rename followed by a visibility change would lose one of
  /// the two depending on which replayed last.
  RideOp mergedWith(RideOp newer) => RideOp(
    id: id,
    kind: kind,
    rideId: rideId,
    name: newer.name ?? name,
    visibility: newer.visibility ?? visibility,
    queuedAt: queuedAt,
  );
}
