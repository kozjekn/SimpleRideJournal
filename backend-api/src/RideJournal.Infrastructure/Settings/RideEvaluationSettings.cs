namespace RideJournal.Infrastructure.Settings;

public class RideEvaluationSettings
{
    /// <summary>
    /// Lets the worker be turned off without a redeploy — useful if a bad
    /// normalizer ships, since evaluation rewrites stats on every existing ride.
    /// </summary>
    public bool Enabled { get; set; } = true;

    /// <summary>
    /// How long to wait for a hint before polling anyway. The poll is what
    /// backfills rides that predate this feature and recovers anything whose hint
    /// was dropped or lost to a restart.
    /// </summary>
    public int PollIntervalSeconds { get; set; } = 30;

    /// <summary>
    /// Rides claimed per pass. Small on purpose: the pass is sequential and each
    /// ride holds a full track in memory.
    /// </summary>
    public int BatchSize { get; set; } = 10;
}
