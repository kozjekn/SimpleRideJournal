using FluentAssertions;
using RideJournal.Application.Common;

namespace RideJournal.Tests.Unit.Common;

public class PaginationTests
{
    [Fact]
    public void ClampLimit_Should_Cap_At_MaxLimit()
    {
        // ?limit=1000000 used to be a valid request for the whole collection.
        Pagination.ClampLimit(1_000_000).Should().Be(Pagination.MaxLimit);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(-1)]
    public void ClampLimit_Should_Fall_Back_To_Default_When_Not_Positive(int limit)
    {
        Pagination.ClampLimit(limit).Should().Be(Pagination.DefaultLimit);
    }

    [Fact]
    public void ClampLimit_Should_Pass_Through_A_Valid_Limit()
    {
        Pagination.ClampLimit(37).Should().Be(37);
    }

    [Fact]
    public void ClampSkip_Should_Floor_At_Zero()
    {
        Pagination.ClampSkip(-5).Should().Be(0);
        Pagination.ClampSkip(40).Should().Be(40);
    }

    [Fact]
    public void FromOverfetch_Should_Report_HasMore_And_Trim_The_Extra_Row()
    {
        // The handlers ask for limit + 1 precisely so this can answer "another
        // page?" without a second count query.
        var fetched = Enumerable.Range(0, 4).ToList();

        var page = PagedResult<int>.FromOverfetch(fetched, limit: 3);

        page.HasMore.Should().BeTrue();
        page.Items.Should().Equal(0, 1, 2);
    }

    [Fact]
    public void FromOverfetch_Should_Report_No_More_When_The_Page_Is_Not_Full()
    {
        var page = PagedResult<int>.FromOverfetch(new List<int> { 0, 1 }, limit: 3);

        page.HasMore.Should().BeFalse();
        page.Items.Should().Equal(0, 1);
    }

    [Fact]
    public void FromOverfetch_Should_Report_No_More_When_Exactly_Full()
    {
        // Exactly `limit` rows came back, so the over-fetched row did not exist.
        var page = PagedResult<int>.FromOverfetch(new List<int> { 0, 1, 2 }, limit: 3);

        page.HasMore.Should().BeFalse();
        page.Items.Should().HaveCount(3);
    }

    [Fact]
    public void Map_Should_Preserve_HasMore()
    {
        var page = PagedResult<int>.FromOverfetch(new List<int> { 0, 1, 2, 3 }, limit: 3);

        var mapped = page.Map(items => items.Select(i => i.ToString()).ToList());

        mapped.HasMore.Should().BeTrue();
        mapped.Items.Should().Equal("0", "1", "2");
    }
}
