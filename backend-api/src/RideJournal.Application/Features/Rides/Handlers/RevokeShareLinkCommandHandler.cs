using RideJournal.Application.Exceptions;
using RideJournal.Application.Features.Rides.Commands;
using RideJournal.Domain.Interfaces;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

public class RevokeShareLinkCommandHandler : IRequestHandler<RevokeShareLinkCommand, Unit>
{
    private readonly IRideRepository _rideRepository;

    public RevokeShareLinkCommandHandler(IRideRepository rideRepository)
    {
        _rideRepository = rideRepository;
    }

    public async Task<Unit> Handle(
        RevokeShareLinkCommand command, CancellationToken cancellationToken)
    {
        var ride = await _rideRepository.GetByIdAsync(command.RideId);
        if (ride == null)
            throw new NotFoundException($"Ride with id '{command.RideId}' not found.");

        if (ride.UserId != command.UserId)
            throw new ForbiddenException("You can only manage links for your own rides.");

        // Idempotent: revoking a ride that has no link already has the intended
        // result, so a repeated tap is not an error.
        if (ride.ShareToken != null)
            await _rideRepository.SetShareTokenAsync(ride.Id, null);

        return Unit.Value;
    }
}
