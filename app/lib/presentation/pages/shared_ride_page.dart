import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ride_journal/core/routing/app_routes.dart';
import 'package:ride_journal/presentation/providers/shared_ride_provider.dart';
import 'package:ride_journal/presentation/widgets/ride_detail_body.dart';

/// A ride opened from a share link, by someone who may have no account at all.
///
/// Read-only: no rename, no visibility control, no delete. It reuses
/// [RideDetailBody] so a shared ride looks exactly like the owner's view rather
/// than a second rendering that drifts from it.
class SharedRidePage extends StatelessWidget {
  final String token;

  const SharedRidePage({super.key, required this.token});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shared Ride')),
      body: Consumer<SharedRideProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final ride = provider.ride;
          if (ride == null) {
            return _Unavailable(message: provider.error);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RideDetailBody(ride: ride),
                const SizedBox(height: 24),
                const _OpenAppButton(),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  final String? message;

  const _Unavailable({this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.link_off, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              message ?? 'This link is no longer available.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            const _OpenAppButton(),
          ],
        ),
      ),
    );
  }
}

/// A way into the app for a visitor who arrived on this page from a link — and
/// straight to their own rides for someone already signed in.
class _OpenAppButton extends StatelessWidget {
  const _OpenAppButton();

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: () =>
          Navigator.of(context).pushReplacementNamed(AppRoutes.home),
      child: const Text('Open Ride Journal'),
    );
  }
}
