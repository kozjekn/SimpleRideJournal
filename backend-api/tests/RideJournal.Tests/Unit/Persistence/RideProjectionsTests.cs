using FluentAssertions;
using MongoDB.Bson;
using MongoDB.Bson.Serialization;
using MongoDB.Driver;
using RideJournal.Domain.Entities;
using RideJournal.Infrastructure.Persistence;

namespace RideJournal.Tests.Unit.Persistence;

/// <summary>
/// Guards the one thing that makes the paginated list reads worth having: that
/// the route point arrays really are excluded, under the element names the driver
/// actually persists.
/// </summary>
public class RideProjectionsTests
{
    private static BsonDocument Render()
    {
        var registry = BsonSerializer.SerializerRegistry;
        return RideProjections.Summary
            .Render(new RenderArgs<Ride>(registry.GetSerializer<Ride>(), registry))
            .Document;
    }

    [Fact]
    public void Summary_Should_Exclude_Both_Point_Arrays()
    {
        var rendered = Render();

        rendered.Contains(RideProjections.RoutePointsField).Should().BeTrue();
        rendered[RideProjections.RoutePointsField].ToInt32().Should().Be(0);
        rendered.Contains(RideProjections.NormalizedPointsField).Should().BeTrue();
        rendered[RideProjections.NormalizedPointsField].ToInt32().Should().Be(0);
    }

    [Fact]
    public void Summary_Should_Use_The_Element_Names_The_Driver_Persists()
    {
        // No camelCase element-name convention is registered in this solution, so
        // the driver stores C# property names verbatim. A camelCase projection
        // would match nothing and exclude nothing, and the whole optimisation
        // would silently do nothing while appearing to work.
        var ridePropertyNames = BsonClassMap.LookupClassMap(typeof(Ride))
            .AllMemberMaps
            .Select(m => m.ElementName)
            .ToList();

        ridePropertyNames.Should().Contain(RideProjections.RoutePointsField);
        ridePropertyNames.Should().Contain(RideProjections.NormalizedPointsField);
        Render().Names.Should().OnlyContain(name => ridePropertyNames.Contains(name));
    }

    [Fact]
    public void Summary_Should_Be_Exclusion_Only_So_New_Scalar_Fields_Are_Included()
    {
        // Exclusion rather than an allow-list: a field added to Ride and to
        // RideSummary should start flowing through without also having to be
        // remembered here, where forgetting it means a silently defaulted value.
        Render().Names.Should().HaveCount(2);
    }
}
