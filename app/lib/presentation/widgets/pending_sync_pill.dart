import 'package:flutter/material.dart';

/// "Not synced yet", as a pill rather than a bare icon.
///
/// The previous badge was a 14px cloud-off glyph whose only explanation was a
/// tooltip — and on a phone there is no hover to reveal one, so it read as
/// decoration.
class PendingSyncPill extends StatelessWidget {
  /// Set when the server refused the ride outright, which needs a different
  /// colour and a different word: "not synced" implies it still will be.
  final String? error;

  const PendingSyncPill({super.key, this.error});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = error != null;
    final color = failed ? theme.colorScheme.error : theme.colorScheme.outline;

    return Tooltip(
      message: error ?? 'Waiting to upload',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failed ? Icons.error_outline : Icons.cloud_off,
              size: 13,
              color: color,
              semanticLabel: failed ? 'Upload failed' : 'Not synced yet',
            ),
            const SizedBox(width: 5),
            Text(
              failed ? 'Failed' : 'Not synced',
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
