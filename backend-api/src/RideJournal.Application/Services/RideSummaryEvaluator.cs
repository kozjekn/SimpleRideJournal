using RideJournal.Application.Interfaces;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Models;

namespace RideJournal.Application.Services;

/// <inheritdoc />
public class RideSummaryEvaluator : IRideSummaryEvaluator
{
    public RideEvaluationSummary Evaluate(IReadOnlyList<NormalizedRoutePoint> points)
    {
        if (points.Count < 2) return RideEvaluationSummary.Empty;

        ApplyMinimumStopDuration(points);

        var totalMs = (long)(points[^1].Timestamp - points[0].Timestamp).TotalMilliseconds;
        var (movingMs, stoppedMs) = SplitTime(points);
        var (gain, loss) = Elevation(points);

        var distance = points[^1].CumulativeDistanceMeters;

        // Over moving time, not total. Fall back to total when nothing counted as
        // moving, so a ride that is somehow all stops still reports a number rather
        // than a divide-by-zero zero.
        var speedBasisMs = movingMs > 0 ? movingMs : totalMs;
        var avgSpeedKmh = speedBasisMs > 0
            ? distance / 1000.0 / (speedBasisMs / 3_600_000.0)
            : 0.0;

        return new RideEvaluationSummary
        {
            DistanceMeters = distance,
            TotalTimeMs = totalMs,
            MovingTimeMs = movingMs,
            StoppedTimeMs = stoppedMs,
            AvgSpeedKmh = avgSpeedKmh,
            MaxSpeedKmh = points.Max(p => p.SegmentSpeedKmh),
            ElevationGainMeters = gain,
            ElevationLossMeters = loss,
        };
    }

    /// <summary>
    /// Promotes short below-threshold runs back to moving.
    /// </summary>
    /// <remarks>
    /// Without this a single noisy fix at a roundabout splits one moving stretch
    /// into three, and the moving/stopped split of the same ride comes out
    /// differently depending on where the noise landed. A stop has to last
    /// <see cref="RideEvaluationConstants.MinStopSeconds"/> to count as one.
    /// Mutates in place: these points are about to be persisted, and the charts
    /// should show the same moving state the summary was computed from.
    /// </remarks>
    private static void ApplyMinimumStopDuration(IReadOnlyList<NormalizedRoutePoint> points)
    {
        var runStart = 0;

        for (var i = 1; i <= points.Count; i++)
        {
            var runEnded = i == points.Count || points[i].IsMoving != points[runStart].IsMoving;
            if (!runEnded) continue;

            if (!points[runStart].IsMoving)
            {
                var runSeconds =
                    (points[i - 1].Timestamp - points[runStart].Timestamp).TotalSeconds;
                if (runSeconds < RideEvaluationConstants.MinStopSeconds)
                {
                    for (var j = runStart; j < i; j++) points[j].IsMoving = true;
                }
            }

            runStart = i;
        }
    }

    private static (long MovingMs, long StoppedMs) SplitTime(
        IReadOnlyList<NormalizedRoutePoint> points)
    {
        var movingMs = 0L;
        var stoppedMs = 0L;

        for (var i = 1; i < points.Count; i++)
        {
            var seconds = (points[i].Timestamp - points[i - 1].Timestamp).TotalSeconds;

            // A long gap means the recorder was suspended, not that the rider stood
            // still for it. Counting it as stopped time would make an overnight gap
            // dominate the ride; it still counts toward wall-clock duration.
            if (seconds > RideEvaluationConstants.MaxSegmentGapSeconds) continue;

            var ms = (long)(seconds * 1000);
            if (points[i].IsMoving) movingMs += ms;
            else stoppedMs += ms;
        }

        return (movingMs, stoppedMs);
    }

    /// <summary>
    /// Sums smoothed altitude deltas, ignoring anything below the noise floor.
    /// </summary>
    /// <remarks>
    /// Runs against a carried reference altitude rather than point-to-point, so a
    /// long steady climb made of sub-threshold steps is still counted — a naive
    /// per-step filter would discard the whole climb one metre at a time.
    /// </remarks>
    private static (double Gain, double Loss) Elevation(
        IReadOnlyList<NormalizedRoutePoint> points)
    {
        var gain = 0.0;
        var loss = 0.0;
        var reference = points[0].SmoothedAltitudeMeters;

        foreach (var point in points)
        {
            var delta = point.SmoothedAltitudeMeters - reference;
            if (Math.Abs(delta) < RideEvaluationConstants.MinElevationDeltaMeters) continue;

            if (delta > 0) gain += delta;
            else loss += -delta;

            reference = point.SmoothedAltitudeMeters;
        }

        return (gain, loss);
    }
}
