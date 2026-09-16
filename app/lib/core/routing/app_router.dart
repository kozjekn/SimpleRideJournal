import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ride_journal/core/routing/app_routes.dart';
import 'package:ride_journal/di/injection.dart';
import 'package:ride_journal/main.dart';
import 'package:ride_journal/presentation/pages/shared_ride_page.dart';
import 'package:ride_journal/presentation/providers/shared_ride_provider.dart';

/// Routing for the one public deep link.
///
/// `onGenerateRoute` rather than a router package: there is exactly one such
/// link, and AuthGate's sign-in/sign-out side effects are stateful in a way a
/// declarative redirect callback cannot express — adopting one would mean
/// rewriting the piece of routing that already works in order to serve a single
/// URL. Worth revisiting at four or more deep links.
class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final token = AppRoutes.sharedRideToken(settings.name);

    if (token != null) {
      // Public by design: this never builds AuthGate, so a visitor with no
      // account is not bounced to the login screen and the sign-in side effects
      // never fire for them.
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => ChangeNotifierProvider(
          create: (_) => sl<SharedRideProvider>()..load(token),
          child: SharedRidePage(token: token),
        ),
      );
    }

    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => const AuthGate(),
    );
  }

  /// Navigator's default splits `/ride/abc` into `/`, `/ride` and `/ride/abc`,
  /// and falls back to `/` when an intermediate generates null — which is
  /// precisely the shape of every share link, so without this override a visitor
  /// following one lands on the login screen instead.
  static List<Route<dynamic>> onGenerateInitialRoutes(String initialRoute) =>
      [onGenerateRoute(RouteSettings(name: initialRoute))];
}
