namespace RideJournal.Application.DTOs.Rides;

/// <summary>
/// A normalized route point, sent only on the ride detail response — it is what
/// the speed and elevation charts plot.
/// </summary>
public class NormalizedRoutePointDto
{
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public double Altitude { get; set; }
    public double Speed { get; set; }
    public DateTime Timestamp { get; set; }
    public double CumulativeDistanceMeters { get; set; }
    public double SegmentSpeedKmh { get; set; }
    public double SmoothedAltitudeMeters { get; set; }
    public double GradePercent { get; set; }
    public bool IsMoving { get; set; }
}
