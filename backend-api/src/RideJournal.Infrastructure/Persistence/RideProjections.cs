using MongoDB.Driver;
using RideJournal.Domain.Entities;
using RideJournal.Domain.ReadModels;

namespace RideJournal.Infrastructure.Persistence;

/// <summary>
/// The projection behind every ride *list* read.
/// </summary>
/// <remarks>
/// <para>
/// This is the whole point of <see cref="RideSummary"/>: without a projection the
/// driver materialises the full document, so a page of 20 rides pulls every route
/// point off disk and over the wire before the mapper discards them.
/// </para>
/// <para>
/// Note the element names are written out as <b>PascalCase string literals</b>.
/// No camelCase element-name convention is registered anywhere in this solution,
/// so the driver persists C# property names verbatim and a camelCase projection
/// silently matches nothing — excluding "routePoints" would quietly exclude
/// nothing at all and the optimisation would appear to work while doing nothing.
/// Expression-based exclusion (<c>Exclude(r =&gt; r.RoutePoints)</c>) resolves the
/// same names, but the literals make the hazard visible at the call site.
/// </para>
/// </remarks>
public static class RideProjections
{
    /// <summary>Field names excluded from list reads, in the database's own casing.</summary>
    public const string RoutePointsField = "RoutePoints";
    public const string NormalizedPointsField = "NormalizedPoints";

    /// <summary>
    /// Excludes the two point arrays and keeps everything else, so a new scalar
    /// field on <see cref="Ride"/> is included automatically rather than needing
    /// to be added to an allow-list here and silently defaulting until it is.
    /// </summary>
    public static ProjectionDefinition<Ride, RideSummary> Summary =>
        Builders<Ride>.Projection
            .Exclude(RoutePointsField)
            .Exclude(NormalizedPointsField);
}
