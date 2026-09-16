import 'package:flutter/material.dart';
import 'package:ride_journal/core/utils/format_utils.dart';
import 'package:ride_journal/core/utils/route_outline_path.dart';
import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/presentation/widgets/pending_sync_pill.dart';
import 'package:ride_journal/presentation/widgets/route_outline.dart';

class RideCard extends StatelessWidget {
  /// A points-free list row. The card shows a name, a date and three numbers —
  /// it never needed the track, and a list of full rides was the payload problem
  /// the summary shape exists to fix.
  final RideSummary ride;
  final VoidCallback onTap;
  final VoidCallback? onDismissed;

  const RideCard({
    super.key,
    required this.ride,
    required this.onTap,
    this.onDismissed,
  });

  /// A false/null return springs the card back with nothing deleted.
  Future<bool> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete ride?'),
        content: Text(
          '"${ride.name}" will be permanently deleted from this device and '
          'from the cloud. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Either the server's outline or, for a ride still in the outbox, one the
    // repository derived from the local track. A ride recorded before this
    // feature has neither, in which case the thumbnail collapses entirely —
    // a grey placeholder on every pre-migration row is permanent visual debt.
    final outline = RouteOutlinePath.parse(ride.routeOutline);

    return Dismissible(
      key: Key(ride.id),
      direction: onDismissed != null
          ? DismissDirection.endToStart
          : DismissDirection.none,
      // The delete is permanent on this device *and* writes a server tombstone,
      // with no undo — too much to hang off a stray swipe.
      confirmDismiss: onDismissed == null ? null : (_) => _confirmDelete(context),
      onDismissed: (_) => onDismissed?.call(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.error,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ride.name,
                        style: theme.textTheme.titleLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              FormatUtils.formatDate(ride.startTime),
                              style: theme.textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (ride.isPendingUpload) ...[
                            const SizedBox(width: 8),
                            PendingSyncPill(error: ride.uploadError),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          // Expanded rather than spaceAround: a long value used
                          // to have nothing stopping it overflowing the row.
                          Expanded(
                            child: _StatChip(
                              icon: Icons.straighten,
                              value: FormatUtils.formatDistance(
                                ride.distanceMeters,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _StatChip(
                              icon: Icons.timer,
                              value: FormatUtils.formatDurationShort(
                                ride.movingTime ?? ride.duration,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _StatChip(
                              icon: Icons.speed,
                              value: FormatUtils.formatSpeed(ride.avgSpeedKmh),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (outline != null) ...[
                  const SizedBox(width: 12),
                  RouteOutline(
                    outline: outline,
                    // Dimmed for a ride the server has not seen: the shape is
                    // derived locally and will be replaced by the server's once
                    // it uploads.
                    color: ride.isPendingUpload
                        ? Colors.white38
                        : theme.colorScheme.primary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String value;

  const _StatChip({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: theme.colorScheme.primary),
        const SizedBox(width: 4),
        // Flexible with an ellipsis, because three of these plus a thumbnail on
        // a 360pt phone is genuinely tight — a long distance used to overflow
        // the row rather than truncate.
        Flexible(
          child: Text(
            value,
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
        ),
      ],
    );
  }
}
