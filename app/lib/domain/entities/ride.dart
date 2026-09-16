import 'package:equatable/equatable.dart';
import 'package:ride_journal/domain/entities/route_point.dart';

enum RideVisibility { private_, followers, public_ }

class Ride extends Equatable {
  final String id;
  final String name;
  final double distanceMeters;

  /// Wall-clock time from the first fix to the last.
  ///
  /// There is deliberately no separate `totalTime`: this *is* total time, and two
  /// fields meaning the same thing drift apart the first time one of them is
  /// updated and the other is not.
  final Duration duration;

  /// Distance over [movingTime] once the server has evaluated the ride, which is
  /// how riding apps report average speed — a total-time average of a ride with a
  /// lunch stop reads as implausibly slow. Before evaluation it is the recording
  /// device's own estimate of the same quantity.
  final double avgSpeedKmh;

  final double maxSpeedKmh;
  final double elevationGainMeters;
  final DateTime startTime;
  final DateTime? endTime;
  final List<RoutePoint> routePoints;
  final RideVisibility visibility;

  /// Client logical version, on the device clock. Used to order queued edits.
  final DateTime updatedAt;

  // ── Server-owned ─────────────────────────────────────────────────────────
  // Never sent back to the server: a device that could write [evaluatedAt]
  // could mark its own raw numbers as server-verified.

  /// Time actually in motion. Null until the server has evaluated the ride, which
  /// is why the UI renders "—" rather than "0m".
  final Duration? movingTime;

  final double? elevationLossMeters;

  /// When the server last evaluated this ride. Null means every number above is
  /// the recording device's estimate.
  final DateTime? evaluatedAt;

  /// SVG path data in a normalized 0..100 box, drawn as a route thumbnail.
  final String? routeOutline;

  /// The ride's public share token, when one has been issued.
  final String? shareToken;

  /// Server-clock write time. Null while the ride is still in the outbox — the
  /// server has never written it.
  final DateTime? serverUpdatedAt;

  const Ride({
    required this.id,
    required this.name,
    required this.distanceMeters,
    required this.duration,
    required this.avgSpeedKmh,
    required this.maxSpeedKmh,
    required this.elevationGainMeters,
    required this.startTime,
    this.endTime,
    required this.routePoints,
    this.visibility = RideVisibility.private_,
    required this.updatedAt,
    this.movingTime,
    this.elevationLossMeters,
    this.evaluatedAt,
    this.routeOutline,
    this.shareToken,
    this.serverUpdatedAt,
  });

  bool get isActive => endTime == null;

  /// True once the server has recomputed this ride's stats.
  bool get isEvaluated => evaluatedAt != null;

  /// Time stopped, as [duration] minus [movingTime].
  ///
  /// Derived rather than stored, so the two can never disagree. Clamped at zero:
  /// the server rounds moving time to whole milliseconds, so a ride that is
  /// moving throughout can come back a millisecond over its own duration, and a
  /// negative stopped time would render as garbage.
  Duration? get stoppedTime => movingTime == null
      ? null
      : Duration(
          microseconds:
              (duration - movingTime!).inMicroseconds.clamp(0, 1 << 62),
        );

  /// Distinguishes "not passed" from "explicitly set to null" for nullable
  /// fields, so [copyWith] can clear [endTime] instead of only ever setting it.
  static const Object _unset = Object();

  Ride copyWith({
    String? id,
    String? name,
    double? distanceMeters,
    Duration? duration,
    double? avgSpeedKmh,
    double? maxSpeedKmh,
    double? elevationGainMeters,
    DateTime? startTime,
    Object? endTime = _unset,
    List<RoutePoint>? routePoints,
    RideVisibility? visibility,
    DateTime? updatedAt,
    Object? movingTime = _unset,
    Object? elevationLossMeters = _unset,
    Object? evaluatedAt = _unset,
    Object? routeOutline = _unset,
    Object? shareToken = _unset,
    Object? serverUpdatedAt = _unset,
  }) {
    return Ride(
      id: id ?? this.id,
      name: name ?? this.name,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      duration: duration ?? this.duration,
      avgSpeedKmh: avgSpeedKmh ?? this.avgSpeedKmh,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      elevationGainMeters: elevationGainMeters ?? this.elevationGainMeters,
      startTime: startTime ?? this.startTime,
      endTime: endTime == _unset ? this.endTime : endTime as DateTime?,
      routePoints: routePoints ?? this.routePoints,
      visibility: visibility ?? this.visibility,
      updatedAt: updatedAt ?? this.updatedAt,
      movingTime:
          movingTime == _unset ? this.movingTime : movingTime as Duration?,
      elevationLossMeters: elevationLossMeters == _unset
          ? this.elevationLossMeters
          : elevationLossMeters as double?,
      evaluatedAt:
          evaluatedAt == _unset ? this.evaluatedAt : evaluatedAt as DateTime?,
      routeOutline:
          routeOutline == _unset ? this.routeOutline : routeOutline as String?,
      shareToken:
          shareToken == _unset ? this.shareToken : shareToken as String?,
      serverUpdatedAt: serverUpdatedAt == _unset
          ? this.serverUpdatedAt
          : serverUpdatedAt as DateTime?,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    distanceMeters,
    duration,
    avgSpeedKmh,
    maxSpeedKmh,
    elevationGainMeters,
    startTime,
    endTime,
    routePoints,
    visibility,
    updatedAt,
    movingTime,
    elevationLossMeters,
    evaluatedAt,
    routeOutline,
    shareToken,
    serverUpdatedAt,
  ];
}
