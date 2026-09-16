import 'package:ride_journal/domain/entities/ride.dart';

/// Wire encoding for [RideVisibility].
///
/// Shared by the ride and summary models rather than duplicated: two copies of
/// an enum mapping drift, and a ride that round-trips through one and back
/// through the other would silently change visibility.
RideVisibility parseVisibility(dynamic value) {
  // Hive stores the enum index; the API sends the name. Both reach fromMap /
  // fromJson on the same models, so both are accepted here.
  if (value is int) {
    return value >= 0 && value < RideVisibility.values.length
        ? RideVisibility.values[value]
        : RideVisibility.private_;
  }
  if (value is String) {
    switch (value.toLowerCase()) {
      case 'private':
        return RideVisibility.private_;
      case 'followers':
        return RideVisibility.followers;
      case 'public':
        return RideVisibility.public_;
    }
  }
  // Anything unrecognised falls back to the most private option, so a future
  // value this build does not know about cannot accidentally expose a ride.
  return RideVisibility.private_;
}

String visibilityToString(RideVisibility visibility) {
  switch (visibility) {
    case RideVisibility.private_:
      return 'Private';
    case RideVisibility.followers:
      return 'Followers';
    case RideVisibility.public_:
      return 'Public';
  }
}
