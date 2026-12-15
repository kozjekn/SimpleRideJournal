using RideJournal.Domain.Entities;

namespace RideJournal.Application.Interfaces;

/// <summary>Produces the route thumbnail path carried on every list row.</summary>
public interface IRouteOutlineGenerator
{
    /// <summary>
    /// SVG path data ("M0,61L4,58…") in a 0..100 box with aspect preserved, or
    /// null when the track has fewer than two distinct positions.
    /// </summary>
    string? Generate(IReadOnlyList<NormalizedRoutePoint> points);
}
