import 'package:ride_journal/data/models/user_summary_model.dart';
import 'package:ride_journal/data/models/visibility_codec.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';

class RideSummaryModel extends RideSummary {
  const RideSummaryModel({
    required super.id,
    required super.name,
    required super.startTime,
    required super.distanceMeters,
    required super.duration,
    super.movingTime,
    required super.avgSpeedKmh,
    required super.maxSpeedKmh,
    required super.elevationGainMeters,
    super.elevationLossMeters,
    super.visibility,
    super.routeOutline,
    super.pointCount,
    super.evaluatedAt,
    required super.updatedAt,
    super.serverUpdatedAt,
    super.isPendingUpload,
    super.uploadError,
    super.rider,
  });

  factory RideSummaryModel.fromEntity(RideSummary summary) {
    return RideSummaryModel(
      id: summary.id,
      name: summary.name,
      startTime: summary.startTime,
      distanceMeters: summary.distanceMeters,
      duration: summary.duration,
      movingTime: summary.movingTime,
      avgSpeedKmh: summary.avgSpeedKmh,
      maxSpeedKmh: summary.maxSpeedKmh,
      elevationGainMeters: summary.elevationGainMeters,
      elevationLossMeters: summary.elevationLossMeters,
      visibility: summary.visibility,
      routeOutline: summary.routeOutline,
      pointCount: summary.pointCount,
      evaluatedAt: summary.evaluatedAt,
      updatedAt: summary.updatedAt,
      serverUpdatedAt: summary.serverUpdatedAt,
      isPendingUpload: summary.isPendingUpload,
      uploadError: summary.uploadError,
      rider: summary.rider,
    );
  }

  /// Cache format. Null-tolerant throughout for the same reason as
  /// [RideModel.fromMap]: a record written by an older build must still read.
  factory RideSummaryModel.fromMap(Map<dynamic, dynamic> map) {
    return RideSummaryModel(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      startTime: DateTime.fromMillisecondsSinceEpoch(map['startTime'] as int),
      distanceMeters: (map['distanceMeters'] as num?)?.toDouble() ?? 0,
      duration:
          Duration(milliseconds: (map['durationMs'] as num?)?.toInt() ?? 0),
      movingTime: map['movingTimeMs'] != null
          ? Duration(milliseconds: (map['movingTimeMs'] as num).toInt())
          : null,
      avgSpeedKmh: (map['avgSpeedKmh'] as num?)?.toDouble() ?? 0,
      maxSpeedKmh: (map['maxSpeedKmh'] as num?)?.toDouble() ?? 0,
      elevationGainMeters:
          (map['elevationGainMeters'] as num?)?.toDouble() ?? 0,
      elevationLossMeters: (map['elevationLossMeters'] as num?)?.toDouble(),
      visibility: parseVisibility(map['visibility']),
      routeOutline: map['routeOutline'] as String?,
      pointCount: (map['pointCount'] as num?)?.toInt() ?? 0,
      evaluatedAt: _epoch(map['evaluatedAt']),
      updatedAt: _epoch(map['updatedAt']) ?? DateTime.now(),
      serverUpdatedAt: _epoch(map['serverUpdatedAt']),
    );
  }

  factory RideSummaryModel.fromJson(Map<String, dynamic> json) {
    return RideSummaryModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      startTime: DateTime.parse(json['startTime'] as String).toLocal(),
      distanceMeters: (json['distanceMeters'] as num?)?.toDouble() ?? 0,
      duration: Duration(
        milliseconds:
            ((json['totalTimeMs'] ?? json['durationMs']) as num?)?.toInt() ?? 0,
      ),
      movingTime: json['movingTimeMs'] != null
          ? Duration(milliseconds: (json['movingTimeMs'] as num).toInt())
          : null,
      avgSpeedKmh: (json['avgSpeedKmh'] as num?)?.toDouble() ?? 0,
      maxSpeedKmh: (json['maxSpeedKmh'] as num?)?.toDouble() ?? 0,
      elevationGainMeters:
          (json['elevationGainMeters'] as num?)?.toDouble() ?? 0,
      elevationLossMeters: (json['elevationLossMeters'] as num?)?.toDouble(),
      visibility: parseVisibility(json['visibility']),
      routeOutline: json['routeOutline'] as String?,
      pointCount: (json['pointCount'] as num?)?.toInt() ?? 0,
      evaluatedAt: _iso(json['evaluatedAt']),
      updatedAt: _iso(json['updatedAt']) ?? DateTime.now(),
      serverUpdatedAt: _iso(json['serverUpdatedAt']),
      // Feed rows only; absent on every other list endpoint.
      rider: UserSummaryModel.fromJsonOrNull(json['rider']),
    );
  }

  static DateTime? _epoch(dynamic value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch((value as num).toInt());

  static DateTime? _iso(dynamic value) =>
      value == null ? null : DateTime.parse(value as String).toLocal();

  /// Cache format.
  ///
  /// `isPendingUpload` and `uploadError` are deliberately absent: they describe
  /// this device's outbox, and the cache only ever holds rides the server has
  /// already accepted. Persisting them would let a stale "not synced" badge
  /// survive a restart on a ride that uploaded fine.
  ///
  /// `rider` is absent for a different reason: only the feed sends one, and the
  /// feed is served straight from the network and never written here. Caching it
  /// would only create a way for a renamed rider to stay renamed on disk.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'startTime': startTime.millisecondsSinceEpoch,
      'distanceMeters': distanceMeters,
      'durationMs': duration.inMilliseconds,
      'movingTimeMs': movingTime?.inMilliseconds,
      'avgSpeedKmh': avgSpeedKmh,
      'maxSpeedKmh': maxSpeedKmh,
      'elevationGainMeters': elevationGainMeters,
      'elevationLossMeters': elevationLossMeters,
      'visibility': visibility.index,
      'routeOutline': routeOutline,
      'pointCount': pointCount,
      'evaluatedAt': evaluatedAt?.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
      'serverUpdatedAt': serverUpdatedAt?.millisecondsSinceEpoch,
    };
  }

  RideSummary toEntity() => RideSummary(
    id: id,
    name: name,
    startTime: startTime,
    distanceMeters: distanceMeters,
    duration: duration,
    movingTime: movingTime,
    avgSpeedKmh: avgSpeedKmh,
    maxSpeedKmh: maxSpeedKmh,
    elevationGainMeters: elevationGainMeters,
    elevationLossMeters: elevationLossMeters,
    visibility: visibility,
    routeOutline: routeOutline,
    pointCount: pointCount,
    evaluatedAt: evaluatedAt,
    updatedAt: updatedAt,
    serverUpdatedAt: serverUpdatedAt,
    isPendingUpload: isPendingUpload,
    uploadError: uploadError,
    rider: rider,
  );
}
