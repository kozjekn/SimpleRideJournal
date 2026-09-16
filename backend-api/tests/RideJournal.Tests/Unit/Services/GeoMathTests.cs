using FluentAssertions;
using RideJournal.Application.Services;

namespace RideJournal.Tests.Unit.Services;

public class GeoMathTests
{
    [Fact]
    public void Haversine_Should_Be_Zero_For_The_Same_Point()
    {
        GeoMath.Haversine(46.0569, 14.5058, 46.0569, 14.5058).Should().Be(0);
    }

    [Fact]
    public void Haversine_Should_Match_A_Known_Distance()
    {
        // One degree of latitude is 2*pi*R/360 by construction, independent of
        // longitude — the one distance that can be checked against the radius
        // rather than against a map.
        var oneDegreeOfLatitude = GeoMath.Haversine(0, 0, 1, 0);

        oneDegreeOfLatitude.Should().BeApproximately(
            2 * Math.PI * GeoMath.EarthRadiusMeters / 360, 0.5);
    }

    [Fact]
    public void Haversine_Should_Be_Accurate_At_Ride_Scale()
    {
        // A single GPS step: 0.001 degrees of latitude, which is the scale every
        // distance in a ride is actually accumulated from.
        GeoMath.Haversine(46.0, 14.0, 46.001, 14.0)
            .Should().BeApproximately(111.19, 0.05);
    }

    [Fact]
    public void Haversine_Should_Be_Symmetric()
    {
        var there = GeoMath.Haversine(46.05, 14.50, 46.06, 14.51);
        var back = GeoMath.Haversine(46.06, 14.51, 46.05, 14.50);

        there.Should().BeApproximately(back, 1e-9);
    }

    [Fact]
    public void Haversine_Should_Use_The_Same_Earth_Radius_As_The_Client()
    {
        // The client computes distance with 6371000 m (distance_calculator.dart).
        // A different radius here would make a ride's distance shift by a fraction
        // of a percent the moment evaluation lands, for no visible reason.
        GeoMath.EarthRadiusMeters.Should().Be(6_371_000.0);
    }

    [Fact]
    public void LongitudeScale_Should_Shrink_With_Latitude()
    {
        GeoMath.LongitudeScale(0).Should().BeApproximately(1.0, 1e-9);
        GeoMath.LongitudeScale(46).Should().BeApproximately(0.695, 0.005);
        GeoMath.LongitudeScale(60).Should().BeApproximately(0.5, 0.001);
    }
}
