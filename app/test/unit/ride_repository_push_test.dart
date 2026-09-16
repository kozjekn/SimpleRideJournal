import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/network/api_exceptions.dart';
import 'package:ride_journal/data/models/ride_op.dart';
import 'package:ride_journal/data/repositories/ride_repository_impl.dart';
import 'package:ride_journal/domain/entities/ride.dart';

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

  group('saveRide', () {
    test('keeps the ride queued when the upload fails', () async {
      // The offline guarantee: until the server accepts it, the outbox holds the
      // only copy of the ride.
      remote.failCreateOnce = ApiException('No internet connection');

      await repository.saveRide(buildRideModel(id: 'r1').toEntity());
      await pumpEventQueue();

      expect(outbox.rides.containsKey('r1'), isTrue);
    });

    test('a successful upload removes it and seeds both caches', () async {
      await repository.saveRide(buildRideModel(id: 'r1').toEntity());
      await pumpEventQueue();

      expect(outbox.rides, isEmpty);
      // Seeded from the response, so the row does not blink out of the list
      // between acceptance and the next page fetch.
      expect(cache.summaries.containsKey('r1'), isTrue);
      expect(cache.details.containsKey('r1'), isTrue);
    });
  });

  group('pushOutbox', () {
    test('uploads a queued ride and clears it', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));

      final outcome = await repository.pushOutbox();

      expect(outcome.pushed, 1);
      expect(outcome.succeeded, isTrue);
      expect(outbox.rides, isEmpty);
    });

    test('a replayed id still clears the outbox row', () async {
      // POST /api/rides is idempotent, so a retry after an ambiguous timeout
      // returns the stored ride rather than failing. That still counts as
      // accepted.
      remote.server['r1'] = buildRideModel(id: 'r1');
      await outbox.putRide(buildRideModel(id: 'r1'));

      final outcome = await repository.pushOutbox();

      expect(outcome.pushed, 1);
      expect(outbox.rides, isEmpty);
    });

    test('a ride deleted mid-upload gets a delete queued', () async {
      // It is on the server now, so dropping the local row is not enough — the
      // server copy has to go too, or it reappears on the next fetch.
      await outbox.putRide(buildRideModel(id: 'r1'));
      remote.onCreateInFlight = (id) async => outbox.rides.remove(id);

      await repository.pushOutbox();

      expect(
        outbox.ops.values.any(
          (o) => o.kind == RideOpKind.delete && o.rideId == 'r1',
        ),
        isTrue,
      );
    });

    test('a 400 quarantines the ride and reports it', () async {
      // Re-sending byte-identical content will never succeed, so retrying
      // forever would drain the battery and hide the problem.
      await outbox.putRide(buildRideModel(id: 'r1'));
      remote.failCreateOnce = ApiException('Invalid', statusCode: 400);

      final outcome = await repository.pushOutbox();

      expect(outcome.rejected, 1);
      expect(outcome.succeeded, isTrue);
      expect(outbox.rides['r1']!.isRejected, isTrue);
    });

    test('a quarantined ride is skipped by the next run', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));
      remote.failCreateOnce = ApiException('Too large', statusCode: 413);
      await repository.pushOutbox();

      final second = await repository.pushOutbox();

      expect(second.pushed, 0);
      expect(remote.createdIds, isEmpty);
    });

    test('retryRejected clears the quarantine so the next run tries again',
        () async {
      await outbox.putRide(buildRideModel(id: 'r1'));
      remote.failCreateOnce = ApiException('Invalid', statusCode: 400);
      await repository.pushOutbox();

      await repository.retryRejected('r1');
      final outcome = await repository.pushOutbox();

      expect(outcome.pushed, 1);
      expect(outbox.rides, isEmpty);
    });

    test('a 500 aborts the run and keeps everything queued', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));
      remote.failCreateOnce = ApiException('Server error', statusCode: 500);

      final outcome = await repository.pushOutbox();

      expect(outcome.succeeded, isFalse);
      expect(outbox.rides.containsKey('r1'), isTrue);
      expect(outbox.rides['r1']!.isRejected, isFalse);
    });

    test('a 401 aborts without attempting the remaining rides', () async {
      // ApiClient has already tried refresh-and-replay and lost, so every
      // remaining call would 401 too.
      await outbox.putRide(buildRideModel(id: 'r1'));
      await outbox.putRide(buildRideModel(id: 'r2'));
      remote.failCreateOnce = ApiException('Unauthorized', statusCode: 401);

      final outcome = await repository.pushOutbox();

      expect(outcome.succeeded, isFalse);
      expect(remote.createdIds, isEmpty);
      expect(outbox.rides, hasLength(2));
    });

    test('a poison entry is skipped once it has burned its attempts', () async {
      await outbox.putRide(buildRideModel(id: 'poison'));
      for (var i = 0; i < 10; i++) {
        await outbox.bumpAttempts('poison', lastError: 'flaky');
      }
      await outbox.putRide(buildRideModel(id: 'ok'));

      final outcome = await repository.pushOutbox();

      expect(remote.createdIds, ['ok']);
      expect(outcome.pushed, 1);
    });

    test('refuses to push rides bound to another account', () async {
      await syncMeta.saveRidesOwnerUserId('someone-else');
      await outbox.putRide(buildRideModel(id: 'r1'));

      final outcome = await repository.pushOutbox();

      expect(outcome.succeeded, isFalse);
      expect(remote.createdIds, isEmpty);
    });

    test('is single-flight: concurrent callers share one run', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));

      await Future.wait([
        repository.pushOutbox(),
        repository.pushOutbox(),
        repository.pushOutbox(),
      ]);

      // Three overlapping runs would upload the same ride three times and race
      // on removing it.
      expect(remote.createdIds, ['r1']);
    });

    test('replays queued ops before uploading rides', () async {
      // Deletes are cheap; getting them out ahead of a multi-megabyte upload
      // means a row the user removed stops coming back as soon as possible.
      remote.server['gone'] = buildRideModel(id: 'gone');
      await outbox.enqueueOp(RideOp.delete('gone'));
      await outbox.putRide(buildRideModel(id: 'new'));

      await repository.pushOutbox();

      expect(remote.deletedIds, ['gone']);
      expect(remote.createdIds, ['new']);
    });

    test('drops a delete op the server says is already gone', () async {
      await outbox.enqueueOp(RideOp.delete('gone'));
      remote.failDeleteOnce = ApiException('Not found', statusCode: 404);

      final outcome = await repository.pushOutbox();

      expect(outcome.opsDropped, 1);
      expect(outbox.ops, isEmpty);
    });

    test('keeps a delete op when it fails for any other reason', () async {
      await outbox.enqueueOp(RideOp.delete('gone'));
      remote.failDeleteOnce = ApiException('Server error', statusCode: 500);

      final outcome = await repository.pushOutbox();

      expect(outcome.succeeded, isFalse);
      expect(outbox.ops, hasLength(1));
    });

    test('a replayed rename writes the stored result into both caches',
        () async {
      remote.server['r1'] = buildRideModel(id: 'r1', name: 'Old');
      await repository.updateRideMeta('r1', name: 'New');
      await pumpEventQueue();

      expect(cache.details['r1']?.name, 'New');
      expect(cache.summaries['r1']?.name, 'New');
      expect(outbox.ops, isEmpty);
    });

    test('two renames of one ride coalesce into a single request', () async {
      // Three keystrokes in a rename field must not become three round trips.
      remote.server['r1'] = buildRideModel(id: 'r1');
      remote.failPatchWith = ApiException('offline');

      await repository.updateRideMeta('r1', name: 'Mor');
      await pumpEventQueue();
      await repository.updateRideMeta('r1', name: 'Morning');
      await pumpEventQueue();

      expect(outbox.ops, hasLength(1));
      expect(outbox.ops.values.single.name, 'Morning');

      // And back online, that single op is one request carrying the last value.
      remote.failPatchWith = null;
      await repository.pushOutbox();

      expect(remote.patchedIds, ['r1']);
      expect(remote.server['r1']?.name, 'Morning');
    });

    test('queueing a delete drops that ride\'s pending renames', () async {
      // Renaming something about to be deleted is not worth a round trip, and a
      // rename replayed after its delete would 404 and count as a spurious drop.
      remote.server['r1'] = buildRideModel(id: 'r1');
      remote.failPatchWith = ApiException('offline');
      await repository.updateRideMeta('r1', name: 'Renamed');
      await pumpEventQueue();

      await repository.deleteRide('r1');

      expect(outbox.ops.values.map((o) => o.kind), [RideOpKind.delete]);
    });
  });

  group('deleteRide', () {
    test('an outbox ride is dropped locally with no op queued', () async {
      // The server has never seen this id, so an op for it would 404 forever.
      await outbox.putRide(buildRideModel(id: 'r1'));

      await repository.deleteRide('r1');

      expect(outbox.rides, isEmpty);
      expect(outbox.ops, isEmpty);
    });

    test('a server ride queues the op before clearing the cache', () async {
      remote.server['r1'] = buildRideModel(id: 'r1');
      await cache.upsertSummary(
        (await remote.getMyRides()).items.single,
      );

      await repository.deleteRide('r1');

      expect(
        outbox.ops.values.single.kind,
        RideOpKind.delete,
        reason: 'a crash between the two must leave something to retry from',
      );
      expect(cache.summaries, isEmpty);
    });
  });

  group('updateRideMeta', () {
    test('edits an outbox ride in place rather than queueing an op', () async {
      // The upload has not happened, so there is no server row for an op to
      // target.
      await outbox.putRide(buildRideModel(id: 'r1', name: 'Old'));
      remote.failCreateOnce = ApiException('offline');

      await repository.updateRideMeta('r1', name: 'New');
      await pumpEventQueue();

      expect(outbox.rides['r1']?.ride.name, 'New');
      expect(outbox.ops, isEmpty);
    });

    test('patches the caches optimistically so the change survives a restart',
        () async {
      remote.server['r1'] = buildRideModel(id: 'r1', name: 'Old');
      await cache.putDetail(buildRideModel(id: 'r1', name: 'Old'));
      await cache.upsertSummary((await remote.getMyRides()).items.single);
      remote.failPatchWith = ApiException('offline');

      await repository.updateRideMeta('r1', visibility: RideVisibility.public_);
      await pumpEventQueue();

      expect(cache.details['r1']?.visibility, RideVisibility.public_);
      expect(cache.summaries['r1']?.visibility, RideVisibility.public_);
    });
  });

  group('bindToUser', () {
    test('wipes everything when the account changes', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));
      await cache.putDetail(buildRideModel(id: 'r1'));

      await repository.bindToUser('user-2');

      expect(outbox.rides, isEmpty);
      expect(cache.details, isEmpty);
    });

    test('wipes an unmarked store, covering the crash-before-logout case',
        () async {
      // A non-empty store with no owner marker cannot be proven to belong to
      // this user, so it is not kept.
      syncMeta.owner = null;
      await outbox.putRide(buildRideModel(id: 'r1'));

      await repository.bindToUser('user-1');

      expect(outbox.rides, isEmpty);
    });

    test('keeps everything when the same user signs back in', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));

      await repository.bindToUser('user-1');

      expect(outbox.rides, hasLength(1));
    });
  });

  group('clearCaches vs clearAll', () {
    test('clearCaches keeps the outbox', () async {
      // Session expiry is involuntary, and those rides exist nowhere else.
      await outbox.putRide(buildRideModel(id: 'r1'));
      await cache.putDetail(buildRideModel(id: 'r2'));

      await repository.clearCaches();

      expect(outbox.rides, hasLength(1));
      expect(cache.details, isEmpty);
    });

    test('clearAll wipes the outbox too', () async {
      await outbox.putRide(buildRideModel(id: 'r1'));

      await repository.clearAll();

      expect(outbox.rides, isEmpty);
    });
  });
}
