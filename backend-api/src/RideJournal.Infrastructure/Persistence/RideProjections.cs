using MongoDB.Bson.Serialization;
using MongoDB.Driver;
using RideJournal.Domain.Entities;
using RideJournal.Domain.ReadModels;

namespace RideJournal.Infrastructure.Persistence;

/// <summary>
/// The projection behind every ride <i>list</i> read.
/// </summary>
/// <remarks>
/// <para>
/// This is the whole point of <see cref="RideSummary"/>: without a projection the
/// driver materialises the full document, so a page of 20 rides pulls every route
/// point off disk and over the wire before the mapper discards them.
/// </para>
/// <para>
/// Built as an <b>inclusion</b> list derived from <see cref="RideSummary"/>'s own
/// properties. Exclusion is the obvious alternative and is wrong here twice over:
/// the driver throws on any element the read model does not declare (so every new
/// <see cref="Ride"/> field would break every list endpoint the moment it is
/// added), and it would drag <c>ShareToken</c> — a credential — into memory on
/// every list read for no reason. Deriving the list by reflection rather than
/// writing it out means it cannot drift from the read model either.
/// </para>
/// <para>
/// Element names come from the driver's own class map rather than from the C#
/// property names. No camelCase element-name convention is registered in this
/// solution, so names are persisted verbatim <i>except</i> <c>Id</c>, which the
/// driver maps to <c>_id</c> — a hand-written list would get that one wrong and
/// silently return rides with no id.
/// </para>
/// </remarks>
public static class RideProjections
{
    /// <summary>Field names that must never appear in a list read.</summary>
    public const string RoutePointsField = "RoutePoints";
    public const string NormalizedPointsField = "NormalizedPoints";

    /// <summary>Database element names this projection asks for.</summary>
    public static IReadOnlyList<string> IncludedElements { get; } = BuildIncludedElements();

    public static ProjectionDefinition<Ride, RideSummary> Summary { get; } = BuildSummary();

    private static List<string> BuildIncludedElements()
    {
        var rideMap = BsonClassMap.LookupClassMap(typeof(Ride));

        return typeof(RideSummary)
            .GetProperties()
            .Select(property => rideMap.AllMemberMaps
                .FirstOrDefault(member => member.MemberName == property.Name))
            // A RideSummary property with no counterpart on Ride cannot be read
            // from a ride document at all, so asking for it would be meaningless.
            .Where(member => member != null)
            .Select(member => member!.ElementName)
            .Distinct()
            .ToList();
    }

    private static ProjectionDefinition<Ride, RideSummary> BuildSummary()
    {
        var builder = Builders<Ride>.Projection;
        var projection = builder.Include(IncludedElements[0]);

        foreach (var element in IncludedElements.Skip(1))
            projection = projection.Include(element);

        return projection;
    }
}
