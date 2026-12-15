using RideJournal.Domain.Enums;

namespace RideJournal.Application.DTOs.Rides;

public class RideDto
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
    public List<RoutePointDto> RoutePoints { get; set; } = new();
    public RideVisibility Visibility { get; set; }
    public DateTime CreatedAt { get; set; }

    /// <summary>Client's logical version; used for conflict resolution.</summary>
    public DateTime UpdatedAt { get; set; }

    /// <summary>Server-clock write time. Read-only for clients.</summary>
    public DateTime ServerUpdatedAt { get; set; }

    // ── Evaluation output, server-owned ──────────────────────────────────────
    // Clients must not send these back; CreateRideRequest deliberately has no
    // equivalents, so there is no inbound path for them.

    public long? MovingTimeMs { get; set; }
    public long? StoppedTimeMs { get; set; }
    public double? ElevationLossMeters { get; set; }
    public int PointCount { get; set; }

    /// <summary>
    /// The normalized track. This, not <see cref="RoutePoints"/>, is what the
    /// speed and elevation charts plot. Empty until the ride is evaluated, in
    /// which case clients fall back to the raw track.
    /// </summary>
    public List<NormalizedRoutePointDto> NormalizedPoints { get; set; } = new();

    /// <summary>SVG path data in a 0..100 box for the route thumbnail.</summary>
    public string? RouteOutline { get; set; }

    /// <summary>Null means the summary fields are the recording device's estimates.</summary>
    public DateTime? EvaluatedAt { get; set; }
}
