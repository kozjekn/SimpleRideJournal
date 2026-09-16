using RideJournal.Domain.Entities;

namespace RideJournal.Tests.Unit.Services;

/// <summary>
/// Builds synthetic tracks for the evaluation tests. Positions move in latitude
/// only, so a segment's distance is a simple function of its latitude step and
/// every expected value in the tests can be derived by hand.
/// </summary>
internal class RideTrackBuilder
{
    /// <summary>~111.19 m per 0.001 degrees of latitude, anywhere.</summary>
    public const double MetresPerMilliDegreeLatitude = 111.19;

    private static readonly DateTime Origin =
        new(2026, 5, 4, 7, 0, 0, DateTimeKind.Utc);

    private readonly List<RoutePoint> _points = new();
    private double _latitude = 46.0;
    private double _seconds;

    public RideTrackBuilder At(double latitude, double altitude = 300, double seconds = 0)
    {
        _latitude = latitude;
        _seconds = seconds;
        _points.Add(new RoutePoint
        {
            Latitude = latitude,
            Longitude = 14.0,
            Altitude = altitude,
            Speed = 0,
            Timestamp = Origin.AddSeconds(seconds),
        });
        return this;
    }

    /// <summary>Adds a point <paramref name="afterSeconds"/> later, moved north.</summary>
    public RideTrackBuilder Step(
        double milliDegreesNorth, double afterSeconds, double altitude = 300)
    {
        _latitude += milliDegreesNorth / 1000.0;
        _seconds += afterSeconds;
        _points.Add(new RoutePoint
        {
            Latitude = _latitude,
            Longitude = 14.0,
            Altitude = altitude,
            Speed = 0,
            Timestamp = Origin.AddSeconds(_seconds),
        });
        return this;
    }

    /// <summary>Repeats <see cref="Step"/>, for building a long steady stretch.</summary>
    public RideTrackBuilder Steps(
        int count, double milliDegreesNorth, double afterSeconds, double altitude = 300)
    {
        for (var i = 0; i < count; i++) Step(milliDegreesNorth, afterSeconds, altitude);
        return this;
    }

    /// <summary>A point at the current position, so time passes but nothing moves.</summary>
    public RideTrackBuilder Wait(double seconds, double altitude = 300)
        => Step(0, seconds, altitude);

    public RideTrackBuilder Waits(int count, double seconds, double altitude = 300)
    {
        for (var i = 0; i < count; i++) Wait(seconds, altitude);
        return this;
    }

    /// <summary>A single wild fix, for the outlier tests.</summary>
    public RideTrackBuilder Jump(double toLatitude, double afterSeconds)
    {
        _seconds += afterSeconds;
        _points.Add(new RoutePoint
        {
            Latitude = toLatitude,
            Longitude = 14.0,
            Altitude = 300,
            Speed = 0,
            Timestamp = Origin.AddSeconds(_seconds),
        });
        return this;
    }

    public List<RoutePoint> Build() => _points;
}
