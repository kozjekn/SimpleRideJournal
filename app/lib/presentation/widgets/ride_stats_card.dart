import 'package:flutter/material.dart';
import 'package:ride_journal/core/utils/format_utils.dart';
import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/presentation/widgets/hero_stat.dart';
import 'package:ride_journal/presentation/widgets/stat_tile.dart';

/// The ride's numbers: a hero row of the three that matter most, then the rest.
///
/// Pulled out of the detail page so the read-only shared view renders the
/// identical card rather than a second, drifting copy.
class RideStatsCard extends StatelessWidget {
  final Ride ride;

  const RideStatsCard({super.key, required this.ride});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: HeroStat(
                    value: FormatUtils.distanceValue(ride.distanceMeters),
                    unit: FormatUtils.distanceUnit(ride.distanceMeters),
                    label: 'Distance',
                  ),
                ),
                const _HeroDivider(),
                Expanded(
                  child: HeroStat(
                    // Moving time once the server has evaluated the ride, total
                    // time until then. A hero row rendering "—" for its middle
                    // number looks broken rather than pending.
                    value: FormatUtils.formatDurationShort(
                      ride.movingTime ?? ride.duration,
                    ),
                    label: ride.isEvaluated ? 'Moving Time' : 'Total Time',
                  ),
                ),
                const _HeroDivider(),
                Expanded(
                  child: HeroStat(
                    value: ride.elevationGainMeters.toStringAsFixed(0),
                    unit: 'm',
                    label: 'Elev Gain',
                  ),
                ),
              ],
            ),
            const Divider(height: 32),
            Row(
              children: [
                // Expanded, unlike the bare tiles this replaced: a long value in
                // a spaceEvenly row has nothing stopping it overflowing.
                Expanded(
                  child: StatTile(
                    icon: Icons.speed,
                    label: ride.isEvaluated ? 'Moving Avg' : 'Avg Speed',
                    value: FormatUtils.formatSpeed(ride.avgSpeedKmh),
                  ),
                ),
                Expanded(
                  child: StatTile(
                    icon: Icons.flash_on,
                    label: 'Max Speed',
                    value: FormatUtils.formatSpeed(ride.maxSpeedKmh),
                  ),
                ),
              ],
            ),
            if (ride.isEvaluated) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      icon: Icons.timelapse,
                      label: 'Total Time',
                      value: FormatUtils.formatDuration(ride.duration),
                    ),
                  ),
                  Expanded(
                    child: StatTile(
                      icon: Icons.pause_circle_outline,
                      label: 'Stopped',
                      value: FormatUtils.formatDuration(ride.stoppedTime!),
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 16),
              const _RefiningHint(),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroDivider extends StatelessWidget {
  const _HeroDivider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 44, color: Colors.white12);
}

/// Shown while the server has not evaluated the ride.
///
/// A static icon rather than a spinner: nothing here polls, so an animation
/// would promise progress the app is not actually watching. Pull-to-refresh is
/// the action, which is why the detail page has a RefreshIndicator.
class _RefiningHint extends StatelessWidget {
  const _RefiningHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.hourglass_empty, size: 14, color: theme.colorScheme.outline),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Moving and stopped time are still being calculated. '
            'Pull down to refresh.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
