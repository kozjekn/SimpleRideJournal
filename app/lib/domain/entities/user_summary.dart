import 'package:equatable/equatable.dart';

/// A rider as returned by the list endpoints — search, followers, following.
///
/// Deliberately separate from [UserProfile]: those endpoints send a slimmer
/// payload with no `email` or `createdAt`, and parsing them as a full profile is
/// what made every search hit throw a null cast.
class UserSummary extends Equatable {
  final String id;
  final String displayName;
  final String? profilePictureBase64;
  final bool isFollowing;

  const UserSummary({
    required this.id,
    required this.displayName,
    this.profilePictureBase64,
    this.isFollowing = false,
  });

  @override
  List<Object?> get props => [
    id, displayName, profilePictureBase64, isFollowing,
  ];
}
