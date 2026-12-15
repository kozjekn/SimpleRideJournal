import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/usecases/delete_ride.dart';
import 'package:ride_journal/domain/usecases/get_outbox_rides.dart';
import 'package:ride_journal/domain/usecases/get_ride_detail.dart';
import 'package:ride_journal/domain/usecases/get_ride_page.dart';
import 'package:ride_journal/domain/usecases/push_outbox.dart';
import 'package:ride_journal/domain/usecases/save_ride.dart';
import 'package:ride_journal/domain/usecases/update_ride_meta.dart';

import '../mocks.dart';

void main() {
  late MockRideRepository repository;

  final testRide = Ride(
    id: 'test-1',
    name: 'Test Ride',
    distanceMeters: 5000,
    duration: const Duration(minutes: 20),
    avgSpeedKmh: 15,
    maxSpeedKmh: 30,
    elevationGainMeters: 50,
    startTime: DateTime(2025, 3, 15, 10, 0),
    endTime: DateTime(2025, 3, 15, 10, 20),
    routePoints: const [],
    updatedAt: DateTime(2025, 3, 15, 10, 20),
  );

  setUp(() {
    repository = MockRideRepository();
  });

  group('GetRidePage', () {
    test('returns an empty page when the account has no rides', () async {
      final result = await GetRidePage(repository)(skip: 0, limit: 20);

      expect(result.page.items, isEmpty);
      expect(result.page.hasMore, isFalse);
    });

    test('returns one page of the account\'s rides', () async {
      repository.addServerRide(testRide);

      final result = await GetRidePage(repository)(skip: 0, limit: 20);

      expect(result.page.items, hasLength(1));
      expect(result.page.items.first.id, 'test-1');
    });

    test('pages, and reports whether there is more', () async {
      for (var i = 0; i < 3; i++) {
        repository.addServerRide(
          testRide.copyWith(id: 'r$i', startTime: DateTime(2025, 3, 15 - i)),
        );
      }

      final first = await GetRidePage(repository)(skip: 0, limit: 2);
      final second = await GetRidePage(repository)(skip: 2, limit: 2);

      expect(first.page.items, hasLength(2));
      expect(first.page.hasMore, isTrue);
      expect(second.page.items, hasLength(1));
      expect(second.page.hasMore, isFalse);
    });
  });

  group('GetOutboxRides', () {
    test('returns only rides the server has not accepted', () async {
      repository.addServerRide(testRide.copyWith(id: 'uploaded'));
      repository.addPendingRide(testRide.copyWith(id: 'pending'));

      final rows = await GetOutboxRides(repository)();

      expect(rows.map((r) => r.id), ['pending']);
      expect(rows.single.isPendingUpload, isTrue);
    });
  });

  group('GetRideDetail', () {
    test('returns the ride when it exists', () async {
      repository.addServerRide(testRide);

      final result = await GetRideDetail(repository)('test-1');

      expect(result.ride, isNotNull);
      expect(result.ride!.name, 'Test Ride');
    });

    test('reports not found when it does not', () async {
      final result = await GetRideDetail(repository)('nonexistent');

      expect(result.ride, isNull);
      expect(result.error, isNotNull);
    });
  });

  group('SaveRide', () {
    test('queues the ride for upload', () async {
      await SaveRide(repository)(testRide);

      expect(await repository.pendingRideCount(), 1);
    });
  });

  group('UpdateRideMeta', () {
    test('renames a ride', () async {
      repository.addServerRide(testRide);

      await UpdateRideMeta(repository)('test-1', name: 'Renamed');

      final result = await GetRideDetail(repository)('test-1');
      expect(result.ride!.name, 'Renamed');
    });
  });

  group('PushOutbox', () {
    test('moves queued rides to the server', () async {
      repository.addPendingRide(testRide);

      await PushOutbox(repository)();

      expect(await repository.pendingRideCount(), 0);
      final page = await GetRidePage(repository)(skip: 0, limit: 20);
      expect(page.page.items, hasLength(1));
    });
  });

  group('DeleteRide', () {
    test('deletes the ride', () async {
      repository.addServerRide(testRide);

      await DeleteRide(repository)('test-1');

      final page = await GetRidePage(repository)(skip: 0, limit: 20);
      expect(page.page.items, isEmpty);
    });
  });
}
