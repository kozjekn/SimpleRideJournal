using FluentAssertions;
using Moq;
using RideJournal.Application.Exceptions;
using RideJournal.Application.Features.Users.Handlers;
using RideJournal.Application.Features.Users.Queries;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Interfaces;

namespace RideJournal.Tests.Unit.Handlers;

public class UserProfileHandlerTests
{
    private readonly Mock<IUserRepository> _userRepo = new();
    private readonly Mock<IFollowRepository> _followRepo = new();

    private GetUserProfileQueryHandler CreateHandler() =>
        new(_userRepo.Object, _followRepo.Object);

    private void HaveUser(string id, string email) =>
        _userRepo.Setup(r => r.GetByIdAsync(id))
            .ReturnsAsync(new User { Id = id, Email = email, DisplayName = "Ada" });

    [Fact]
    public async Task Should_Return_The_Email_On_Your_Own_Profile()
    {
        HaveUser("user-1", "ada@example.com");

        var result = await CreateHandler().Handle(
            new GetUserProfileQuery("user-1", "user-1"), CancellationToken.None);

        result.Email.Should().Be("ada@example.com");
    }

    [Fact]
    public async Task Should_Withhold_The_Email_On_Someone_Elses_Profile()
    {
        // Anyone can reach any profile through search, so returning the address here
        // hands out every rider's email to every other rider.
        HaveUser("user-2", "ada@example.com");

        var result = await CreateHandler().Handle(
            new GetUserProfileQuery("user-2", "user-1"), CancellationToken.None);

        result.Email.Should().BeNull();
        result.DisplayName.Should().Be("Ada");
    }

    [Fact]
    public async Task Should_Throw_When_The_User_Does_Not_Exist()
    {
        _userRepo.Setup(r => r.GetByIdAsync("nobody")).ReturnsAsync((User?)null);

        var act = () => CreateHandler().Handle(
            new GetUserProfileQuery("nobody", "user-1"), CancellationToken.None);

        await act.Should().ThrowAsync<NotFoundException>();
    }
}
