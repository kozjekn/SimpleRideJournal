using RideJournal.Domain.Enums;

namespace RideJournal.Domain.ReadModels;

/// <summary>
/// A ride with its track left behind — everything a list row needs and nothing
/// more. Read through a Mongo projection that excludes <c>RoutePoints</c> and
/// <c>NormalizedPoints</c>, so a 3 h ride (~11 k points, ~1.6 MB) costs a list
/// query nothing.
/// </summary>
public class RideSummary
{
    public string Id { get; set; } = string.Empty;
    public string UserId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public DateTime StartTime { get; set; }
    public double DistanceMeters { get; set; }
    public long DurationMs { get; set; }
    public long? MovingTimeMs { get; set; }
    public long? StoppedTimeMs { get; set; }
    public double AvgSpeedKmh { get; set; }
    public double MaxSpeedKmh { get; set; }
    public double ElevationGainMeters { get; set; }
    public double? ElevationLossMeters { get; set; }
    public RideVisibility Visibility { get; set; }
    public string? RouteOutline { get; set; }
    public int PointCount { get; set; }
    public DateTime? EvaluatedAt { get; set; }
    public DateTime UpdatedAt { get; set; }
    public DateTime ServerUpdatedAt { get; set; }
}
