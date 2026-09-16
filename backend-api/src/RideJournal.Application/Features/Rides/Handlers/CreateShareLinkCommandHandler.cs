using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Exceptions;
using RideJournal.Application.Features.Rides.Commands;
using RideJournal.Application.Interfaces;
using RideJournal.Domain.Interfaces;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

public class CreateShareLinkCommandHandler : IRequestHandler<CreateShareLinkCommand, ShareLinkDto>
{
    private readonly IRideRepository _rideRepository;
    private readonly IShareTokenGenerator _tokenGenerator;
    private readonly IShareLinkBuilder _linkBuilder;

    public CreateShareLinkCommandHandler(
        IRideRepository rideRepository,
        IShareTokenGenerator tokenGenerator,
        IShareLinkBuilder linkBuilder)
    {
        _rideRepository = rideRepository;
        _tokenGenerator = tokenGenerator;
        _linkBuilder = linkBuilder;
    }

    /// <remarks>
    /// Does <b>not</b> change the ride's visibility. "Send this to a friend" and
    /// "publish this to my followers" are different intentions, and conflating
    /// them would quietly put a private ride in the feed.
    /// </remarks>
    public async Task<ShareLinkDto> Handle(
        CreateShareLinkCommand command, CancellationToken cancellationToken)
    {
        var ride = await _rideRepository.GetByIdAsync(command.RideId);
        if (ride == null)
            throw new NotFoundException($"Ride with id '{command.RideId}' not found.");

        if (ride.UserId != command.UserId)
            throw new ForbiddenException("You can only share your own rides.");

        // Reuse an existing token: re-minting would break a link the owner has
        // already sent to someone, which is not what tapping Share again means.
        var token = ride.ShareToken;
        if (string.IsNullOrEmpty(token))
        {
            token = _tokenGenerator.Generate();
            await _rideRepository.SetShareTokenAsync(ride.Id, token);
        }

        return new ShareLinkDto { Token = token, Url = _linkBuilder.BuildUrl(token) };
    }
}
