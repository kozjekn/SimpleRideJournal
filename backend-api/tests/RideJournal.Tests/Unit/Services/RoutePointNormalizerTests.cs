using FluentAssertions;
using RideJournal.Application.Services;
using RideJournal.Domain.Entities;

namespace RideJournal.Tests.Unit.Services;

public class RoutePointNormalizerTests
{
    private readonly RoutePointNormalizer _normalizer = new();

    [Fact]
    public void Normalize_Should_Return_Empty_For_No_Points()
    {
        _normalizer.Normalize(Array.Empty<RoutePoint>()).Should().BeEmpty();
    }

    [Fact]
    public void Normalize_Should_Keep_A_Single_Point()
    {
        var track = new RideTrackBuilder().At(46.0).Build();

        _normalizer.Normalize(track).Should().HaveCount(1);
    }

    [Fact]
    public void Normalize_Should_Sort_Out_Of_Order_Fixes()
    {
        // The recorder batches writes and stamps each point with the OS fix time,
        // so a late batch can interleave. Everything downstream assumes monotonic
        // time, which is what makes this worth asserting rather than assuming.
        var ordered = new RideTrackBuilder().At(46.0).Steps(3, 1, 10).Build();
        var shuffled = new List<RoutePoint> { ordered[2], ordered[0], ordered[3], ordered[1] };

        var result = _normalizer.Normalize(shuffled);

        result.Select(p => p.Timestamp).Should().BeInAscendingOrder();
        result.Should().HaveCount(4);
    }

    [Fact]
    public void Normalize_Should_Reject_A_Teleport()
    {
        // A cold-start fix in the wrong place: 46.0 -> 47.0 is ~111 km in a second.
        var track = new RideTrackBuilder()
            .At(46.0)
            .Steps(3, 1, 10)
            .Jump(47.0, 1)
            .Steps(3, 1, 10)
            .Build();

        var result = _normalizer.Normalize(track);

        result.Should().NotContain(p => p.Latitude > 46.5);
        // Its whole length would otherwise be added to the distance twice over.
        result[^1].CumulativeDistanceMeters
            .Should().BeLessThan(10 * RideTrackBuilder.MetresPerMilliDegreeLatitude);
    }

    [Fact]
    public void Normalize_Should_Drop_Fixes_Too_Close_In_Time()
    {
        // Two fixes 50 ms apart: the implied speed is position noise over almost
        // no time, so the second says nothing about motion.
        var track = new RideTrackBuilder().At(46.0).Step(1, 0.05).Step(1, 10).Build();

        _normalizer.Normalize(track).Should().HaveCount(2);
    }

    [Fact]
    public void Normalize_Should_Accumulate_Cumulative_Distance()
    {
        var track = new RideTrackBuilder().At(46.0).Steps(3, 1, 10).Build();

        var result = _normalizer.Normalize(track);

        result[0].CumulativeDistanceMeters.Should().Be(0);
        result[3].CumulativeDistanceMeters.Should().BeApproximately(
            3 * RideTrackBuilder.MetresPerMilliDegreeLatitude, 0.5);
        result.Select(p => p.CumulativeDistanceMeters).Should().BeInAscendingOrder();
    }

    [Fact]
    public void Normalize_Should_Derive_Segment_Speed_From_Position_Not_The_Sensor()
    {
        // Every RoutePoint in these tracks has Speed = 0, as several Android
        // devices and most browsers report. A normalizer that trusted the sensor
        // field would chart a flat zero line for the whole ride.
        var track = new RideTrackBuilder().At(46.0).Step(1, 10).Build();

        var result = _normalizer.Normalize(track);

        // 111.19 m in 10 s = 40.0 km/h.
        result[1].SegmentSpeedKmh.Should().BeApproximately(40.0, 0.5);
    }

    [Fact]
    public void Normalize_Should_Smooth_Altitude_Jitter()
    {
        // A flat ride recorded by a jittery receiver: alternating 300/310 m.
        var builder = new RideTrackBuilder().At(46.0, altitude: 300);
        for (var i = 0; i < 20; i++)
            builder.Step(1, 10, altitude: i % 2 == 0 ? 310 : 300);

        var result = _normalizer.Normalize(builder.Build());

        // The smoothed series sits near the mean instead of swinging 10 m a fix,
        // which is what stops a gain sum turning jitter into phantom climb.
        result.Skip(5).SkipLast(5)
            .Should().OnlyContain(p => p.SmoothedAltitudeMeters > 300 && p.SmoothedAltitudeMeters < 310);
    }

    [Fact]
    public void Normalize_Should_Not_Zero_Pad_The_Smoothing_Window_At_The_Edges()
    {
        // A zero-padded window would put a several-hundred-metre cliff at the first
        // and last fix of every ride — exactly where a gain sum would find it.
        var track = new RideTrackBuilder().At(46.0, altitude: 800).Steps(20, 1, 10, altitude: 800).Build();

        var result = _normalizer.Normalize(track);

        result.Should().OnlyContain(p => p.SmoothedAltitudeMeters > 700);
    }

    [Fact]
    public void Normalize_Should_Derive_Grade_From_Smoothed_Altitude()
    {
        // 10 m of climb over ~111 m of ground is a ~9% grade.
        var builder = new RideTrackBuilder().At(46.0, altitude: 300);
        for (var i = 1; i <= 20; i++) builder.Step(1, 10, altitude: 300 + i * 10);

        var result = _normalizer.Normalize(builder.Build());

        result.Skip(6).SkipLast(6).Should().OnlyContain(p => p.GradePercent > 7 && p.GradePercent < 11);
    }

    [Fact]
    public void Normalize_Should_Mark_A_Long_Pause_As_Not_Moving()
    {
        var track = new RideTrackBuilder().At(46.0).Steps(3, 1, 10).Waits(6, 10).Build();

        var result = _normalizer.Normalize(track);

        result.TakeLast(5).Should().OnlyContain(p => !p.IsMoving);
    }

    [Fact]
    public void Normalize_Should_Give_The_First_Point_Its_Neighbour_Moving_State()
    {
        // The first fix has no preceding segment, so it has no speed of its own.
        // Defaulting it to stopped would open every ride with a phantom stop.
        var track = new RideTrackBuilder().At(46.0).Steps(5, 1, 10).Build();

        var result = _normalizer.Normalize(track);

        result[0].IsMoving.Should().BeTrue();
    }

    [Fact]
    public void Normalize_Should_Preserve_The_Raw_Altitude_Alongside_The_Smoothed_One()
    {
        var track = new RideTrackBuilder().At(46.0, altitude: 555).Steps(3, 1, 10, altitude: 555).Build();

        _normalizer.Normalize(track).Should().OnlyContain(p => p.Altitude == 555);
    }
}
