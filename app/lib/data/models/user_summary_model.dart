import 'package:ride_journal/domain/entities/user_summary.dart';

/// Wire form of [UserSummary].
///
/// Lives here rather than as a private helper on the user data source because the
/// same object now arrives from two unrelated places — the user list endpoints and
/// the `rider` attached to a feed ride — and two parsers for one payload is how
/// they drift.
class UserSummaryModel extends UserSummary {
  const UserSummaryModel({
    required super.id,
    required super.displayName,
    super.profilePictureBase64,
    super.isFollowing,
  });

  /// Tolerant on purpose: `/search` sends `id` while `/followers` and `/following`
  /// send `userId`, and a feed rider sends neither `isFollowing` nor, sometimes, a
  /// display name.
  static UserSummaryModel fromJson(Map<String, dynamic> json) {
    return UserSummaryModel(
      id: (json['id'] ?? json['userId']) as String,
      displayName: json['displayName'] as String? ?? '',
      profilePictureBase64: json['profilePictureBase64'] as String?,
      isFollowing: json['isFollowing'] as bool? ?? false,
    );
  }

  /// Null-in, null-out, so a caller holding an optional payload need not branch.
  static UserSummaryModel? fromJsonOrNull(Object? json) =>
      json is Map<String, dynamic> ? fromJson(json) : null;
}
