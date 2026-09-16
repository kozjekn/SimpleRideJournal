import 'package:hive/hive.dart';
import 'package:ride_journal/data/models/route_point_model.dart';
import 'package:ride_journal/data/models/visibility_codec.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';

class RideModel extends Ride {
  const RideModel({
    required super.id,
    required super.name,
    required super.distanceMeters,
    required super.duration,
    required super.avgSpeedKmh,
    required super.maxSpeedKmh,
    required super.elevationGainMeters,
    required super.startTime,
    super.endTime,
    required super.routePoints,
    super.visibility,
    required super.updatedAt,
    super.movingTime,
    super.elevationLossMeters,
    super.evaluatedAt,
    super.routeOutline,
    super.shareToken,
    super.serverUpdatedAt,
  });

  factory RideModel.fromEntity(Ride ride) {
    return RideModel(
      id: ride.id,
      name: ride.name,
      distanceMeters: ride.distanceMeters,
      duration: ride.duration,
      avgSpeedKmh: ride.avgSpeedKmh,
      maxSpeedKmh: ride.maxSpeedKmh,
      elevationGainMeters: ride.elevationGainMeters,
      startTime: ride.startTime,
      endTime: ride.endTime,
      routePoints: ride.routePoints,
      visibility: ride.visibility,
      updatedAt: ride.updatedAt,
      movingTime: ride.movingTime,
      elevationLossMeters: ride.elevationLossMeters,
      evaluatedAt: ride.evaluatedAt,
      routeOutline: ride.routeOutline,
      shareToken: ride.shareToken,
      serverUpdatedAt: ride.serverUpdatedAt,
    );
  }

  /// Local storage format.
  ///
  /// Every field added after the first release is read as a nullable with a
  /// default. A hard cast would throw a TypeError on any record written by an
  /// older build — and the outbox holds the only copy of an unsynced ride, so
  /// that failure mode loses data rather than just a screen.
  factory RideModel.fromMap(Map<dynamic, dynamic> map) {
    final routePointsList =
        (map['routePoints'] as List<dynamic>?)
            ?.map((e) => RoutePointModel.fromMap(e as Map<dynamic, dynamic>))
            .toList() ??
        [];

    return RideModel(
      id: map['id'] as String,
      name: map['name'] as String,
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble() ?? 0,
      duration: Duration(milliseconds: (map['durationMs'] as num?)?.toInt() ?? 0),
      avgSpeedKmh: (map['avgSpeedKmh'] as num?)?.toDouble() ?? 0,
      maxSpeedKmh: (map['maxSpeedKmh'] as num?)?.toDouble() ?? 0,
      elevationGainMeters:
          (map['elevationGainMeters'] as num?)?.toDouble() ?? 0,
      startTime: DateTime.fromMillisecondsSinceEpoch(map['startTime'] as int),
      endTime: _epoch(map['endTime']),
      routePoints: routePointsList,
      visibility: parseVisibility(map['visibility']),
      // A record with no updatedAt is old enough that it predates the field.
      // Defaulting to now makes it look freshly edited, which is the safe
      // direction: a re-push of a ride the server already has is a no-op,
      // whereas treating it as synced would drop it.
      updatedAt: _epoch(map['updatedAt']) ?? DateTime.now(),
      movingTime: map['movingTimeMs'] != null
          ? Duration(milliseconds: (map['movingTimeMs'] as num).toInt())
          : null,
      elevationLossMeters: (map['elevationLossMeters'] as num?)?.toDouble(),
      evaluatedAt: _epoch(map['evaluatedAt']),
      routeOutline: map['routeOutline'] as String?,
      shareToken: map['shareToken'] as String?,
      // `syncedAt` is the pre-outbox field name, and records written before the
      // store rework only have that one. It meant "the server had this ride as
      // of here", which is what serverUpdatedAt means for every decision that
      // reads it — including the migration's, where treating a legacy record as
      // never-uploaded would re-send every historical ride's full track.
      serverUpdatedAt:
          _epoch(map['serverUpdatedAt']) ?? _epoch(map['syncedAt']),
    );
  }

