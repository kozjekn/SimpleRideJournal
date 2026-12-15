class DatabaseException implements Exception {
  final String message;

  const DatabaseException(this.message);

  @override
  String toString() => 'DatabaseException: $message';
}

/// Why location is unavailable. The UI keys the offered remedy off this — a
/// message string alone can't tell "turn the radio on" from "grant the app
/// permission".
enum LocationFailure {
  servicesOff,
  permissionDenied,
  permissionDeniedForever,

  /// Permission is granted but no fix arrived (indoors, or timed out).
  noFix,
}

class LocationException implements Exception {
  final String message;
  final LocationFailure reason;

  const LocationException(this.message, {this.reason = LocationFailure.noFix});

  @override
  String toString() => 'LocationException: $message';
}
