using FluentAssertions;
using RideJournal.Application.Services;
using RideJournal.Domain.Entities;

namespace RideJournal.Tests.Unit.Services;

public class RideSummaryEvaluatorTests
{
    private readonly RoutePointNormalizer _normalizer = new();
    private readonly RideSummaryEvaluator _evaluator = new();

    private List<NormalizedRoutePoint> Normalize(List<RoutePoint> track) =>
        _normalizer.Normalize(track);

    [Fact]
    public void Evaluate_Should_Be_Empty_For_Fewer_Than_Two_Points()
    {
        var single = Normalize(new RideTrackBuilder().At(46.0).Build());

        _evaluator.Evaluate(single).Should().Be(Domain.Models.RideEvaluationSummary.Empty);
    }

    [Fact]
    public void Evaluate_Should_Report_Distance_And_Total_Time()
    {
        // 10 steps of 111.19 m at 10 s each.
        var points = Normalize(new RideTrackBuilder().At(46.0).Steps(10, 1, 10).Build());

        var summary = _evaluator.Evaluate(points);

        summary.DistanceMeters.Should().BeApproximately(
            10 * RideTrackBuilder.MetresPerMilliDegreeLatitude, 1.0);
        summary.TotalTimeMs.Should().Be(100_000);
    }

    [Fact]
    public void Evaluate_Should_Count_A_Long_Pause_As_Stopped_Time()
    {
        // 10 moving steps, then 60 s of standing still.
        var points = Normalize(
            new RideTrackBuilder().At(46.0).Steps(10, 1, 10).Waits(6, 10).Build());

        var summary = _evaluator.Evaluate(points);

        summary.StoppedTimeMs.Should().BeInRange(50_000, 70_000);
        summary.MovingTimeMs.Should().BeInRange(90_000, 110_000);
        (summary.MovingTimeMs + summary.StoppedTimeMs).Should().Be(summary.TotalTimeMs);
    }

    [Fact]
    public void Evaluate_Should_Not_Count_A_Momentary_Pause_As_A_Stop()
    {
        // One below-threshold fix at a roundabout. Without the minimum-stop rule
        // this splits one moving stretch into three and the moving/stopped numbers
        // come out differently depending on where the noise landed.
        var points = Normalize(
            new RideTrackBuilder().At(46.0).Steps(5, 1, 5).Wait(5).Steps(5, 1, 5).Build());

        var summary = _evaluator.Evaluate(points);

        summary.StoppedTimeMs.Should().Be(0);
        summary.MovingTimeMs.Should().Be(summary.TotalTimeMs);
    }

    [Fact]
    public void Evaluate_Should_Exclude_A_Recorder_Gap_From_Both_Moving_And_Stopped()
    {
        // The recorder was suspended for an hour. The rider was not necessarily
        // standing still for it, and counting it as stopped time would let the gap
        // dominate the ride — but it is still wall-clock duration.
        var points = Normalize(
            new RideTrackBuilder().At(46.0).Steps(5, 1, 10).Step(1, 3600).Steps(5, 1, 10).Build());

        var summary = _evaluator.Evaluate(points);

        summary.TotalTimeMs.Should().BeGreaterThan(3_600_000);
        (summary.MovingTimeMs + summary.StoppedTimeMs).Should().BeLessThan(600_000);
    }

    [Fact]
    public void Evaluate_Should_Average_Speed_Over_Moving_Time_Not_Total_Time()
    {
        // 10 steps at 40 km/h, then five minutes stopped. A total-time average
        // would report roughly half this, which is what riders read as wrong.
        var points = Normalize(
            new RideTrackBuilder().At(46.0).Steps(10, 1, 10).Waits(30, 10).Build());

        var summary = _evaluator.Evaluate(points);

        summary.AvgSpeedKmh.Should().BeApproximately(40.0, 2.0);
    }

