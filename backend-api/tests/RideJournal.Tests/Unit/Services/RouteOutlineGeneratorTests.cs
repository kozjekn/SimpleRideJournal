using System.Globalization;
using System.Text.RegularExpressions;
using FluentAssertions;
using RideJournal.Application.Services;
using RideJournal.Domain.Entities;

namespace RideJournal.Tests.Unit.Services;

public class RouteOutlineGeneratorTests
{
    private readonly RouteOutlineGenerator _generator = new();

    private static List<NormalizedRoutePoint> Points(params (double Lat, double Lon)[] coords) =>
        coords.Select((c, i) => new NormalizedRoutePoint
        {
            Latitude = c.Lat,
            Longitude = c.Lon,
            Timestamp = new DateTime(2026, 5, 4, 7, 0, 0, DateTimeKind.Utc).AddSeconds(i * 10),
        }).ToList();

    private static List<(double X, double Y)> Parse(string path)
    {
        var matches = Regex.Matches(path, @"[ML](-?[\d.]+),(-?[\d.]+)");
        return matches.Select(m => (
            double.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture),
            double.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture))).ToList();
    }

    [Fact]
    public void Generate_Should_Return_Null_For_Fewer_Than_Two_Points()
    {
        _generator.Generate(Array.Empty<NormalizedRoutePoint>()).Should().BeNull();
        _generator.Generate(Points((46.0, 14.0))).Should().BeNull();
    }

    [Fact]
    public void Generate_Should_Return_Null_When_Every_Fix_Is_At_One_Position()
    {
        // A phone recording on a desk. There is no shape to draw, and normalising
        // a zero span would divide by zero.
        _generator.Generate(Points((46.0, 14.0), (46.0, 14.0), (46.0, 14.0)))
            .Should().BeNull();
    }

    [Fact]
    public void Generate_Should_Start_With_A_Move_Then_Only_Lines()
    {
        var path = _generator.Generate(Points((46.0, 14.0), (46.01, 14.0), (46.02, 14.01)))!;

        path.Should().MatchRegex(@"^M[\d.]+,[\d.]+(L[\d.]+,[\d.]+)+$");
    }

    [Fact]
    public void Generate_Should_Normalize_Into_The_Declared_Box()
    {
        var path = _generator.Generate(Points(
            (46.0, 14.0), (46.05, 14.02), (46.02, 14.05), (46.08, 14.03)))!;

        foreach (var (x, y) in Parse(path))
        {
            x.Should().BeInRange(0, RideEvaluationConstants.OutlineBoxSize);
            y.Should().BeInRange(0, RideEvaluationConstants.OutlineBoxSize);
        }
    }

    [Fact]
    public void Generate_Should_Fill_The_Long_Axis_And_Letterbox_The_Short_One()
    {
        // One scale for both axes, so the long axis spans the box and the short one
        // uses less of it. This is what preserves the shape, and it is why no
        // aspect field has to be sent alongside — the client reads the bounds off
        // the coordinates and so cannot disagree with them.
        var path = _generator.Generate(Points(
            (46.0, 14.0), (46.0, 14.1), (46.001, 14.05)))!;

        var parsed = Parse(path);
        var spanX = parsed.Max(p => p.X) - parsed.Min(p => p.X);
        var spanY = parsed.Max(p => p.Y) - parsed.Min(p => p.Y);

        Math.Max(spanX, spanY).Should().BeApproximately(RideEvaluationConstants.OutlineBoxSize, 0.2);
        spanY.Should().BeLessThan(spanX);
    }

    [Fact]
    public void Generate_Should_Correct_For_Longitude_Convergence()
    {
        // A square in degrees is not a square on the ground: at 46 degrees north a
        // degree of longitude is only ~0.69 of a degree of latitude. Without the
        // cos(latitude) scale the shape is stretched horizontally by ~45%.
        var path = _generator.Generate(Points(
            (46.0, 14.0), (46.0, 14.01), (46.01, 14.01), (46.01, 14.0), (46.0, 14.0)))!;

        var parsed = Parse(path);
        var spanX = parsed.Max(p => p.X) - parsed.Min(p => p.X);
        var spanY = parsed.Max(p => p.Y) - parsed.Min(p => p.Y);

        // Equal degree spans, so the drawn width should be ~cos(46) of the height.
        (spanX / spanY).Should().BeApproximately(GeoMath.LongitudeScale(46), 0.02);
    }

    [Fact]
    public void Generate_Should_Put_North_At_The_Top()
    {
        // Screen y grows downward while latitude grows northward. Without the flip
        // every route is drawn upside down.
        var path = _generator.Generate(Points((46.0, 14.0), (46.05, 14.0), (46.1, 14.0)))!;

        var parsed = Parse(path);

        // The first point is the southernmost, so it must have the largest y.
        parsed[0].Y.Should().BeApproximately(RideEvaluationConstants.OutlineBoxSize, 0.2);
        parsed[^1].Y.Should().BeApproximately(0, 0.2);
    }

    [Fact]
    public void Generate_Should_Respect_The_Vertex_Budget()
    {
        // A wandering 11k-point track, the length of a 3 h recording.
        var random = new Random(7);
        var points = new List<NormalizedRoutePoint>();
        var lat = 46.0;
        var lon = 14.0;
        for (var i = 0; i < 11_000; i++)
        {
            lat += (random.NextDouble() - 0.4) * 0.0005;
            lon += (random.NextDouble() - 0.5) * 0.0005;
            points.Add(new NormalizedRoutePoint { Latitude = lat, Longitude = lon });
        }

        var path = _generator.Generate(points)!;

        Parse(path).Count.Should().BeLessThanOrEqualTo(RideEvaluationConstants.OutlineMaxPoints);
    }

    [Fact]
    public void Generate_Should_Stay_Small_Enough_To_Ship_On_Every_List_Row()
    {
        // The whole reason the outline is a path string and not an image: it has to
        // be affordable inline on 20 rows of a list page.
        var random = new Random(11);
        var points = new List<NormalizedRoutePoint>();
        var lat = 46.0;
        var lon = 14.0;
        for (var i = 0; i < 11_000; i++)
        {
            lat += (random.NextDouble() - 0.4) * 0.0005;
            lon += (random.NextDouble() - 0.5) * 0.0005;
            points.Add(new NormalizedRoutePoint { Latitude = lat, Longitude = lon });
        }

        _generator.Generate(points)!.Length.Should().BeLessThan(1024);
    }

    [Fact]
    public void Generate_Should_Keep_A_Detour_Rather_Than_Cutting_The_Corner()
    {
        // Simplification must not flatten an out-and-back into a straight line, or
        // every thumbnail of a loop becomes the same anonymous streak.
        var points = new List<NormalizedRoutePoint>();
        for (var i = 0; i <= 100; i++)
            points.Add(new NormalizedRoutePoint { Latitude = 46.0 + i * 0.0002, Longitude = 14.0 });
        for (var i = 0; i <= 100; i++)
            points.Add(new NormalizedRoutePoint { Latitude = 46.02, Longitude = 14.0 + i * 0.0002 });

        var parsed = Parse(_generator.Generate(points)!);

        // The corner survives: the path uses both axes rather than one.
        (parsed.Max(p => p.X) - parsed.Min(p => p.X)).Should().BeGreaterThan(10);
        (parsed.Max(p => p.Y) - parsed.Min(p => p.Y)).Should().BeGreaterThan(10);
    }

    [Fact]
    public void Generate_Should_Emit_Invariant_Decimal_Separators()
    {
        // A server under a comma-decimal locale would otherwise emit "M0,0L1,5"
        // for the point (0.0, 1.5), which every client parses as a different but
        // entirely valid-looking path.
        var original = CultureInfo.CurrentCulture;
        try
        {
            CultureInfo.CurrentCulture = new CultureInfo("de-DE");
            var path = _generator.Generate(Points(
                (46.0, 14.0), (46.037, 14.021), (46.1, 14.05)))!;

            // Every comma separates a coordinate pair, so removing the pairs must
            // leave no stray commas from a decimal separator behind.
            Regex.Replace(path, @"[ML][\d.]+,[\d.]+", "").Should().BeEmpty();
        }
        finally
        {
            CultureInfo.CurrentCulture = original;
        }
    }
}
