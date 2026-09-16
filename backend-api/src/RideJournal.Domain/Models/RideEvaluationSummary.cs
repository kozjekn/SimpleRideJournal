namespace RideJournal.Domain.Models;

/// <summary>
/// Output of the summary evaluator. A record rather than a mutated
/// <c>Ride</c> so the evaluator can be tested and reasoned about without a
/// document, and so the pipeline decides which fields actually get written.
/// </summary>
public record RideEvaluationSummary
{
    public double DistanceMeters { get; init; }

    /// <summary>Wall clock from the first fix to the last.</summary>
    public long TotalTimeMs { get; init; }

    public long MovingTimeMs { get; init; }
    public long StoppedTimeMs { get; init; }

    /// <summary>
    /// Distance over moving time. This is what riding apps label "average speed";
    /// a total-time average of a ride with a long lunch stop reads as implausibly
    /// slow.
    /// </summary>
    public double AvgSpeedKmh { get; init; }

    public double MaxSpeedKmh { get; init; }
    public double ElevationGainMeters { get; init; }
    public double ElevationLossMeters { get; init; }

    public static RideEvaluationSummary Empty { get; } = new();
}
