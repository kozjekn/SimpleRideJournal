import 'package:ride_journal/core/config/env_config.dart';

class AppRoutes {
  AppRoutes._();

  static const String home = '/';

  static String sharedRidePath(String token) => '/ride/$token';

  /// Absolute URL to hand to a share sheet.
  ///
  /// Path form, not the fragment form the web app currently routes on. The API
  /// redirects one to the other, so a link sent today keeps working if the app
  /// later adopts path URLs — whereas fragment links would all die at that
  /// switch, and a share link's whole purpose is to outlive the session that
  /// created it.
  static Uri sharedRideUrl(String token) =>
      Uri.parse('${EnvConfig.webBaseUrl}${sharedRidePath(token)}');

  /// The token in `/ride/{token}`, or null for any other path.
  static String? sharedRideToken(String? routeName) {
    if (routeName == null) return null;

    final segments = Uri.parse(routeName).pathSegments;
    if (segments.length != 2 || segments.first != 'ride') return null;
    return segments[1].isEmpty ? null : segments[1];
  }
}
