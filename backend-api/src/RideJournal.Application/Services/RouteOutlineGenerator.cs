using System.Globalization;
using System.Text;
using RideJournal.Application.Interfaces;
using RideJournal.Domain.Entities;

namespace RideJournal.Application.Services;

/// <inheritdoc />
public class RouteOutlineGenerator : IRouteOutlineGenerator
{
    private readonly record struct Point(double X, double Y);

    public string? Generate(IReadOnlyList<NormalizedRoutePoint> points)
    {
        if (points.Count < 2) return null;

        // Equirectangular, scaled by cos(mean latitude). A route plotted from raw
        // lat/lon is stretched horizontally — at 46°N by about 30% — which is very
        // visible on a shape whose only job is to be recognisable.
        var meanLatitude = points.Average(p => p.Latitude);
        var longitudeScale = GeoMath.LongitudeScale(meanLatitude);

        var projected = points
            .Select(p => new Point(p.Longitude * longitudeScale, p.Latitude))
            .ToList();

        var minX = projected.Min(p => p.X);
        var maxX = projected.Max(p => p.X);
        var minY = projected.Min(p => p.Y);
        var maxY = projected.Max(p => p.Y);

        var spanX = maxX - minX;
        var spanY = maxY - minY;

        // Every fix at one position: there is no shape to draw, and normalising
        // would divide by zero.
        if (spanX <= 0 && spanY <= 0) return null;

        // One scale for both axes, so the aspect ratio survives. The longer axis
        // fills the box and the shorter one uses less of it; the client derives the
        // drawn bounds from the coordinates, so no aspect field has to be sent
        // alongside — and therefore none can disagree with the path.
        var scale = RideEvaluationConstants.OutlineBoxSize / Math.Max(spanX, spanY);

        var normalized = projected
            .Select(p => new Point(
                (p.X - minX) * scale,
                // Flipped: latitude increases northward but screen y increases
                // downward, so without this every route is drawn upside down.
                (maxY - p.Y) * scale))
            .ToList();

        var simplified = Simplify(normalized, RideEvaluationConstants.OutlineMaxPoints);
        if (simplified.Count < 2) return null;

        return BuildPath(simplified);
    }

    /// <summary>
    /// Ramer–Douglas–Peucker down to at most <paramref name="maxPoints"/> vertices,
    /// by searching for a tolerance that fits the budget.
    /// </summary>
    /// <remarks>
    /// A fixed tolerance cannot work here: the input is already normalized to a
    /// 0..100 box, so the tolerance that yields 60 points for a long tour yields
    /// three for a lap of a car park. Bisecting on the tolerance gives a consistent
    /// vertex count instead, which is what bounds the stored string.
    /// </remarks>
    private static List<Point> Simplify(List<Point> points, int maxPoints)
    {
        if (points.Count <= maxPoints) return points;

        var low = 0.0;
        var high = RideEvaluationConstants.OutlineBoxSize;
        var best = new List<Point> { points[0], points[^1] };

        // Fixed iteration count: this converges fast and a budget-driven loop must
        // not depend on the data to terminate.
        for (var i = 0; i < 24; i++)
        {
            var mid = (low + high) / 2;
            var candidate = DouglasPeucker(points, mid);

            if (candidate.Count > maxPoints)
            {
                // Too much detail: coarsen.
                low = mid;
            }
            else
            {
                best = candidate;
                high = mid;
                // Close enough to the budget that more precision is not worth it.
                if (candidate.Count >= maxPoints * 3 / 4) break;
            }
        }

        return best;
    }

    private static List<Point> DouglasPeucker(List<Point> points, double tolerance)
    {
        if (points.Count < 3) return new List<Point>(points);

        var keep = new bool[points.Count];
        keep[0] = true;
        keep[^1] = true;

        // Explicit stack rather than recursion: a track can carry 200k points, and
        // the pathological case is a deep chain of single-point splits.
        var stack = new Stack<(int First, int Last)>();
        stack.Push((0, points.Count - 1));

        while (stack.Count > 0)
        {
            var (first, last) = stack.Pop();
            if (last <= first + 1) continue;

            var farthest = -1;
            var farthestDistance = tolerance;

            for (var i = first + 1; i < last; i++)
            {
                var distance = PerpendicularDistance(points[i], points[first], points[last]);
                if (distance > farthestDistance)
                {
                    farthest = i;
                    farthestDistance = distance;
                }
            }

            if (farthest < 0) continue;

            keep[farthest] = true;
            stack.Push((first, farthest));
            stack.Push((farthest, last));
        }

        var result = new List<Point>();
        for (var i = 0; i < points.Count; i++)
            if (keep[i]) result.Add(points[i]);

        return result;
    }

    private static double PerpendicularDistance(Point point, Point lineStart, Point lineEnd)
    {
        var dx = lineEnd.X - lineStart.X;
        var dy = lineEnd.Y - lineStart.Y;

        // Degenerate segment (a closed loop's endpoints coincide): fall back to the
        // straight-line distance, or the cross product below divides by zero.
        var lengthSquared = dx * dx + dy * dy;
        if (lengthSquared <= 0)
        {
            var ox = point.X - lineStart.X;
            var oy = point.Y - lineStart.Y;
            return Math.Sqrt(ox * ox + oy * oy);
        }

        var cross = Math.Abs(
            dy * (point.X - lineStart.X) - dx * (point.Y - lineStart.Y));
        return cross / Math.Sqrt(lengthSquared);
    }

    /// <summary>
    /// Emits "M x,y L x,y …" at one decimal place.
    /// </summary>
    /// <remarks>
    /// One decimal in a 0..100 box is a thousandth of the drawn size, which is
    /// below a pixel at any thumbnail scale, and it halves the stored string.
    /// InvariantCulture throughout: a server running under a comma-decimal locale
    /// would otherwise emit "M0,0L1,5" for the point (0.0, 1.5) and every client
    /// would parse it as a different, valid-looking path.
    /// </remarks>
    private static string BuildPath(List<Point> points)
    {
        var builder = new StringBuilder(points.Count * 12);

        for (var i = 0; i < points.Count; i++)
        {
            builder.Append(i == 0 ? 'M' : 'L');
            builder.Append(points[i].X.ToString("0.#", CultureInfo.InvariantCulture));
            builder.Append(',');
            builder.Append(points[i].Y.ToString("0.#", CultureInfo.InvariantCulture));
        }

        return builder.ToString();
    }
}