  factory RideModel.fromJson(Map<String, dynamic> json) {
    // The server sends the full normalized track on the detail response, and it
    // is what the charts plot. Fall back to the raw track for a ride the server
    // has not evaluated yet.
    final rawPoints = (json['normalizedPoints'] as List<dynamic>?) ??
        (json['routePoints'] as List<dynamic>?);
    final routePointsList = rawPoints
            ?.map((e) => RoutePointModel.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    return RideModel(
      id: json['id'] as String,
      name: json['name'] as String,
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0,
      // `totalTimeMs` first, so either shape of the wire contract works.
      duration: Duration(
        milliseconds:
            ((json['totalTimeMs'] ?? json['durationMs']) as num?)?.toInt() ?? 0,
      ),
      avgSpeedKmh: (json['avgSpeedKmh'] as num?)?.toDouble() ?? 0,
      maxSpeedKmh: (json['maxSpeedKmh'] as num?)?.toDouble() ?? 0,
      elevationGainMeters:
          (json['elevationGainMeters'] as num?)?.toDouble() ?? 0,
      // .toLocal(): the server sends UTC, and without this every ride would
      // render in UTC on the receiving device.
      startTime: DateTime.parse(json['startTime'] as String).toLocal(),
      endTime: _iso(json['endTime']),
      routePoints: routePointsList,
      visibility: parseVisibility(json['visibility']),
      updatedAt: _iso(json['updatedAt']) ?? DateTime.now(),
      movingTime: json['movingTimeMs'] != null
          ? Duration(milliseconds: (json['movingTimeMs'] as num).toInt())
          : null,
      elevationLossMeters: (json['elevationLossMeters'] as num?)?.toDouble(),
      evaluatedAt: _iso(json['evaluatedAt']),
      routeOutline: json['routeOutline'] as String?,
      shareToken: json['shareToken'] as String?,
      serverUpdatedAt: _iso(json['serverUpdatedAt']),
    );
  }

  static DateTime? _epoch(dynamic value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch((value as num).toInt());

  static DateTime? _iso(dynamic value) =>
      value == null ? null : DateTime.parse(value as String).toLocal();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'distanceMeters': distanceMeters,
      'durationMs': duration.inMilliseconds,
      'avgSpeedKmh': avgSpeedKmh,
      'maxSpeedKmh': maxSpeedKmh,
      'elevationGainMeters': elevationGainMeters,
      'startTime': startTime.millisecondsSinceEpoch,
      'endTime': endTime?.millisecondsSinceEpoch,
      'routePoints': routePoints
          .map((p) => RoutePointModel.fromEntity(p).toMap())
          .toList(),
      'visibility': visibility.index,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      'movingTimeMs': movingTime?.inMilliseconds,
      'elevationLossMeters': elevationLossMeters,
      'evaluatedAt': evaluatedAt?.millisecondsSinceEpoch,
      'routeOutline': routeOutline,
      'shareToken': shareToken,
      'serverUpdatedAt': serverUpdatedAt?.millisecondsSinceEpoch,
    };
  }

  /// Upload format. All timestamps are UTC with a trailing `Z`.
  ///
  /// Sending local time with no offset made the server parse it as `Unspecified`
  /// and compare it against `DateTime.UtcNow`.
  ///
  /// Omitted on purpose: `userId` (server-authoritative, taken from the JWT) and
  /// every evaluation field — `movingTime`, `elevationLoss`, `evaluatedAt`,
  /// `routeOutline`, `serverUpdatedAt`, `shareToken`. Those are the server's
  /// answers, and a device that could send `evaluatedAt` could mark its own raw
  /// numbers as server-verified.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'distanceMeters': distanceMeters,
      'durationMs': duration.inMilliseconds,
      'avgSpeedKmh': avgSpeedKmh,
      'maxSpeedKmh': maxSpeedKmh,
      'elevationGainMeters': elevationGainMeters,
      'startTime': startTime.toUtc().toIso8601String(),
      'endTime': endTime?.toUtc().toIso8601String(),
      'routePoints': routePoints
          .map((p) => RoutePointModel.fromEntity(p).toJson())
          .toList(),
      'visibility': visibilityToString(visibility),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  Ride toEntity() {
    return Ride(
      id: id,
      name: name,
      distanceMeters: distanceMeters,
      duration: duration,
      avgSpeedKmh: avgSpeedKmh,
      maxSpeedKmh: maxSpeedKmh,
      elevationGainMeters: elevationGainMeters,
      startTime: startTime,
      endTime: endTime,
      routePoints: routePoints,
      visibility: visibility,
      updatedAt: updatedAt,
      movingTime: movingTime,
      elevationLossMeters: elevationLossMeters,
      evaluatedAt: evaluatedAt,
      routeOutline: routeOutline,
      shareToken: shareToken,
      serverUpdatedAt: serverUpdatedAt,
    );
  }

  /// Projection into a list row, for pinning an outbox ride or seeding the cache
  /// from a create response.
  RideSummary toSummary({bool isPendingUpload = false, String? uploadError}) =>
      RideSummary.fromRide(
        toEntity(),
        isPendingUpload: isPendingUpload,
        uploadError: uploadError,
      );
}

/// Retained so the legacy `rides` box can still be read during migration.
///
/// Never reuse typeId 0 or 1. Hive resolves adapters by id with no class check,
/// so a different class registered on an occupied id hands the old bytes to the
/// wrong reader — and that happens at box-open, before any app code runs.
class RideAdapter extends TypeAdapter<RideModel> {
  @override
  final int typeId = 0;

  @override
  RideModel read(BinaryReader reader) {
    final map = reader.readMap();
    return RideModel.fromMap(map);
  }

  @override
  void write(BinaryWriter writer, RideModel obj) {
    writer.writeMap(obj.toMap());
  }
}
