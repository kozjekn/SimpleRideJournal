import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

/// Issues, revokes and reads a ride's public share link.
///
/// Grouped into one use case rather than three: they are the same feature seen
/// from three sides, and the share sheet needs all of them.
class ShareRide {
  final RideRepository repository;

  const ShareRide(this.repository);

  /// The URL to hand to a share sheet. Idempotent — an existing link is
  /// returned rather than replaced, so a link already sent keeps working.
  Future<String> createLink(String rideId) => repository.createShareLink(rideId);

  Future<void> revokeLink(String rideId) => repository.revokeShareLink(rideId);

  /// Null when the link is unknown or has been revoked.
  Future<Ride?> readShared(String token) => repository.getSharedRide(token);
}
