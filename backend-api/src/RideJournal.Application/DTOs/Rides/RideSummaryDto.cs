using RideJournal.Application.DTOs.Users;
using RideJournal.Domain.Enums;

namespace RideJournal.Application.DTOs.Rides;

/// <summary>
/// A ride list row. Deliberately has no <c>RoutePoints</c>: the list endpoints
/// used to ship every point of every ride, which for a page of 20 long rides is
/// tens of megabytes to render three numbers and a name. Clients fetch the track
/// from <c>GET /api/rides/{id}</c> when the user actually opens a ride.
/// </summary>
public class RideSummaryDto
{
    public string Id { get; set; } = string.Empty;
    public string UserId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public DateTime StartTime { get; set; }
    public double DistanceMeters { get; set; }

    /// <summary>Wall-clock total, from the first fix to the last.</summary>
    public long DurationMs { get; set; }

    /// <summary>Null until the ride has been evaluated; clients render "—", not 0.</summary>
    public long? MovingTimeMs { get; set; }

    public long? StoppedTimeMs { get; set; }

    /// <summary>
    /// Distance over moving time once evaluated, matching how riding apps report
    /// average speed. Before evaluation this is the device's own estimate.
    /// </summary>
    public double AvgSpeedKmh { get; set; }

    public double MaxSpeedKmh { get; set; }
    public double ElevationGainMeters { get; set; }
    public double? ElevationLossMeters { get; set; }
    public RideVisibility Visibility { get; set; }

    /// <summary>
    /// SVG path data in a 0..100 box, for the route thumbnail. Null for a ride
    /// that has not been evaluated yet or has too few points to draw.
    /// </summary>
    public string? RouteOutline { get; set; }

    public int PointCount { get; set; }

    /// <summary>Null means every number above is the device's estimate, not the server's.</summary>
    public DateTime? EvaluatedAt { get; set; }

    public DateTime UpdatedAt { get; set; }
    public DateTime ServerUpdatedAt { get; set; }

    /// <summary>
    /// Who rode it. Populated only by the feed, where rows belong to other people;
    /// null everywhere else, which is what keeps "my rides" from captioning every
    /// row with the reader's own name.
    /// </summary>
    public UserSummaryDto? Rider { get; set; }
}
