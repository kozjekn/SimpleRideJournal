import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/network/api_exceptions.dart';
import 'package:ride_journal/data/models/ride_op.dart';
import 'package:ride_journal/data/repositories/ride_repository_impl.dart';
import 'package:ride_journal/domain/entities/ride_read_result.dart';

import 'fakes/ride_store_fakes.dart';

void main() {
  late FakeRideOutbox outbox;
  late FakeRideCache cache;
  late FakeRideRemote remote;
  late FakeSyncMeta syncMeta;
  late RideRepositoryImpl repository;

  setUp(() async {
    outbox = FakeRideOutbox();
    cache = FakeRideCache();
    remote = FakeRideRemote();
    syncMeta = FakeSyncMeta();
    await syncMeta.saveRidesOwnerUserId('user-1');

    repository = RideRepositoryImpl(
      outbox: outbox,
      cache: cache,
      remote: remote,
      syncMeta: syncMeta,
      currentUserId: () async => 'user-1',
    );
  });

  void seedServer(int count) {
    for (var i = 0; i < count; i++) {
      remote.server['r$i'] = buildRideModel(
        id: 'r$i',
        name: 'Ride $i',
        startTime: DateTime(2026, 5, 4).subtract(Duration(days: i)),
      );
    }
  }

  group('getRidePage', () {
    test('returns the server page and reports hasMore', () async {
      seedServer(25);

      final result = await repository.getRidePage(skip: 0, limit: 20);

      expect(result.page.items, hasLength(20));
      expect(result.page.hasMore, isTrue);
      expect(result.source, RideSource.server);
    });

    test('writes through to the cache so the list renders offline', () async {
      seedServer(3);

      await repository.getRidePage(skip: 0, limit: 20);

      expect(cache.summaries, hasLength(3));
    });

    test('a plain page load upserts rather than rebuilding', () async {
      // Scrolling back to the top must not demolish pages the user already
      // cached — that would make offline strictly worse the more they browse.
      seedServer(1);
      await cache.upsertSummary(
        (await remote.getMyRides()).items.single,
      );
      cache.summaries['stale-from-page-2'] = cache.summaries['r0']!;

      await repository.getRidePage(skip: 0, limit: 20);

      expect(cache.replaceCallCount, 0);
      expect(cache.summaries.containsKey('stale-from-page-2'), isTrue);
    });

    test('pull-to-refresh rebuilds, dropping rides the server no longer has',
        () async {
      // A ride deleted on another device has to stop appearing offline.
      seedServer(1);
      await repository.getRidePage(skip: 0, limit: 20);
      remote.server.clear();
      seedServer(0);
      remote.server['fresh'] = buildRideModel(id: 'fresh');

      await repository.getRidePage(skip: 0, limit: 20, rebuildCache: true);

      expect(cache.replaceCallCount, 1);
      expect(cache.summaries.keys, ['fresh']);
    });

    test('offline page 0 falls back to the cache', () async {
      seedServer(2);
      await repository.getRidePage(skip: 0, limit: 20);
      remote.failListWith = ApiException('No internet connection');

      final result = await repository.getRidePage(skip: 0, limit: 20);

      expect(result.source, RideSource.cache);
      expect(result.page.items, hasLength(2));
      // There are no further pages offline; a refresh restores paging.
      expect(result.page.hasMore, isFalse);
      expect(result.error, isNotNull);
    });

    test('offline page 2 returns nothing rather than a misaligned page',
        () async {
      // A cached "page 2" cannot be aligned with a server offset that was never
      // received, so serving one would duplicate or skip rows.
      seedServer(2);
      await repository.getRidePage(skip: 0, limit: 20);
      remote.failListWith = ApiException('No internet connection');

      final result = await repository.getRidePage(skip: 20, limit: 20);

      expect(result.page.items, isEmpty);
      expect(result.error, isNotNull);
    });

    test('a queued rename is re-applied on top of the server page', () async {
      // Without this the optimistic rename visibly reverts: the row was renamed
      // locally, the change has not reached the server, and this fetch brings
      // back the old name a moment later.
      seedServer(1);
      await outbox.enqueueOp(RideOp.meta(rideId: 'r0', name: 'Renamed'));

      final result = await repository.getRidePage(skip: 0, limit: 20);

      expect(result.page.items.single.name, 'Renamed');
    });

    test('a queued delete hides a row the server still returns', () async {
      seedServer(2);
      await outbox.enqueueOp(RideOp.delete('r0'));

      final result = await repository.getRidePage(skip: 0, limit: 20);

      expect(result.page.items.map((r) => r.id), ['r1']);
    });

    test('hasMore is not recomputed after hiding queued deletes', () async {
      // hasMore describes the server's list. A page entirely hidden by queued
      // deletes still has more behind it, and reporting otherwise would end the
      // infinite scroll early.
      seedServer(25);
      for (var i = 0; i < 20; i++) {
        await outbox.enqueueOp(RideOp.delete('r$i'));
      }

      final result = await repository.getRidePage(skip: 0, limit: 20);

      expect(result.page.items, isEmpty);
      expect(result.page.hasMore, isTrue);
    });
  });

  group('getOutboxRides', () {
    test('marks every row as pending and sorts newest first', () async {
      await outbox.putRide(
        buildRideModel(id: 'older', startTime: DateTime(2026, 5, 1)),
      );
      await outbox.putRide(
        buildRideModel(id: 'newer', startTime: DateTime(2026, 5, 4)),
      );

      final rows = await repository.getOutboxRides();

      expect(rows.map((r) => r.id), ['newer', 'older']);
      expect(rows.every((r) => r.isPendingUpload), isTrue);
    });

    test('surfaces the reason a rejected ride will not upload', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));
      await outbox.markRejected('r1', reason: 'Payload too large');

      final rows = await repository.getOutboxRides();

      expect(rows.single.uploadError, 'Payload too large');
    });
  });

  group('getRideDetail', () {
    test('prefers the outbox, which holds the only copy', () async {
      await outbox.putRide(buildRideModel(id: 'r1', name: 'Local'));
      remote.server['r1'] = buildRideModel(id: 'r1', name: 'Server');

      final result = await repository.getRideDetail('r1');

      expect(result.source, RideSource.outbox);
      expect(result.ride?.name, 'Local');
    });

    test('caches the server response', () async {
      remote.server['r1'] = buildRideModel(id: 'r1');

      await repository.getRideDetail('r1');

      expect(cache.details.containsKey('r1'), isTrue);
    });

    test('falls back to the cache when the server is unreachable', () async {
      remote.server['r1'] = buildRideModel(id: 'r1', name: 'Cached');
      await repository.getRideDetail('r1');
      remote.failDetailWith = ApiException('No internet connection');

      final result = await repository.getRideDetail('r1');

      expect(result.source, RideSource.cache);
      expect(result.ride?.name, 'Cached');
    });

    test('a 404 clears the caches and every op for that ride', () async {
      // Gone server-side — another device deleted it — so the app must stop
      // offering a ride that is not there.
      remote.server['r1'] = buildRideModel(id: 'r1');
      await repository.getRidePage(skip: 0, limit: 20);
      await repository.getRideDetail('r1');
      await outbox.enqueueOp(RideOp.meta(rideId: 'r1', name: 'Renamed'));
      remote.server.remove('r1');

      final result = await repository.getRideDetail('r1');

      expect(result.ride, isNull);
      expect(cache.details, isEmpty);
      expect(cache.summaries, isEmpty);
      expect(outbox.ops, isEmpty);
    });

    test('a queued rename is applied to the detail too', () async {
      remote.server['r1'] = buildRideModel(id: 'r1', name: 'Old');
      await outbox.enqueueOp(RideOp.meta(rideId: 'r1', name: 'New'));

      final result = await repository.getRideDetail('r1');

      expect(result.ride?.name, 'New');
    });

    test('a ride with a queued delete reads as gone', () async {
      // It is gone as far as the user is concerned, even though the server has
      // not been told yet.
      remote.server['r1'] = buildRideModel(id: 'r1');
      await outbox.enqueueOp(RideOp.delete('r1'));

      final result = await repository.getRideDetail('r1');

      expect(result.ride, isNull);
    });

    test('trims the detail cache by least-recently-opened', () async {
      for (var i = 0; i < 25; i++) {
        remote.server['r$i'] = buildRideModel(id: 'r$i');
        await repository.getRideDetail('r$i');
      }

      expect(cache.details, hasLength(20));
      expect(cache.details.containsKey('r0'), isFalse);
      expect(cache.details.containsKey('r24'), isTrue);
    });
  });
}
