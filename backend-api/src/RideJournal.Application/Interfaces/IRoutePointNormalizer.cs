using RideJournal.Domain.Entities;

namespace RideJournal.Application.Interfaces;

/// <summary>
/// Pipe 1 of the evaluation pipeline: turns a raw recorded track into one that
/// can be measured, and precomputes the per-point values the summary evaluator
/// and the charts both need.
/// </summary>
public interface IRoutePointNormalizer
{
    /// <summary>
    /// Drops implausible fixes, smooths altitude, and derives cumulative distance,
    /// segment speed, grade and moving state for each surviving point. Returns an
    /// empty list for a track with nothing usable in it.
    /// </summary>
    List<NormalizedRoutePoint> Normalize(IReadOnlyList<RoutePoint> points);
}
