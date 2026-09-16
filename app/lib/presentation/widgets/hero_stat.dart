import 'package:flutter/material.dart';

/// One of the three numbers the ride detail screen leads with.
///
/// No icon, on purpose: at 28pt the number is the identifier and a glyph beside
/// it is noise. That is also why this is a separate widget rather than a variant
/// of [StatTile] — icon-over-value-over-label centred is a different layout, and
/// one widget with two disjoint ones is worse than two widgets.
class HeroStat extends StatelessWidget {
  final String value;
  final String? unit;
  final String label;

  const HeroStat({
    super.key,
    required this.value,
    this.unit,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          // Baseline, not centre: a 12pt unit centred against a 28pt number
          // floats visibly above the digits it belongs to.
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                style: theme.textTheme.headlineLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (unit != null) ...[
              const SizedBox(width: 3),
              Text(unit!, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label.toUpperCase(),
          style: theme.textTheme.bodySmall?.copyWith(letterSpacing: 0.6),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
