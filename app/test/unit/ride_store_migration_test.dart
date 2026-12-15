import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:ride_journal/data/datasources/local/ride_outbox_local_data_source.dart';
import 'package:ride_journal/data/datasources/local/ride_store_migration.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/ride_op.dart';
import 'package:ride_journal/data/models/route_point_model.dart';

/// The only test here that needs a real Hive: the migration's whole job is
/// moving data between boxes and deleting them from disk, and a fake box would
/// verify none of that.
///
/// Hive.init with a temp directory rather than initFlutter, which needs
/// path_provider and has no plugin under the test binding.
void main() {
  late Directory tempDir;
  late Box<dynamic> syncMeta;
  late Box<dynamic> outboxRides;
  late Box<dynamic> outboxOps;

  RideModel legacyRide({
    required String id,
    DateTime? serverUpdatedAt,
    DateTime? updatedAt,
  }) {
    return RideModel(
      id: id,
      name: 'Ride $id',
      distanceMeters: 1000,
      duration: const Duration(minutes: 10),
      avgSpeedKmh: 6,
      maxSpeedKmh: 12,
      elevationGainMeters: 0,
      startTime: DateTime(2026, 5, 4, 7),
      endTime: DateTime(2026, 5, 4, 7, 10),
      routePoints: const [],
      updatedAt: updatedAt ?? DateTime(2026, 5, 4, 7, 10),
      serverUpdatedAt: serverUpdatedAt,
    );
  }

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('ride_migration_test');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(RideAdapter());
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(RoutePointAdapter());

    syncMeta = await Hive.openBox<dynamic>('sync_meta');
    outboxRides = await Hive.openBox<dynamic>(
      RideOutboxLocalDataSourceImpl.ridesBoxName,
    );
    outboxOps = await Hive.openBox<dynamic>(
      RideOutboxLocalDataSourceImpl.opsBoxName,
    );
  });

  tearDown(() async {
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<MigrationReport> run() => RideStoreMigration.run(
        syncMetaBox: syncMeta,
        outboxRidesBox: outboxRides,
        outboxOpsBox: outboxOps,
      );

  Future<Box<RideModel>> openLegacy() =>
      Hive.openBox<RideModel>(RideStoreMigration.legacyRidesBox);

  test('moves a ride the server never saw into the outbox', () async {
    // Once the legacy box is gone this device holds the only copy, so getting
    // this wrong loses a ride rather than a screen.
    final legacy = await openLegacy();
    await legacy.put('never-synced', legacyRide(id: 'never-synced'));
    await legacy.close();

    final report = await run();

    expect(report.succeeded, isTrue);
    expect(report.movedToOutbox, 1);
    expect(outboxRides.containsKey('never-synced'), isTrue);
  });

  test('drops a ride the server already has', () async {
    // GET /api/rides brings it back, so keeping it locally would just be a
    // second copy that can go stale.
    final legacy = await openLegacy();
    await legacy.put(
      'synced',
      legacyRide(
        id: 'synced',
        updatedAt: DateTime(2026, 5, 4, 7, 10),
        serverUpdatedAt: DateTime(2026, 5, 4, 7, 11),
      ),
    );
    await legacy.close();

    final report = await run();

    expect(report.dropped, 1);
    expect(outboxRides.isEmpty, isTrue);
  });

  test('keeps a ride edited after its last upload', () async {
    final legacy = await openLegacy();
    await legacy.put(
      'edited',
      legacyRide(
        id: 'edited',
        serverUpdatedAt: DateTime(2026, 5, 4, 7, 10),
        updatedAt: DateTime(2026, 5, 4, 8),
      ),
    );
    await legacy.close();

    await run();

    expect(outboxRides.containsKey('edited'), isTrue);
  });

  test('converts legacy tombstones into delete ops', () async {
    // The ride itself is already gone locally, so the tombstone is the only
    // record that the server still has to be told.
    final legacy = await openLegacy();
    await legacy.close();
    final tombstones =
        await Hive.openBox<dynamic>(RideStoreMigration.legacyTombstoneBox);
    await tombstones.put('deleted-1', true);
    await tombstones.close();

    final report = await run();

    expect(report.tombstonesConverted, 1);
    final op = RideOp.fromMap(0, outboxOps.values.first as Map<dynamic, dynamic>);
    expect(op?.kind, RideOpKind.delete);
    expect(op?.rideId, 'deleted-1');
  });

  test('removes the legacy boxes from disk', () async {
    final legacy = await openLegacy();
    await legacy.put('r1', legacyRide(id: 'r1'));
    await legacy.close();

    await run();

    expect(
      File('${tempDir.path}/${RideStoreMigration.legacyRidesBox}.hive')
          .existsSync(),
      isFalse,
    );
  });

  test('deletes the pull cursor and keeps the owner marker', () async {
    // Nothing is pulled any more, so the cursor has no meaning — but the owner
    // marker still guards against inheriting another account's data.
    await syncMeta.put('last_sync_at:user-1', '2026-05-04T07:00:00Z');
    await syncMeta.put('rides_owner_user_id', 'user-1');
    final legacy = await openLegacy();
    await legacy.close();

    await run();

    expect(syncMeta.containsKey('last_sync_at:user-1'), isFalse);
    expect(syncMeta.get('rides_owner_user_id'), 'user-1');
  });

  test('records the schema version and does not run twice', () async {
    final legacy = await openLegacy();
    await legacy.put('r1', legacyRide(id: 'r1'));
    await legacy.close();

    final first = await run();
    final second = await run();

    expect(first.ran, isTrue);
    expect(second.ran, isFalse);
    expect(
      syncMeta.get(RideStoreMigration.versionKey),
      RideStoreMigration.currentVersion,
    );
  });

  test('replays idempotently after a partial run', () async {
    // Every step is put-by-id or delete-by-key precisely so a retry is safe —
    // recording success after a partial run would destroy whatever had not been
    // moved yet.
    final legacy = await openLegacy();
    await legacy.put('r1', legacyRide(id: 'r1'));
    await legacy.close();

    // As if a previous attempt had already moved this one before failing.
    await outboxRides.put('r1', {
      'ride': legacyRide(id: 'r1').toMap(),
      'attempts': 0,
      'enqueuedAt': DateTime(2026).millisecondsSinceEpoch,
    });

    await run();

    expect(outboxRides.length, 1);
  });

  test('is safe when there was never a legacy box', () async {
    // A fresh install. Opening a box that does not exist just creates an empty
    // one, which is why the migration does not gate on Hive.boxExists — that
    // check is unreliable on web and skipping would lose every unpushed ride.
    final report = await run();

    expect(report.succeeded, isTrue);
    expect(report.movedToOutbox, 0);
    expect(
      syncMeta.get(RideStoreMigration.versionKey),
      RideStoreMigration.currentVersion,
    );
  });
}
