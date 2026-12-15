namespace RideJournal.Application.Services;

/// <summary>
/// Thresholds for the evaluation pipeline. Gathered in one place because the
/// client mirrors several of them (see the app's <c>moving_time_calculator.dart</c>)
/// and two sets of numbers drifting apart shows up to a rider as a stat that
/// changes when a ride finishes uploading.
/// </summary>
public static class RideEvaluationConstants
{
    // ── Outlier rejection ────────────────────────────────────────────────────

    /// <summary>
    /// A segment implying a speed above this is treated as a GPS jump, not
    /// travel. 300 km/h is well past anything a motorcycle does on a road and
    /// well below the hundreds of km/s a cold-start fix in the wrong hemisphere
    /// implies, so it separates the two without judging the riding.
    /// </summary>
    public const double MaxPlausibleSpeedKmh = 300.0;

    /// <summary>
    /// Two fixes closer together in time than this are treated as one: a sub-second
    /// gap makes the derived speed dominated by position noise rather than motion.
    /// </summary>
    public const double MinSegmentSeconds = 0.2;

    /// <summary>
    /// A single fix this far from both its neighbours, when they are close to each
    /// other, is a spike rather than a detour.
    /// </summary>
    public const double SpikeRejectionMeters = 100.0;

    // ── Altitude smoothing ──────────────────────────────────────────────────

    /// <summary>
    /// Window for the centred moving average over altitude. Raw GPS altitude
    /// jitters by several metres per fix, and elevation gain is a sum of positive
    /// deltas, so unsmoothed jitter accumulates into hundreds of metres of climb
    /// that never happened. Odd so the window is symmetric about each point.
    /// </summary>
    public const int AltitudeSmoothingWindow = 9;

    /// <summary>
    /// Altitude changes smaller than this are discarded before summing gain and
    /// loss. Smoothing reduces the jitter but does not remove it; this is the
    /// second half of the same defence.
    /// </summary>
    public const double MinElevationDeltaMeters = 1.0;

    // ── Moving / stopped split ──────────────────────────────────────────────

    /// <summary>
    /// Below this the rider counts as stopped. 1 m/s (3.6 km/h) is slower than
    /// walking, so it catches traffic lights and photo stops without counting slow
    /// manoeuvring as a stop.
    /// </summary>
    public const double StoppedSpeedThresholdMs = 1.0;

    /// <summary>
    /// A below-threshold stretch shorter than this stays counted as moving.
    /// Without it a single noisy fix at a roundabout splits one moving stretch
    /// into three and the moving/stopped numbers flap between uploads of the same
    /// ride.
    /// </summary>
    public const double MinStopSeconds = 10.0;

    /// <summary>
    /// A gap longer than this contributes to neither moving nor stopped time: the
    /// recorder was suspended, and the rider was not necessarily standing still
    /// for it. It still counts toward wall-clock duration.
    /// </summary>
    public const double MaxSegmentGapSeconds = 300.0;

    // ── Route outline ───────────────────────────────────────────────────────

    /// <summary>
    /// Vertex budget for the thumbnail path. 64 is more than enough shape for a
    /// 56 px square and keeps the string around half a kilobyte, which is what
    /// makes it affordable inline on every list row.
    /// </summary>
    public const int OutlineMaxPoints = 64;

    /// <summary>Coordinate space the outline is normalized into.</summary>
    public const double OutlineBoxSize = 100.0;

    // ── Worker ──────────────────────────────────────────────────────────────

    /// <summary>
    /// Attempts before a ride is given up on. A ride that has failed this many
    /// times will keep failing; retrying it forever burns CPU and hides the bug.
    /// </summary>
    public const int MaxEvaluationAttempts = 3;
}