    [Fact]
    public void Evaluate_Should_Report_Max_Speed_From_The_Fastest_Segment()
    {
        // One fast segment: 3 milli-degrees (~334 m) in 10 s is ~120 km/h.
        var points = Normalize(
            new RideTrackBuilder().At(46.0).Steps(5, 1, 10).Step(3, 10).Steps(5, 1, 10).Build());

        var summary = _evaluator.Evaluate(points);

        summary.MaxSpeedKmh.Should().BeApproximately(120.0, 2.0);
    }

    [Fact]
    public void Evaluate_Should_Report_Gain_And_Loss_Separately()
    {
        // Up 200 m over 200 fixes, then back down — a pass at roughly the fix
        // density a real recording has.
        var builder = new RideTrackBuilder().At(46.0, altitude: 300);
        for (var i = 1; i <= 200; i++) builder.Step(1, 10, altitude: 300 + i);
        for (var i = 199; i >= 0; i--) builder.Step(1, 10, altitude: 300 + i);

        var summary = _evaluator.Evaluate(Normalize(builder.Build()));

        summary.ElevationGainMeters.Should().BeApproximately(200, 10);
        summary.ElevationLossMeters.Should().BeApproximately(200, 10);
    }

    [Fact]
    public void Evaluate_Should_Round_Off_A_Sharp_Summit_Rather_Than_Count_It_In_Full()
    {
        // The cost of altitude smoothing, recorded rather than left to be
        // discovered: a moving average cannot follow a sharp reversal, so a summit
        // reached and left within the smoothing window is reported slightly low.
        // The shortfall is bounded by the window and the slope, not by the climb's
        // length, so it is a rounding error on a real pass and only visible on a
        // synthetic spike like this one.
        var builder = new RideTrackBuilder().At(46.0, altitude: 300);
        for (var i = 1; i <= 20; i++) builder.Step(1, 10, altitude: 300 + i * 10);
        for (var i = 19; i >= 0; i--) builder.Step(1, 10, altitude: 300 + i * 10);

        var summary = _evaluator.Evaluate(Normalize(builder.Build()));

        summary.ElevationGainMeters.Should().BeInRange(140, 200);
    }

    [Fact]
    public void Evaluate_Should_Not_Turn_Altitude_Jitter_Into_Elevation_Gain()
    {
        // A flat ride recorded by a jittery receiver. A naive sum of positive raw
        // deltas over 60 alternating fixes reports ~300 m of climb that never
        // happened; smoothing plus the noise floor is what prevents it.
        var builder = new RideTrackBuilder().At(46.0, altitude: 300);
        for (var i = 0; i < 60; i++)
            builder.Step(1, 10, altitude: i % 2 == 0 ? 310 : 300);

        var summary = _evaluator.Evaluate(Normalize(builder.Build()));

        summary.ElevationGainMeters.Should().BeLessThan(20);
    }

    [Fact]
    public void Evaluate_Should_Count_A_Steady_Climb_Made_Of_Small_Steps()
    {
        // 0.5 m per fix is below the noise floor, but 400 fixes of it is a real
        // 200 m climb. A per-step filter would discard the whole thing one step at
        // a time, which is why gain is measured against a carried reference.
        var builder = new RideTrackBuilder().At(46.0, altitude: 300);
        for (var i = 1; i <= 400; i++) builder.Step(1, 10, altitude: 300 + i * 0.5);

        var summary = _evaluator.Evaluate(Normalize(builder.Build()));

        summary.ElevationGainMeters.Should().BeApproximately(200, 20);
    }

    [Fact]
    public void Evaluate_Should_Still_Report_A_Speed_When_Nothing_Counted_As_Moving()
    {
        // Pathological but reachable: a phone left recording on a desk. Dividing by
        // a zero moving time would report NaN or infinity into the database.
        var points = Normalize(new RideTrackBuilder().At(46.0).Waits(20, 10).Build());

        var summary = _evaluator.Evaluate(points);

        summary.AvgSpeedKmh.Should().NotBe(double.NaN);
        double.IsFinite(summary.AvgSpeedKmh).Should().BeTrue();
    }
}
