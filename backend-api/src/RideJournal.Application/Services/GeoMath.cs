namespace RideJournal.Application.Services;

/// <summary>
/// Geodesic helpers. Ported from the client's <c>distance_calculator.dart</c>,
/// including its earth radius, so a ride's client-computed distance and the
/// server's re-computation agree to within the difference the normalization pass
/// itself makes — any other radius would show up as a distance that shifts for
/// no visible reason once evaluation lands.
/// </summary>
public static class GeoMath
{
    public const double EarthRadiusMeters = 6_371_000.0;

    public static double ToRadians(double degrees) => degrees * Math.PI / 180.0;

    /// <summary>Great-circle distance in metres.</summary>
    public static double Haversine(double lat1, double lon1, double lat2, double lon2)
    {
        var dLat = ToRadians(lat2 - lat1);
        var dLon = ToRadians(lon2 - lon1);

        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2)
                + Math.Cos(ToRadians(lat1)) * Math.Cos(ToRadians(lat2))
                  * Math.Sin(dLon / 2) * Math.Sin(dLon / 2);

        var c = 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));
        return EarthRadiusMeters * c;
    }

    /// <summary>
    /// Projects a longitude onto the same metric scale as latitude for the given
    /// reference latitude. Used when a route's shape matters rather than its
    /// position: at 46°N a degree of longitude is only ~0.69 of a degree of
    /// latitude, so plotting raw lat/lon stretches every route horizontally.
    /// </summary>
    public static double LongitudeScale(double referenceLatitudeDegrees) =>
        Math.Cos(ToRadians(referenceLatitudeDegrees));
}
