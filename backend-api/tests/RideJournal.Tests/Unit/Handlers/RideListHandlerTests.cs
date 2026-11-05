using AutoMapper;
using FluentAssertions;
using Moq;
using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Features.Rides.Handlers;
using RideJournal.Application.Features.Rides.Queries;
using RideJournal.Application.Mapping;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Enums;
using RideJournal.Domain.Interfaces;
using RideJournal.Domain.ReadModels;

namespace RideJournal.Tests.Unit.Handlers;

public class RideListHandlerTests
{
    private readonly Mock<IRideRepository> _rideRepo = new();
    private readonly Mock<IFollowRepository> _followRepo = new();
    private readonly Mock<IUserRepository> _userRepo = new();
    private readonly IMapper _mapper;

    public RideListHandlerTests()
    {
        _mapper = new MapperConfiguration(cfg => cfg.AddProfile<MappingProfile>()).CreateMapper();
        _userRepo.Setup(r => r.GetByIdsAsync(It.IsAny<IEnumerable<string>>()))
            .ReturnsAsync(new List<User>());
    }

    private GetFeedRidesQueryHandler FeedHandler() =>
        new(_rideRepo.Object, _followRepo.Object, _userRepo.Object, _mapper);

    private static List<RideSummary> Summaries(int count) =>
        Enumerable.Range(0, count)
            .Select(i => new RideSummary
            {
                Id = $"ride-{i}",
                UserId = "user-1",
                Name = $"Ride {i}",
                StartTime = new DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc).AddDays(-i),
                DistanceMeters = 1000 * (i + 1),
                DurationMs = 60_000,
            })
            .ToList();

    [Fact]
    public async Task GetMyRides_Should_Report_HasMore_And_Return_Only_The_Page()
    {
        // The handler over-fetches by one; the extra row must not reach the client.
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 0, 21))
            .ReturnsAsync(Summaries(21));
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        var result = await handler.Handle(new GetUserRidesQuery("user-1"), CancellationToken.None);

        result.Items.Should().HaveCount(20);
        result.HasMore.Should().BeTrue();
    }

    [Fact]
    public async Task GetMyRides_Should_Report_No_More_On_A_Partial_Page()
    {
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 0, 21))
            .ReturnsAsync(Summaries(5));
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        var result = await handler.Handle(new GetUserRidesQuery("user-1"), CancellationToken.None);

        result.Items.Should().HaveCount(5);
        result.HasMore.Should().BeFalse();
    }

    [Fact]
    public async Task GetMyRides_Should_Clamp_An_Oversized_Limit()
    {
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 0, Pagination.MaxLimit + 1))
            .ReturnsAsync(Summaries(10));
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        await handler.Handle(
            new GetUserRidesQuery("user-1", Skip: 0, Limit: 1_000_000), CancellationToken.None);

        _rideRepo.Verify(
            r => r.GetSummariesByUserIdAsync("user-1", 0, Pagination.MaxLimit + 1), Times.Once);
    }

    [Fact]
    public async Task GetMyRides_Should_Floor_A_Negative_Skip()
    {
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 0, 21))
            .ReturnsAsync(Summaries(1));
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        await handler.Handle(
            new GetUserRidesQuery("user-1", Skip: -10), CancellationToken.None);

        _rideRepo.Verify(r => r.GetSummariesByUserIdAsync("user-1", 0, 21), Times.Once);
    }

    [Fact]
    public async Task GetMyRides_Should_Pass_Skip_Through_For_A_Later_Page()
    {
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 40, 21))
            .ReturnsAsync(Summaries(3));
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        var result = await handler.Handle(
            new GetUserRidesQuery("user-1", Skip: 40), CancellationToken.None);

        result.Items.Should().HaveCount(3);
    }

    [Fact]
    public async Task GetMyRides_Should_Map_Every_Summary_Field()
    {
        var summary = new RideSummary
        {
            Id = "ride-1",
            UserId = "user-1",
            Name = "Morning Ride",
            StartTime = new DateTime(2026, 5, 4, 7, 30, 0, DateTimeKind.Utc),
            DistanceMeters = 31_400,
            DurationMs = 5_400_000,
            MovingTimeMs = 4_500_000,
            StoppedTimeMs = 900_000,
            AvgSpeedKmh = 25.1,
            MaxSpeedKmh = 61.3,
            ElevationGainMeters = 420,
            ElevationLossMeters = 405,
            Visibility = RideVisibility.Followers,
            RouteOutline = "M0,61L4,58",
            PointCount = 11_000,
            EvaluatedAt = new DateTime(2026, 5, 4, 9, 0, 0, DateTimeKind.Utc),
        };
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 0, 21))
            .ReturnsAsync(new List<RideSummary> { summary });
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        var dto = (await handler.Handle(
            new GetUserRidesQuery("user-1"), CancellationToken.None)).Items.Single();

        dto.Should().BeEquivalentTo(summary, opts => opts.ComparingByMembers<RideSummaryDto>());
    }

    [Fact]
    public async Task GetFeed_Should_Return_An_Empty_Page_When_Following_Nobody()
    {
        _followRepo.Setup(f => f.GetFolloweeIdsAsync("user-1")).ReturnsAsync(new List<string>());
        var handler = FeedHandler();

        var result = await handler.Handle(new GetFeedRidesQuery("user-1"), CancellationToken.None);

        result.Items.Should().BeEmpty();
        result.HasMore.Should().BeFalse();
        _rideRepo.Verify(
            r => r.GetFeedSummariesAsync(It.IsAny<List<string>>(), It.IsAny<int>(), It.IsAny<int>()),
            Times.Never);
    }

    [Fact]
    public async Task GetFeed_Should_Over_Fetch_And_Report_HasMore()
    {
        _followRepo.Setup(f => f.GetFolloweeIdsAsync("user-1"))
            .ReturnsAsync(new List<string> { "user-2" });
        _rideRepo.Setup(r => r.GetFeedSummariesAsync(
                It.IsAny<List<string>>(), 0, 11))
            .ReturnsAsync(Summaries(11));
        var handler = FeedHandler();

        var result = await handler.Handle(
            new GetFeedRidesQuery("user-1", Skip: 0, Limit: 10), CancellationToken.None);

        result.Items.Should().HaveCount(10);
        result.HasMore.Should().BeTrue();
    }

    [Fact]
    public async Task GetFeed_Should_Caption_Every_Row_With_Its_Rider()
    {
        // A feed of rides with no rider attached is what the old handler returned,
        // and it left the UI with no way to say whose ride it was looking at.
        _followRepo.Setup(f => f.GetFolloweeIdsAsync("user-1"))
            .ReturnsAsync(new List<string> { "user-1" });
        _rideRepo.Setup(r => r.GetFeedSummariesAsync(It.IsAny<List<string>>(), 0, 21))
            .ReturnsAsync(Summaries(3));
        _userRepo.Setup(r => r.GetByIdsAsync(It.IsAny<IEnumerable<string>>()))
            .ReturnsAsync(new List<User>
            {
                new() { Id = "user-1", DisplayName = "Ada", Email = "ada@example.com" }
            });

        var result = await FeedHandler().Handle(
            new GetFeedRidesQuery("user-1"), CancellationToken.None);

        result.Items.Should().OnlyContain(r => r.Rider!.DisplayName == "Ada");

        // One lookup for the page, not one per row.
        _userRepo.Verify(r => r.GetByIdsAsync(It.IsAny<IEnumerable<string>>()), Times.Once);
        _userRepo.Verify(r => r.GetByIdAsync(It.IsAny<string>()), Times.Never);
    }

    [Fact]
    public async Task GetFeed_Should_Leave_The_Rider_Null_When_The_Account_Is_Gone()
    {
        // A deleted account leaves its rides behind. The row still has to render.
        _followRepo.Setup(f => f.GetFolloweeIdsAsync("user-1"))
            .ReturnsAsync(new List<string> { "user-1" });
        _rideRepo.Setup(r => r.GetFeedSummariesAsync(It.IsAny<List<string>>(), 0, 21))
            .ReturnsAsync(Summaries(2));

        var result = await FeedHandler().Handle(
            new GetFeedRidesQuery("user-1"), CancellationToken.None);

        result.Items.Should().OnlyContain(r => r.Rider == null);
    }

    [Fact]
    public async Task GetMyRides_Should_Not_Caption_Rows_With_A_Rider()
    {
        // The caption is what separates a feed row from one of your own.
        _rideRepo.Setup(r => r.GetSummariesByUserIdAsync("user-1", 0, 21))
            .ReturnsAsync(Summaries(2));
        var handler = new GetUserRidesQueryHandler(_rideRepo.Object, _mapper);

        var result = await handler.Handle(
            new GetUserRidesQuery("user-1"), CancellationToken.None);

        result.Items.Should().OnlyContain(r => r.Rider == null);
    }
}
