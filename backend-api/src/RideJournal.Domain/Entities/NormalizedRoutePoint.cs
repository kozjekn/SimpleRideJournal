namespace RideJournal.Domain.Entities;

/// <summary>
/// A route point after the normalization pipe: outliers dropped, altitude
/// smoothed, and the per-point values the charts and the summary evaluator need
/// precomputed. Stored alongside the raw track rather than replacing it.
/// </summary>
public class NormalizedRoutePoint
{
    public double Latitude { get; set; }
    public double Longitude { get; set; }

    /// <summary>Altitude as recorded, kept for comparison against the smoothed value.</summary>
    public double Altitude { get; set; }

    /// <summary>GPS-reported speed in m/s, as recorded.</summary>
    public double Speed { get; set; }

    public DateTime Timestamp { get; set; }

    /// <summary>
    /// Distance from the ride start along the track. Precomputed because an
    /// elevation-over-distance chart would otherwise recompute it over every point
    /// on every rebuild.
    /// </summary>
    public double CumulativeDistanceMeters { get; set; }

    /// <summary>
    /// Speed over the segment ending at this point, in km/h. Derived from position
    /// and time rather than the GPS speed field, which several Android devices and
    /// most browsers never populate.
    /// </summary>
    public double SegmentSpeedKmh { get; set; }

    /// <summary>
    /// Altitude after the moving-average pass. This, not <see cref="Altitude"/>, is
    /// what elevation gain is summed from — raw GPS altitude jitters by several
    /// metres per fix and a naive sum of positive deltas turns that jitter into
    /// hundreds of metres of phantom climb.
    /// </summary>
    public double SmoothedAltitudeMeters { get; set; }

    /// <summary>Gradient over the segment ending at this point, in percent.</summary>
    public double GradePercent { get; set; }

    /// <summary>
    /// Whether the rider counts as moving here. Drives the moving/stopped split.
    /// </summary>
    public bool IsMoving { get; set; }
}
