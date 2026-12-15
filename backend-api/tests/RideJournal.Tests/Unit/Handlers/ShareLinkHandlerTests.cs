using AutoMapper;
using FluentAssertions;
using Moq;
using RideJournal.Application.Exceptions;
using RideJournal.Application.Features.Rides.Commands;
using RideJournal.Application.Features.Rides.Handlers;
using RideJournal.Application.Features.Rides.Queries;
using RideJournal.Application.Interfaces;
using RideJournal.Application.Mapping;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Enums;
using RideJournal.Domain.Interfaces;

namespace RideJournal.Tests.Unit.Handlers;

public class ShareLinkHandlerTests
{
    private readonly Mock<IRideRepository> _rideRepo = new();
    private readonly Mock<IShareTokenGenerator> _tokenGenerator = new();
    private readonly Mock<IShareLinkBuilder> _linkBuilder = new();
    private readonly IMapper _mapper;

    public ShareLinkHandlerTests()
    {
        _mapper = new MapperConfiguration(cfg => cfg.AddProfile<MappingProfile>()).CreateMapper();
        _tokenGenerator.Setup(g => g.Generate()).Returns("fresh-token");
        _linkBuilder.Setup(b => b.BuildUrl(It.IsAny<string>()))
            .Returns((string t) => $"https://rides.example/ride/{t}");
    }

    private CreateShareLinkCommandHandler CreateHandler() =>
        new(_rideRepo.Object, _tokenGenerator.Object, _linkBuilder.Object);

    [Fact]
    public async Task CreateShareLink_Should_Issue_A_Token_And_A_Url()
    {
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride { Id = "ride-1", UserId = "user-1" });

        var result = await CreateHandler().Handle(
            new CreateShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        result.Token.Should().Be("fresh-token");
        result.Url.Should().Be("https://rides.example/ride/fresh-token");
        _rideRepo.Verify(r => r.SetShareTokenAsync("ride-1", "fresh-token"), Times.Once);
    }

    [Fact]
    public async Task CreateShareLink_Should_Reuse_An_Existing_Token()
    {
        // Re-minting would break a link the owner has already sent to someone,
        // which is not what tapping Share a second time means.
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride { Id = "ride-1", UserId = "user-1", ShareToken = "already-sent" });

        var result = await CreateHandler().Handle(
            new CreateShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        result.Token.Should().Be("already-sent");
        _rideRepo.Verify(
            r => r.SetShareTokenAsync(It.IsAny<string>(), It.IsAny<string>()), Times.Never);
    }

    [Fact]
    public async Task CreateShareLink_Should_Not_Change_Visibility()
    {
        // "Send this to a friend" and "publish this to my followers" are different
        // intentions; conflating them would quietly put a private ride in the feed.
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride
            {
                Id = "ride-1", UserId = "user-1", Visibility = RideVisibility.Private,
            });

        await CreateHandler().Handle(
            new CreateShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        _rideRepo.Verify(
            r => r.UpdateNameAndVisibilityAsync(
                It.IsAny<string>(), It.IsAny<string>(),
                It.IsAny<RideVisibility>(), It.IsAny<DateTime>()),
            Times.Never);
    }

    [Fact]
    public async Task CreateShareLink_Should_Throw_When_Not_Owner()
    {
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride { Id = "ride-1", UserId = "other-user" });

        var act = () => CreateHandler().Handle(
            new CreateShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        await act.Should().ThrowAsync<ForbiddenException>();
    }

    [Fact]
    public async Task CreateShareLink_Should_Throw_When_Ride_Missing()
    {
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1")).ReturnsAsync((Ride?)null);

        var act = () => CreateHandler().Handle(
            new CreateShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        await act.Should().ThrowAsync<NotFoundException>();
    }

    [Fact]
    public async Task RevokeShareLink_Should_Clear_The_Token()
    {
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride { Id = "ride-1", UserId = "user-1", ShareToken = "tok" });
        var handler = new RevokeShareLinkCommandHandler(_rideRepo.Object);

        await handler.Handle(new RevokeShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        _rideRepo.Verify(r => r.SetShareTokenAsync("ride-1", null), Times.Once);
    }

    [Fact]
    public async Task RevokeShareLink_Should_Be_Idempotent()
    {
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride { Id = "ride-1", UserId = "user-1", ShareToken = null });
        var handler = new RevokeShareLinkCommandHandler(_rideRepo.Object);

        await handler.Handle(new RevokeShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        _rideRepo.Verify(
            r => r.SetShareTokenAsync(It.IsAny<string>(), It.IsAny<string?>()), Times.Never);
    }

    [Fact]
    public async Task RevokeShareLink_Should_Throw_When_Not_Owner()
    {
        _rideRepo.Setup(r => r.GetByIdAsync("ride-1"))
            .ReturnsAsync(new Ride { Id = "ride-1", UserId = "other-user", ShareToken = "tok" });
        var handler = new RevokeShareLinkCommandHandler(_rideRepo.Object);

        var act = () => handler.Handle(
            new RevokeShareLinkCommand("ride-1", "user-1"), CancellationToken.None);

        await act.Should().ThrowAsync<ForbiddenException>();
    }

    [Fact]
    public async Task GetSharedRide_Should_Return_A_Private_Ride_To_A_Token_Holder()
    {
        // The token IS the authorisation. Consulting visibility here would defeat
        // the entire point of a share link.
        _rideRepo.Setup(r => r.GetByShareTokenAsync("tok"))
            .ReturnsAsync(new Ride
            {
                Id = "ride-1",
                UserId = "user-1",
                Name = "Morning Ride",
                Visibility = RideVisibility.Private,
            });
        var handler = new GetSharedRideQueryHandler(_rideRepo.Object, _mapper);

        var dto = await handler.Handle(new GetSharedRideQuery("tok"), CancellationToken.None);

        dto.Name.Should().Be("Morning Ride");
    }

    [Fact]
    public async Task GetSharedRide_Should_Throw_NotFound_For_An_Unknown_Token()
    {
        // 404 and not 403, so a caller cannot tell "wrong token" from "the owner
        // withdrew this link" — or learn that a ride exists at all.
        _rideRepo.Setup(r => r.GetByShareTokenAsync(It.IsAny<string>())).ReturnsAsync((Ride?)null);
        var handler = new GetSharedRideQueryHandler(_rideRepo.Object, _mapper);

        var act = () => handler.Handle(new GetSharedRideQuery("nope"), CancellationToken.None);

        await act.Should().ThrowAsync<NotFoundException>();
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public async Task GetSharedRide_Should_Not_Query_For_A_Blank_Token(string token)
    {
        var handler = new GetSharedRideQueryHandler(_rideRepo.Object, _mapper);

        var act = () => handler.Handle(new GetSharedRideQuery(token), CancellationToken.None);

        await act.Should().ThrowAsync<NotFoundException>();
        _rideRepo.Verify(r => r.GetByShareTokenAsync(It.IsAny<string>()), Times.Never);
    }
}
