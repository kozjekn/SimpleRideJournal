import 'package:equatable/equatable.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/entities/user_summary.dart';

/// One row of "My Rides".
///
/// Deliberately points-free, and a separate class rather than a supertype of
/// [Ride]: the list endpoint sends no route points at all, and a `List<Ride>`
/// would let a screenful of rows quietly hold 11k points each — which is the
/// payload problem this whole shape exists to fix.
class RideSummary extends Equatable {
  final String id;
  final String name;
  final DateTime startTime;
  final double distanceMeters;

  /// Wall-clock total. See [Ride.duration] for why there is no separate
  /// `totalTime` field.
  final Duration duration;

  /// Null until the server has evaluated the ride; the UI renders "—", not "0m".
  final Duration? movingTime;

  final double avgSpeedKmh;
  final double maxSpeedKmh;
  final double elevationGainMeters;
  final double? elevationLossMeters;
  final RideVisibility visibility;

  /// SVG *path data* ("M0,61L4,58…") in a normalized 0..100 box — not an SVG
  /// document. Painted directly, so no SVG package is needed to render it.
  final String? routeOutline;

  final int pointCount;

  /// Null means the numbers above are the recording device's own estimates.
  final DateTime? evaluatedAt;

  final DateTime updatedAt;

  /// Server-clock write time. Null for a row that came out of the outbox.
  final DateTime? serverUpdatedAt;

  /// True when this row came from the outbox rather than the server.
  ///
  /// Device-local, so it is never serialized into the cache: the cache only ever
  /// holds rides the server has already accepted.
  final bool isPendingUpload;

  /// Set when the server refused this ride permanently. The row stays visible
  /// with an error affordance instead of a "not synced" badge that never clears.
  final String? uploadError;

  /// Who rode it — sent by the feed only, and null everywhere else.
  ///
  /// Its nullness is what decides whether a card is captioned with a rider, so
  /// "My Rides" cannot accidentally label every row with the reader's own name.
  final UserSummary? rider;

  const RideSummary({
    required this.id,
    required this.name,
    required this.startTime,
    required this.distanceMeters,
    required this.duration,
    this.movingTime,
    required this.avgSpeedKmh,
    required this.maxSpeedKmh,
    required this.elevationGainMeters,
    this.elevationLossMeters,
    this.visibility = RideVisibility.private_,
    this.routeOutline,
    this.pointCount = 0,
    this.evaluatedAt,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.isPendingUpload = false,
    this.uploadError,
    this.rider,
  });

  bool get isEvaluated => evaluatedAt != null;

  /// See [Ride.stoppedTime]; same derivation, same clamp.
  Duration? get stoppedTime => movingTime == null
      ? null
      : Duration(
          microseconds:
              (duration - movingTime!).inMicroseconds.clamp(0, 1 << 62),
        );

  /// Projects a full ride into a list row.
  ///
  /// One-way, and needed in exactly two places: pinning an outbox ride to the top
  /// of the list, and seeding the cache from a create response.
  factory RideSummary.fromRide(
    Ride ride, {
    bool isPendingUpload = false,
    String? uploadError,
  }) {
    return RideSummary(
      id: ride.id,
      name: ride.name,
      startTime: ride.startTime,
      distanceMeters: ride.distanceMeters,
      duration: ride.duration,
      movingTime: ride.movingTime,
      avgSpeedKmh: ride.avgSpeedKmh,
      maxSpeedKmh: ride.maxSpeedKmh,
      elevationGainMeters: ride.elevationGainMeters,
      elevationLossMeters: ride.elevationLossMeters,
      visibility: ride.visibility,
      routeOutline: ride.routeOutline,
      pointCount: ride.routePoints.length,
      evaluatedAt: ride.evaluatedAt,
      updatedAt: ride.updatedAt,
      serverUpdatedAt: ride.serverUpdatedAt,
      isPendingUpload: isPendingUpload,
      uploadError: uploadError,
      // A ride recorded on this device has no rider caption: it is yours.
    );
  }

  static const Object _unset = Object();

  RideSummary copyWith({
    String? id,
    String? name,
    DateTime? startTime,
    double? distanceMeters,
    Duration? duration,
    Object? movingTime = _unset,
    double? avgSpeedKmh,
    double? maxSpeedKmh,
    double? elevationGainMeters,
    Object? elevationLossMeters = _unset,
    RideVisibility? visibility,
    Object? routeOutline = _unset,
    int? pointCount,
    Object? evaluatedAt = _unset,
    DateTime? updatedAt,
    Object? serverUpdatedAt = _unset,
    bool? isPendingUpload,
    Object? uploadError = _unset,
    Object? rider = _unset,
  }) {
    return RideSummary(
      id: id ?? this.id,
      name: name ?? this.name,
      startTime: startTime ?? this.startTime,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      duration: duration ?? this.duration,
      movingTime:
          movingTime == _unset ? this.movingTime : movingTime as Duration?,
      avgSpeedKmh: avgSpeedKmh ?? this.avgSpeedKmh,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      elevationGainMeters: elevationGainMeters ?? this.elevationGainMeters,
      elevationLossMeters: elevationLossMeters == _unset
          ? this.elevationLossMeters
          : elevationLossMeters as double?,
      visibility: visibility ?? this.visibility,
      routeOutline:
          routeOutline == _unset ? this.routeOutline : routeOutline as String?,
      pointCount: pointCount ?? this.pointCount,
      evaluatedAt:
          evaluatedAt == _unset ? this.evaluatedAt : evaluatedAt as DateTime?,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: serverUpdatedAt == _unset
          ? this.serverUpdatedAt
          : serverUpdatedAt as DateTime?,
      isPendingUpload: isPendingUpload ?? this.isPendingUpload,
      uploadError:
          uploadError == _unset ? this.uploadError : uploadError as String?,
      rider: rider == _unset ? this.rider : rider as UserSummary?,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    startTime,
    distanceMeters,
    duration,
    movingTime,
    avgSpeedKmh,
    maxSpeedKmh,
    elevationGainMeters,
    elevationLossMeters,
    visibility,
    routeOutline,
    pointCount,
    evaluatedAt,
    updatedAt,
    serverUpdatedAt,
    isPendingUpload,
    uploadError,
    rider,
  ];
}
