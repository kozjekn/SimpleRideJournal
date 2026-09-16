import 'package:flutter_test/flutter_test.dart';
import 'package:ride_journal/core/routing/app_routes.dart';

void main() {
  group('sharedRideToken', () {
    test('reads the token out of a share path', () {
      expect(AppRoutes.sharedRideToken('/ride/abc123'), 'abc123');
    });

    test('accepts a base64url token verbatim', () {
      // The server mints tokens with '-' and '_' precisely so they survive a
      // path segment without escaping.
      expect(
        AppRoutes.sharedRideToken('/ride/P4VT3r-6KrWhtM6hzH7w_Q'),
        'P4VT3r-6KrWhtM6hzH7w_Q',
      );
    });

    test('returns null for anything that is not a share link', () {
      expect(AppRoutes.sharedRideToken(null), isNull);
      expect(AppRoutes.sharedRideToken('/'), isNull);
      expect(AppRoutes.sharedRideToken('/ride'), isNull);
      expect(AppRoutes.sharedRideToken('/ride/'), isNull);
      expect(AppRoutes.sharedRideToken('/ride/a/b'), isNull);
      expect(AppRoutes.sharedRideToken('/rides/abc'), isNull);
    });
  });

  group('sharedRideUrl', () {
    test('builds a path URL, not a fragment one', () {
      // Fragment links would all die the day the web app adopts path routing,
      // and a share link is supposed to outlive the session that made it. The
      // API redirects path to fragment in the meantime.
      final url = AppRoutes.sharedRideUrl('tok123');

      expect(url.path, '/ride/tok123');
      expect(url.fragment, isEmpty);
    });
  });
}
