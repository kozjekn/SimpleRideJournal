import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ride_journal/di/injection.dart';
import 'package:ride_journal/domain/usecases/share_ride.dart';
import 'package:ride_journal/presentation/providers/ride_detail_provider.dart';
import 'package:ride_journal/presentation/widgets/share_ride_sheet.dart';
import 'package:ride_journal/presentation/widgets/ride_detail_body.dart';

class RideDetailPage extends StatefulWidget {
  final String rideId;

  const RideDetailPage({super.key, required this.rideId});

  @override
  State<RideDetailPage> createState() => _RideDetailPageState();
}

class _RideDetailPageState extends State<RideDetailPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RideDetailProvider>().loadRide(widget.rideId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ride Details'),
        actions: [
          Consumer<RideDetailProvider>(
            builder: (context, provider, _) {
              final ride = provider.ride;
              // Nothing to share until the server has the ride: a link is issued
              // against the server's copy, and one still in the outbox has none.
              if (ride == null || provider.isPendingUpload) {
                return const SizedBox.shrink();
              }

              return IconButton(
                icon: const Icon(Icons.ios_share),
                tooltip: 'Share ride',
                onPressed: () => ShareRideSheet.show(
                  context,
                  rideName: ride.name,
                  createLink: () => sl<ShareRide>().createLink(ride.id),
                  revokeLink: () => sl<ShareRide>().revokeLink(ride.id),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer<RideDetailProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && provider.ride == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.error != null && provider.ride == null) {
            return Center(
              child: Text(
                provider.error!,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            );
          }

          final ride = provider.ride;
          if (ride == null) {
            return const Center(child: Text('Ride not found'));
          }

          // The "still being calculated" hint on the stats card names
          // pull-to-refresh as the action, so the page has to offer one.
          return RefreshIndicator(
            onRefresh: () => provider.loadRide(widget.rideId),
            child: SingleChildScrollView(
              // Or a page shorter than the viewport cannot be pulled at all.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: RideDetailBody(
                ride: ride,
                banner: _banner(context, provider),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget? _banner(BuildContext context, RideDetailProvider provider) {
    if (provider.isPendingUpload) {
      return const _DetailBanner(
        icon: Icons.cloud_off,
        message: 'Not uploaded yet — stats will be refined once it is.',
      );
    }
    if (provider.isStale) {
      return const _DetailBanner(
        icon: Icons.wifi_off,
        message: "Showing a saved copy — you're offline.",
      );
    }
    return null;
  }
}

class _DetailBanner extends StatelessWidget {
  final IconData icon;
  final String message;

  const _DetailBanner({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.outline.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.outline),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}
