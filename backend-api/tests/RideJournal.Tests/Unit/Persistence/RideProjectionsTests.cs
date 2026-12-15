using FluentAssertions;
using MongoDB.Bson.Serialization;
using RideJournal.Domain.Entities;
using RideJournal.Domain.ReadModels;
using RideJournal.Infrastructure.Persistence;

namespace RideJournal.Tests.Unit.Persistence;

/// <summary>
/// Guards the one thing that makes the paginated list reads worth having: that
/// the route point arrays really are left behind, under the element names the
/// driver actually uses.
/// </summary>
public class RideProjectionsTests
{
    [Fact]
    public void Summary_Should_Not_Request_Either_Point_Array()
    {
        RideProjections.IncludedElements.Should().NotContain(RideProjections.RoutePointsField);
        RideProjections.IncludedElements.Should().NotContain(RideProjections.NormalizedPointsField);
    }

    [Fact]
    public void Summary_Should_Request_Every_Field_The_Read_Model_Declares()
    {
        // A RideSummary property missing from the projection is not an error at
        // read time — it silently comes back as a default, so a list row would
        // report 0 km or a null outline with nothing to indicate why.
        var rideMap = BsonClassMap.LookupClassMap(typeof(Ride));

        var expected = typeof(RideSummary)
            .GetProperties()
            .Select(p => rideMap.AllMemberMaps.FirstOrDefault(m => m.MemberName == p.Name))
            .Where(m => m != null)
            .Select(m => m!.ElementName);

        RideProjections.IncludedElements.Should().Contain(expected);
    }

    [Fact]
    public void Summary_Should_Cover_Every_Read_Model_Property()
    {
        // Every RideSummary property must correspond to a real Ride field. One that
        // does not is a typo or a rename, and would read back as a default forever.
        var rideMemberNames = BsonClassMap.LookupClassMap(typeof(Ride))
            .AllMemberMaps.Select(m => m.MemberName).ToList();

        typeof(RideSummary).GetProperties().Select(p => p.Name)
            .Should().BeSubsetOf(rideMemberNames);
    }

    [Fact]
    public void Summary_Should_Ask_For_Id_As_Underscore_Id()
    {
        // The driver maps Id to _id. A hand-written "Id" would return rides with no
        // id at all, and every list row would key on an empty string.
        RideProjections.IncludedElements.Should().Contain("_id");
        RideProjections.IncludedElements.Should().NotContain("Id");
    }

    [Fact]
    public void Summary_Should_Use_The_Element_Names_The_Driver_Persists()
    {
        // No camelCase element-name convention is registered in this solution, so
        // the driver stores C# property names verbatim. A camelCase projection
        // would match nothing and every field would come back defaulted.
        var rideElementNames = BsonClassMap.LookupClassMap(typeof(Ride))
            .AllMemberMaps.Select(m => m.ElementName).ToList();

        RideProjections.IncludedElements.Should().BeSubsetOf(rideElementNames);
        RideProjections.IncludedElements.Should().Contain("StartTime");
    }

    [Fact]
    public void Summary_Should_Not_Read_The_Share_Token()
    {
        // The share token is a capability, not display data. Nothing on a list row
        // needs it, so it should not be pulled into memory on every page fetch.
        RideProjections.IncludedElements.Should().NotContain("ShareToken");
    }
}
