import 'package:flutter/material.dart';
import 'package:ride_journal/core/utils/format_utils.dart';
import 'package:ride_journal/core/utils/ride_series.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/presentation/widgets/ride_line_chart.dart';
import 'package:ride_journal/presentation/widgets/ride_map_widget.dart';
import 'package:ride_journal/presentation/widgets/ride_stats_card.dart';

/// Everything below the app bar on a ride.
///
/// Shared by the owner's detail page and the read-only shared view, so a visitor
/// following a link sees exactly the same ride rather than a second rendering of
/// it that drifts.
class RideDetailBody extends StatelessWidget {
  final Ride ride;

  /// Rendered above the stats — a pending-upload or stale-cache notice.
  final Widget? banner;

  const RideDetailBody({super.key, required this.ride, this.banner});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final speed = RideSeries.speedOverTime(ride.routePoints);
    final elevation = RideSeries.elevationOverTime(ride.routePoints);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ride.name, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 4),
        Text(
          FormatUtils.formatDateTime(ride.startTime),
          style: theme.textTheme.bodyMedium,
        ),
        if (banner != null) ...[
          const SizedBox(height: 12),
          banner!,
        ],
        const SizedBox(height: 20),
        RideMapWidget(
          routePoints: ride.routePoints,
          height: 250,
          expandable: true,
          title: ride.name,
        ),
        const SizedBox(height: 24),
        RideStatsCard(ride: ride),

        // Guards live here rather than inside the chart, so it never renders an
        // empty frame — an axis with no line reads as a failure, whereas an
        // absent card is simply quiet.
        if (speed.length >= 10 && ride.duration.inSeconds >= 60) ...[
          const SizedBox(height: 16),
          RideLineChart(
            title: 'Speed',
            points: speed,
            lineColor: theme.colorScheme.primary,
            valueLabel: FormatUtils.formatSpeed,
          ),
        ],

        // Web geolocation routinely reports altitude 0 for an entire ride, and a
        // dead-flat line at zero looks like a bug rather than like flat terrain.
        if (elevation.length >= 10 && RideSeries.range(elevation) >= 5) ...[
          const SizedBox(height: 16),
          RideLineChart(
            title: 'Elevation',
            points: elevation,
            lineColor: theme.colorScheme.secondary,
            valueLabel: FormatUtils.formatElevation,
          ),
        ],
      ],
    );
  }
}
