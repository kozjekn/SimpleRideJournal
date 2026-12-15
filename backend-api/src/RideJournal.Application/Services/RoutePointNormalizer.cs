using RideJournal.Application.Interfaces;
using RideJournal.Domain.Entities;

namespace RideJournal.Application.Services;

/// <inheritdoc />
public class RoutePointNormalizer : IRoutePointNormalizer
{
    public List<NormalizedRoutePoint> Normalize(IReadOnlyList<RoutePoint> points)
    {
        if (points.Count == 0) return new List<NormalizedRoutePoint>();

        // Fixes can arrive out of order: the recorder batches writes and stamps
        // each point with the OS's fix time rather than the write time, so a late
        // batch can interleave. Everything downstream assumes monotonic time.
        var ordered = points.OrderBy(p => p.Timestamp).ToList();

        var kept = RejectOutliers(ordered);
        if (kept.Count == 0) return new List<NormalizedRoutePoint>();

        var smoothedAltitudes = SmoothAltitudes(kept);
        return Derive(kept, smoothedAltitudes);
    }

    /// <summary>
    /// Drops fixes that cannot be travel. Walks forward from the last *accepted*
    /// point rather than the previous input point, so a run of bad fixes is
    /// rejected as a run instead of the first good fix after it looking like the
    /// outlier.
    /// </summary>
    private static List<RoutePoint> RejectOutliers(List<RoutePoint> ordered)
    {
        var kept = new List<RoutePoint> { ordered[0] };

        for (var i = 1; i < ordered.Count; i++)
        {
            var candidate = ordered[i];
            var previous = kept[^1];

            var seconds = (candidate.Timestamp - previous.Timestamp).TotalSeconds;
            if (seconds < RideEvaluationConstants.MinSegmentSeconds)
            {
                // Too close in time to say anything about: the implied speed would
                // be position noise divided by almost zero.
                continue;
            }

            var metres = GeoMath.Haversine(
                previous.Latitude, previous.Longitude,
                candidate.Latitude, candidate.Longitude);

            var impliedKmh = metres / seconds * 3.6;
            if (impliedKmh > RideEvaluationConstants.MaxPlausibleSpeedKmh)
            {
                // A jump, not travel. Keeping it would add its whole length to the
                // distance and spike the max speed.
                continue;
            }

            // A lone point far from both neighbours, where the neighbours are close
            // to each other, is a spike: the track leaves and returns with no time
            // to have done so.
            if (i + 1 < ordered.Count && IsSpike(previous, candidate, ordered[i + 1]))
                continue;

            kept.Add(candidate);
        }

        return kept;
    }

    private static bool IsSpike(RoutePoint before, RoutePoint candidate, RoutePoint after)
    {
        var toCandidate = GeoMath.Haversine(
            before.Latitude, before.Longitude, candidate.Latitude, candidate.Longitude);
        if (toCandidate < RideEvaluationConstants.SpikeRejectionMeters) return false;

        var fromCandidate = GeoMath.Haversine(
            candidate.Latitude, candidate.Longitude, after.Latitude, after.Longitude);
        if (fromCandidate < RideEvaluationConstants.SpikeRejectionMeters) return false;

        var acrossCandidate = GeoMath.Haversine(
            before.Latitude, before.Longitude, after.Latitude, after.Longitude);

        // The detour is an order of magnitude longer than going straight there, so
        // the middle point is noise rather than a real leg.
        return acrossCandidate * 10 < toCandidate + fromCandidate;
    }

    /// <summary>
    /// Centred moving average over altitude, with the window clamped at both ends.
    /// Clamping rather than zero-padding: padding with zeros puts a false cliff at
    /// the start and end of every ride, which is exactly where a gain sum would
    /// pick it up.
    /// </summary>
    private static double[] SmoothAltitudes(List<RoutePoint> kept)
    {
        var window = RideEvaluationConstants.AltitudeSmoothingWindow;
        var half = window / 2;
        var smoothed = new double[kept.Count];

        for (var i = 0; i < kept.Count; i++)
        {
            var from = Math.Max(0, i - half);
            var to = Math.Min(kept.Count - 1, i + half);

            var sum = 0.0;
            for (var j = from; j <= to; j++) sum += kept[j].Altitude;
            smoothed[i] = sum / (to - from + 1);
        }

        return smoothed;
    }

    private static List<NormalizedRoutePoint> Derive(
        List<RoutePoint> kept, double[] smoothedAltitudes)
    {
        var result = new List<NormalizedRoutePoint>(kept.Count);
        var cumulative = 0.0;

        for (var i = 0; i < kept.Count; i++)
        {
            var point = kept[i];
            var segmentMetres = 0.0;
            var segmentSeconds = 0.0;

            if (i > 0)
            {
                var previous = kept[i - 1];
                segmentMetres = GeoMath.Haversine(
                    previous.Latitude, previous.Longitude, point.Latitude, point.Longitude);
                segmentSeconds = (point.Timestamp - previous.Timestamp).TotalSeconds;
                cumulative += segmentMetres;
            }

            // Derived from position and time, not from RoutePoint.Speed: several
            // Android devices and most browsers never populate the sensor field, so
            // a track that relied on it would chart a flat zero line.
            var segmentSpeedKmh = segmentSeconds > 0
                ? segmentMetres / segmentSeconds * 3.6
                : 0.0;

            var rise = i > 0 ? smoothedAltitudes[i] - smoothedAltitudes[i - 1] : 0.0;
            var gradePercent = segmentMetres > 0 ? rise / segmentMetres * 100.0 : 0.0;

            result.Add(new NormalizedRoutePoint
            {
                Latitude = point.Latitude,
                Longitude = point.Longitude,
                Altitude = point.Altitude,
                Speed = point.Speed,
                Timestamp = point.Timestamp,
                CumulativeDistanceMeters = cumulative,
                SegmentSpeedKmh = segmentSpeedKmh,
                SmoothedAltitudeMeters = smoothedAltitudes[i],
                GradePercent = gradePercent,
                // Provisional. The evaluator re-decides this with the
                // minimum-stop-duration rule, which needs the whole sequence.
                IsMoving = segmentSpeedKmh / 3.6 >= RideEvaluationConstants.StoppedSpeedThresholdMs,
            });
        }

        // The first point has no preceding segment, so it has no speed of its own.
        // Inheriting the second point's state keeps a ride that starts already
        // rolling from opening with a phantom stopped sample.
        if (result.Count > 1) result[0].IsMoving = result[1].IsMoving;

        return result;
    }
}
