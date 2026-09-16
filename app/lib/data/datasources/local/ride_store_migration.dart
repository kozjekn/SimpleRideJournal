import 'package:flutter/foundation.dart' show debugPrint;
import 'package:hive/hive.dart';
import 'package:ride_journal/data/datasources/local/ride_outbox_local_data_source.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_op.dart';

class MigrationReport {
  final bool ran;
  final int movedToOutbox;
  final int dropped;
  final int tombstonesConverted;
  final String? error;

  const MigrationReport({
    this.ran = false,
    this.movedToOutbox = 0,
    this.dropped = 0,
    this.tombstonesConverted = 0,
    this.error,
  });

  bool get succeeded => error == null;
}

/// One-time move from "local storage mirrors the server" to "local storage is an
/// outbox plus a disposable cache".
///
/// Rides the server already has are dropped — the paginated list brings them
/// back. Rides it has never seen move to the outbox, because once the legacy box
/// is gone this device holds the only copy of them.
class RideStoreMigration {
  static const int currentVersion = 2;
  static const String versionKey = 'ride_store_schema_version';
  static const String legacyRidesBox = 'rides';
  static const String legacyTombstoneBox = 'ride_tombstones';
  static const String _legacyCursorPrefix = 'last_sync_at';

  static Future<MigrationReport> run({
    required Box<dynamic> syncMetaBox,
    required Box<dynamic> outboxRidesBox,
    required Box<dynamic> outboxOpsBox,
  }) async {
    final stored = (syncMetaBox.get(versionKey) as num?)?.toInt() ?? 1;
    if (stored >= currentVersion) return const MigrationReport();

    var moved = 0;
    var dropped = 0;
    var tombstones = 0;

    try {
      // Opened unconditionally rather than guarded by Hive.boxExists. On web
      // that check goes through indexedDB.databases(), which Firefox does not
      // implement and older Safari does not either — it answers false, the
      // migration silently skips, and every unpushed ride is lost when the box
      // is later deleted. Opening a box that does not exist just creates an
      // empty one, which step 4 then removes.
      final legacy = await Hive.openBox<RideModel>(legacyRidesBox);

      for (final ride in legacy.values) {
        // A ride the server has acknowledged is safe to drop: GET /api/rides
        // brings it back. Anything else exists only here.
        //
        // RideModel.fromMap maps the legacy `syncedAt` onto serverUpdatedAt, so
        // this reads correctly for records written before the store rework —
        // without that, every historical ride would look unsent and the outbox
        // would try to re-upload the entire history.
        final isPending = ride.serverUpdatedAt == null ||
            ride.updatedAt.isAfter(ride.serverUpdatedAt!);

        if (isPending) {
          final entry = OutboxEntry(ride: ride, enqueuedAt: DateTime.now());
          await outboxRidesBox.put(ride.id, entry.toMap());
          moved++;
        } else {
          dropped++;
        }
      }

      // Not optional: the ride itself is already gone locally, so the tombstone
      // is the only record that the server still has to be told about it.
      final legacyTombstones = await Hive.openBox<dynamic>(legacyTombstoneBox);
      for (final key in legacyTombstones.keys.whereType<String>()) {
        await outboxOpsBox.add(RideOp.delete(key).toMap());
        tombstones++;
      }

      await legacy.close();
      await legacyTombstones.close();
      await Hive.deleteBoxFromDisk(legacyRidesBox);
      await Hive.deleteBoxFromDisk(legacyTombstoneBox);

      // The pull cursor has no meaning now that nothing is pulled. The owner
      // marker stays — it still guards against inheriting another account's
      // local data.
      final cursorKeys = syncMetaBox.keys
          .whereType<String>()
          .where((k) => k.startsWith(_legacyCursorPrefix))
          .toList();
      await syncMetaBox.deleteAll(cursorKeys);

      // Written last, and only on success. Every step above is idempotent
      // (put-by-id, add-then-delete-box, delete-by-key), so a retry on the next
      // launch is safe — whereas recording success after a partial run would
      // destroy whatever had not been moved yet.
      await syncMetaBox.put(versionKey, currentVersion);

      return MigrationReport(
        ran: true,
        movedToOutbox: moved,
        dropped: dropped,
        tombstonesConverted: tombstones,
      );
    } catch (e) {
      debugPrint('Ride store migration failed, will retry on next launch: $e');
      return MigrationReport(
        ran: true,
        movedToOutbox: moved,
        dropped: dropped,
        tombstonesConverted: tombstones,
        error: e.toString(),
      );
    }
  }
}
