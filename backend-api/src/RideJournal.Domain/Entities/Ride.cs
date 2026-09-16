using RideJournal.Domain.Enums;

namespace RideJournal.Domain.Entities;

public class Ride
{
    public string Id { get; set; } = string.Empty;
    public string UserId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public double DistanceMeters { get; set; }
    public long DurationMs { get; set; }
    public double AvgSpeedKmh { get; set; }
    public double MaxSpeedKmh { get; set; }
    public double ElevationGainMeters { get; set; }
    public DateTime StartTime { get; set; }
    public DateTime? EndTime { get; set; }

    /// <summary>
    /// The track exactly as the device recorded it. Never rewritten — it is the
    /// user's data, and the evaluation pipeline writes <see cref="NormalizedPoints"/>
    /// alongside it so a change to the normalizer can always be re-run from source.
    /// </summary>
    public List<RoutePoint> RoutePoints { get; set; } = new();

    public RideVisibility Visibility { get; set; } = RideVisibility.Private;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>
    /// The client's logical version of this ride, used only for conflict
    /// resolution (last writer by client clock wins).
    /// </summary>
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>
    /// Server-clock write timestamp, stamped by the repository on every write.
    /// <see cref="UpdatedAt"/> comes from the pushing device, so a device whose
    /// clock runs behind would produce an ordering no other reader can trust.
    /// </summary>
    public DateTime ServerUpdatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>
    /// Soft-delete tombstone. Deletes must outlive the row so a client that still
    /// has the ride cached cannot re-create it, so rows are never removed outright.
    /// </summary>
    public DateTime? DeletedAt { get; set; }

    // ── Evaluation output ────────────────────────────────────────────────────
    // Written only by the background evaluation pipeline. Clients never send
    // these: a device that could set EvaluatedAt could mark its own raw numbers
    // as server-verified.

    /// <summary>Time in motion, per <c>RideEvaluationConstants</c>' thresholds.</summary>
    public long? MovingTimeMs { get; set; }

    /// <summary>Time stopped. Always <see cref="DurationMs"/> minus <see cref="MovingTimeMs"/>.</summary>
    public long? StoppedTimeMs { get; set; }

    /// <summary>Total descent, the counterpart to <see cref="ElevationGainMeters"/>.</summary>
    public double? ElevationLossMeters { get; set; }

    /// <summary>
    /// Cached <c>RoutePoints.Count</c>, so the list projection can report a point
    /// count without reading the track off disk — which is the entire reason the
    /// projection exists.
    /// </summary>
    public int PointCount { get; set; }

    /// <summary>
    /// The track after outlier rejection, altitude smoothing and per-point
    /// derivation. Empty until the ride has been evaluated.
    /// </summary>
    public List<NormalizedRoutePoint> NormalizedPoints { get; set; } = new();

    /// <summary>
    /// SVG path data ("M0,61L4,58L9,52…") in a normalized 0..100 box with aspect
    /// preserved — path data, not an SVG document. Drawn by the client as a route
    /// thumbnail, which is why it has to survive on a list row with no points.
    /// Null when the track has fewer than two distinct positions.
    /// </summary>
    public string? RouteOutline { get; set; }

    /// <summary>
    /// When evaluation last succeeded. Null means the summary fields are still the
    /// device's own recording-time estimates, which the client labels as such.
    /// Every pre-existing ride is null, so the background worker backfills them.
    /// </summary>
    public DateTime? EvaluatedAt { get; set; }

    /// <summary>Incremented on each claim, so a poison ride can be given up on.</summary>
    public int EvaluationAttempts { get; set; }

    /// <summary>
    /// Set once <see cref="EvaluationAttempts"/> passes the cap. Excluded from the
    /// claim query from then on: a ride that has failed repeatedly will keep
    /// failing, and retrying it forever hides the problem and burns CPU.
    /// </summary>
    public DateTime? EvaluationFailedAt { get; set; }

    /// <summary>
    /// Opaque capability token for the public share link, or null when no link has
    /// been issued. Deliberately independent of <see cref="Visibility"/>: sending a
    /// ride to one person must not also publish it to the followers feed.
    /// </summary>
    public string? ShareToken { get; set; }
}
