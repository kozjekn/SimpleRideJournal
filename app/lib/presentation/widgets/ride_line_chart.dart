import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:ride_journal/core/utils/format_utils.dart';
import 'package:ride_journal/core/utils/ride_series.dart';

/// A ride's speed or elevation over elapsed time.
///
/// One parameterised widget rather than one per series: they differ only in
/// data, colour, unit and formatter, and two copies of the axis and touch
/// configuration would drift apart. It takes [ChartPoint]s rather than a ride,
/// so plotting against distance later is a new series builder rather than a
/// rewrite of this.
class RideLineChart extends StatefulWidget {
  final String title;
  final List<ChartPoint> points;
  final Color lineColor;
  final String Function(double value) valueLabel;

  const RideLineChart({
    super.key,
    required this.title,
    required this.points,
    required this.lineColor,
    required this.valueLabel,
  });

  @override
  State<RideLineChart> createState() => _RideLineChartState();
}

class _RideLineChartState extends State<RideLineChart> {
  late List<FlSpot> _spots;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void didUpdateWidget(RideLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points != widget.points) _rebuild();
  }

  /// Smoothed then downsampled, in that order and never in `build`.
  ///
  /// Downsampling first would average across already-thinned samples and flatten
  /// real peaks; doing either per frame would run an O(n) pass over 11k points
  /// on every rebuild.
  void _rebuild() {
    final reduced = RideSeries.downsample(
      RideSeries.smooth(widget.points),
      RideSeries.targetSamples,
    );
    _spots = [for (final point in reduced) FlSpot(point.x, point.y)];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxX = _spots.isEmpty ? 1.0 : _spots.last.x;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            SizedBox(
              height: 160,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: maxX,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) =>
                        const FlLine(color: Colors.white12, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 38,
                        getTitlesWidget: (value, meta) => Text(
                          value.toStringAsFixed(0),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 26,
                        // Four labels at most: more than that and they collide
                        // on a phone.
                        interval: maxX / 4,
                        getTitlesWidget: (value, meta) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            FormatUtils.formatElapsedAxis(
                              Duration(seconds: value.round()),
                            ),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) =>
                          theme.colorScheme.surface.withValues(alpha: 0.95),
                      getTooltipItems: (spots) => [
                        for (final spot in spots)
                          LineTooltipItem(
                            '${widget.valueLabel(spot.y)}\n'
                            '${FormatUtils.formatDurationClock(Duration(seconds: spot.x.round()))}',
                            theme.textTheme.bodySmall ?? const TextStyle(),
                          ),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: _spots,
                      color: widget.lineColor,
                      barWidth: 2,
                      isCurved: true,
                      // Above ~0.3 an overshoot on a sharp change can dip the
                      // curve below zero, which reads as the rider going
                      // backwards.
                      curveSmoothness: 0.2,
                      preventCurveOverShooting: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            widget.lineColor.withValues(alpha: 0.28),
                            widget.lineColor.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
