import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/data/models/ride_model.dart';
import 'package:ride_journal/data/models/route_point_model.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/route_point.dart';

void main() {
  group('RoutePointModel', () {
    test('converts from entity', () {
      final entity = RoutePoint(
        latitude: 46.0569,
        longitude: 14.5058,
        altitude: 295.0,
        speed: 12.5,
        timestamp: DateTime(2025, 3, 15, 10, 0),
      );

      final model = RoutePointModel.fromEntity(entity);
      expect(model.latitude, 46.0569);
      expect(model.longitude, 14.5058);
      expect(model.altitude, 295.0);
      expect(model.speed, 12.5);
    });

    test('serializes to map and back', () {
      final model = RoutePointModel(
        latitude: 46.0569,
        longitude: 14.5058,
        altitude: 295.0,
        speed: 12.5,
        timestamp: DateTime(2025, 3, 15, 10, 0),
      );

      final map = model.toMap();
      final restored = RoutePointModel.fromMap(map);

      expect(restored.latitude, model.latitude);
      expect(restored.longitude, model.longitude);
      expect(restored.altitude, model.altitude);
      expect(restored.speed, model.speed);
      expect(
        restored.timestamp.millisecondsSinceEpoch,
        model.timestamp.millisecondsSinceEpoch,
      );
    });

    test('converts to entity', () {
      final model = RoutePointModel(
        latitude: 46.0569,
        longitude: 14.5058,
        altitude: 295.0,
        speed: 12.5,
        timestamp: DateTime(2025, 3, 15, 10, 0),
      );

      final entity = model.toEntity();
      expect(entity, isA<RoutePoint>());
      expect(entity.latitude, 46.0569);
    });
  });

  group('RideModel', () {
    test('converts from entity', () {
      final entity = Ride(
        id: '1',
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

      final model = RideModel.fromEntity(entity);
      expect(model.id, '1');
      expect(model.name, 'Test Ride');
      expect(model.distanceMeters, 5000);
    });

    test('serializes to map and back', () {
      final model = RideModel(
        id: '1',
        name: 'Test Ride',
        distanceMeters: 5000,
        duration: const Duration(minutes: 20),
        avgSpeedKmh: 15,
        maxSpeedKmh: 30,
        elevationGainMeters: 50,
        startTime: DateTime(2025, 3, 15, 10, 0),
        endTime: DateTime(2025, 3, 15, 10, 20),
        updatedAt: DateTime(2025, 3, 15, 10, 20),
        routePoints: [
          RoutePoint(
            latitude: 46.0569,
            longitude: 14.5058,
            altitude: 295.0,
            speed: 12.5,
            timestamp: DateTime(2025, 3, 15, 10, 0),
          ),
        ],
      );

      final map = model.toMap();
      final restored = RideModel.fromMap(map);

      expect(restored.id, model.id);
      expect(restored.name, model.name);
      expect(restored.distanceMeters, model.distanceMeters);
      expect(restored.duration.inMilliseconds, model.duration.inMilliseconds);
      expect(restored.routePoints, hasLength(1));
      expect(restored.routePoints.first.latitude, 46.0569);
    });

    test('handles null endTime in serialization', () {
      final model = RideModel(
        id: '1',
        name: 'Active Ride',
        distanceMeters: 1000,
        duration: const Duration(minutes: 5),
        avgSpeedKmh: 12,
        maxSpeedKmh: 20,
        elevationGainMeters: 10,
        startTime: DateTime(2025, 3, 15, 10, 0),
        endTime: null,
        routePoints: const [],
        updatedAt: DateTime(2025, 3, 15, 10, 0),
      );

      final map = model.toMap();
      expect(map['endTime'], isNull);

      final restored = RideModel.fromMap(map);
      expect(restored.endTime, isNull);
    });

    test('converts to entity', () {
      final model = RideModel(
        id: '1',
        name: 'Test',
        distanceMeters: 100,
        duration: const Duration(minutes: 5),
        avgSpeedKmh: 20,
        maxSpeedKmh: 30,
        elevationGainMeters: 10,
        startTime: DateTime(2025, 3, 15),
        routePoints: const [],
        updatedAt: DateTime(2025, 3, 15),
      );

      final entity = model.toEntity();
      expect(entity, isA<Ride>());
      expect(entity.id, '1');
    });
  });

  group('wire format (JSON)', () {
    RideModel buildRide() => RideModel(
          id: 'ride-1',
          name: 'Morning Ride',
          distanceMeters: 12400,
          duration: const Duration(minutes: 42),
          avgSpeedKmh: 17.7,
          maxSpeedKmh: 38.2,
          elevationGainMeters: 120,
          startTime: DateTime(2026, 8, 3, 9, 15),
          endTime: DateTime(2026, 8, 3, 9, 57),
          routePoints: [
            RoutePoint(
              latitude: 46.0569,
              longitude: 14.5058,
              altitude: 295,
              speed: 12.5,
              timestamp: DateTime(2026, 8, 3, 9, 15),
            ),
          ],
          updatedAt: DateTime(2026, 8, 3, 9, 57),
          serverUpdatedAt: DateTime(2026, 8, 3, 10),
          movingTime: const Duration(minutes: 40),
          elevationLossMeters: 90,
          evaluatedAt: DateTime(2026, 8, 3, 10, 1),
          routeOutline: 'M0,100L50,20L100,0',
          shareToken: 'tok-1',
        );

    test('emits UTC timestamps with a trailing Z', () {
      // Local time with no offset was parsed as Unspecified by the server and
      // compared against DateTime.UtcNow, which is what sync ordering is built on.
      final json = buildRide().toJson();

      expect(json['startTime'] as String, endsWith('Z'));
      expect(json['endTime'] as String, endsWith('Z'));
      expect(json['updatedAt'] as String, endsWith('Z'));
      expect(
        (json['routePoints'] as List).first['timestamp'] as String,
        endsWith('Z'),
      );
    });

    test('omits device-local and server-owned fields', () {
      // A device that could send evaluatedAt could mark its own raw numbers as
      // server-verified, and the rest are the server's answers, not inputs.
      final json = buildRide().toJson();

      expect(json.containsKey('userId'), isFalse);
      expect(json.containsKey('evaluatedAt'), isFalse);
      expect(json.containsKey('movingTimeMs'), isFalse);
      expect(json.containsKey('elevationLossMeters'), isFalse);
      expect(json.containsKey('routeOutline'), isFalse);
      expect(json.containsKey('serverUpdatedAt'), isFalse);
      expect(json.containsKey('shareToken'), isFalse);
    });

    test('round-trips through JSON back to local time', () {
      final original = buildRide();
      final decoded = RideModel.fromJson(original.toJson());

      expect(decoded.id, original.id);
      expect(decoded.startTime.isUtc, isFalse);
      expect(decoded.startTime, original.startTime);
      expect(decoded.endTime, original.endTime);
      expect(decoded.updatedAt, original.updatedAt);
      expect(
        decoded.routePoints.single.timestamp,
        original.routePoints.single.timestamp,
      );
      expect(decoded.distanceMeters, original.distanceMeters);
    });

    test('parses visibility from the server\'s string form', () {
      final json = buildRide().toJson()..['visibility'] = 'Public';
      expect(RideModel.fromJson(json).visibility, RideVisibility.public_);
    });
  });

  group('RideModel.fromMap backward compatibility', () {
    /// Exactly what the pre-outbox build wrote: `syncedAt`, and none of the
    /// fields added since.
    Map<String, dynamic> legacyRecord({int? syncedAt}) => {
          'id': 'legacy-1',
          'name': 'Old Ride',
          'distanceMeters': 1000.0,
          'durationMs': 600000,
          'avgSpeedKmh': 6.0,
          'maxSpeedKmh': 12.0,
          'elevationGainMeters': 0.0,
          'startTime': DateTime(2026, 5, 4, 7).millisecondsSinceEpoch,
          'endTime': DateTime(2026, 5, 4, 7, 10).millisecondsSinceEpoch,
          'routePoints': <dynamic>[],
          'visibility': 0,
          'updatedAt': DateTime(2026, 5, 4, 7, 10).millisecondsSinceEpoch,
          if (syncedAt != null) 'syncedAt': syncedAt,
        };

    test('reads a record written before any of the new fields existed', () {
      // Hard casts on the new keys would throw a TypeError here — and the
      // outbox holds the only copy of an unsynced ride, so that failure loses
      // data rather than a screen.
      final ride = RideModel.fromMap(legacyRecord());

      expect(ride.id, 'legacy-1');
      expect(ride.movingTime, isNull);
      expect(ride.elevationLossMeters, isNull);
      expect(ride.evaluatedAt, isNull);
      expect(ride.routeOutline, isNull);
      expect(ride.shareToken, isNull);
    });

    test('maps the legacy syncedAt onto serverUpdatedAt', () {
      // `syncedAt` meant "the server had this ride as of here", which is what
      // serverUpdatedAt means for every decision that reads it. Without this the
      // migration treats every historical ride as never-uploaded and the outbox
      // re-sends the entire history, every track in full.
      final at = DateTime(2026, 5, 4, 7, 10);
      final ride =
          RideModel.fromMap(legacyRecord(syncedAt: at.millisecondsSinceEpoch));

      expect(ride.serverUpdatedAt, at);
    });

    test('a legacy record that was never pushed has no serverUpdatedAt', () {
      expect(RideModel.fromMap(legacyRecord()).serverUpdatedAt, isNull);
    });

    test('the new field wins when a record carries both', () {
      final record = legacyRecord(
        syncedAt: DateTime(2026, 5, 4, 7, 10).millisecondsSinceEpoch,
      )..['serverUpdatedAt'] =
          DateTime(2026, 5, 4, 9).millisecondsSinceEpoch;

      expect(
        RideModel.fromMap(record).serverUpdatedAt,
        DateTime(2026, 5, 4, 9),
      );
    });

    test('round-trips every new field through toMap', () {
      final ride = RideModel(
        id: 'r1',
        name: 'Ride',
        distanceMeters: 1000,
        duration: const Duration(minutes: 10),
        avgSpeedKmh: 6,
        maxSpeedKmh: 12,
        elevationGainMeters: 50,
        startTime: DateTime(2026, 5, 4, 7),
        endTime: DateTime(2026, 5, 4, 7, 10),
        routePoints: const [],
        updatedAt: DateTime(2026, 5, 4, 7, 10),
        movingTime: const Duration(minutes: 8),
        elevationLossMeters: 45,
        evaluatedAt: DateTime(2026, 5, 4, 7, 12),
        routeOutline: 'M0,100L50,0',
        shareToken: 'tok-1',
        serverUpdatedAt: DateTime(2026, 5, 4, 7, 13),
      );

      final decoded = RideModel.fromMap(ride.toMap());

      expect(decoded.movingTime, ride.movingTime);
      expect(decoded.elevationLossMeters, ride.elevationLossMeters);
      expect(decoded.evaluatedAt, ride.evaluatedAt);
      expect(decoded.routeOutline, ride.routeOutline);
      expect(decoded.shareToken, ride.shareToken);
      expect(decoded.serverUpdatedAt, ride.serverUpdatedAt);
    });
  });

  group('Ride evaluation state', () {
    Ride rideWith({Duration? movingTime, DateTime? evaluatedAt}) => Ride(
          id: '1',
          name: 'Ride',
          distanceMeters: 0,
          duration: const Duration(minutes: 60),
          avgSpeedKmh: 0,
          maxSpeedKmh: 0,
          elevationGainMeters: 0,
          startTime: DateTime(2026, 8, 3, 9),
          routePoints: const [],
          updatedAt: DateTime(2026, 8, 3, 10),
          movingTime: movingTime,
          evaluatedAt: evaluatedAt,
        );

    test('a ride the server has not evaluated reports so', () {
      expect(rideWith().isEvaluated, isFalse);
      expect(rideWith(evaluatedAt: DateTime(2026, 8, 3)).isEvaluated, isTrue);
    });

    test('stopped time is unknown until moving time is', () {
      // The UI renders "—" rather than "0m", so this has to stay null rather
      // than collapsing to a duration.
      expect(rideWith().stoppedTime, isNull);
    });

    test('stopped time is the remainder of the wall clock', () {
      expect(
        rideWith(movingTime: const Duration(minutes: 45)).stoppedTime,
        const Duration(minutes: 15),
      );
    });

    test('stopped time clamps at zero', () {
      // The server rounds moving time to whole milliseconds, so a ride that was
      // moving throughout can come back a millisecond over its own duration —
      // and a negative stopped time renders as garbage.
      expect(
        rideWith(movingTime: const Duration(minutes: 61)).stoppedTime,
        Duration.zero,
      );
    });
  });

  group('Ride.copyWith', () {
    Ride base() => Ride(
          id: '1',
          name: 'Ride',
          distanceMeters: 0,
          duration: Duration.zero,
          avgSpeedKmh: 0,
          maxSpeedKmh: 0,
          elevationGainMeters: 0,
          startTime: DateTime(2026, 8, 3, 9),
          endTime: DateTime(2026, 8, 3, 10),
          routePoints: const [],
          updatedAt: DateTime(2026, 8, 3, 10),
          movingTime: const Duration(minutes: 40),
          elevationLossMeters: 90,
          evaluatedAt: DateTime(2026, 8, 3, 10, 1),
          routeOutline: 'M0,100L50,0',
          shareToken: 'tok-1',
          serverUpdatedAt: DateTime(2026, 8, 3, 10, 2),
        );

    test('preserves nullable fields when they are not passed', () {
      final copy = base().copyWith(name: 'Renamed');

      expect(copy.endTime, isNotNull);
      expect(copy.movingTime, isNotNull);
      expect(copy.elevationLossMeters, isNotNull);
      expect(copy.evaluatedAt, isNotNull);
      expect(copy.routeOutline, isNotNull);
      expect(copy.shareToken, isNotNull);
      expect(copy.serverUpdatedAt, isNotNull);
    });

    // One case per nullable field. `?? this.x` on any of them means it can only
    // ever be set, never cleared — and nothing else catches that, because the
    // sentinel is per-parameter and a missing one compiles fine.
    test('can clear endTime explicitly', () {
      expect(base().copyWith(endTime: null).endTime, isNull);
    });

    test('can clear movingTime explicitly', () {
      expect(base().copyWith(movingTime: null).movingTime, isNull);
    });

    test('can clear elevationLossMeters explicitly', () {
      expect(
        base().copyWith(elevationLossMeters: null).elevationLossMeters,
        isNull,
      );
    });

    test('can clear evaluatedAt explicitly', () {
      expect(base().copyWith(evaluatedAt: null).evaluatedAt, isNull);
    });

    test('can clear routeOutline explicitly', () {
      expect(base().copyWith(routeOutline: null).routeOutline, isNull);
    });

    test('can clear shareToken explicitly', () {
      expect(base().copyWith(shareToken: null).shareToken, isNull);
    });

    test('can clear serverUpdatedAt explicitly', () {
      expect(base().copyWith(serverUpdatedAt: null).serverUpdatedAt, isNull);
    });
  });
}
