import 'package:equatable/equatable.dart';

class RoutePoint extends Equatable {
  final double latitude;
  final double longitude;
  final double altitude;
  final double speed; // m/s from GPS sensor
  final DateTime timestamp;

  /// Distance from the ride start along the track, from the server's
  /// normalization pass. Null for a point this device recorded.
  ///
  /// Precomputed on the server because recomputing it over 11k points on every
  /// rebuild is the same class of mistake the recording provider already had to
  /// fix once.
  final double? cumulativeDistanceMeters;

  const RoutePoint({
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.speed,
    required this.timestamp,
    this.cumulativeDistanceMeters,
  });

  @override
  List<Object?> get props => [
        latitude,
        longitude,
        altitude,
        speed,
        timestamp,
        cumulativeDistanceMeters,
      ];
}
