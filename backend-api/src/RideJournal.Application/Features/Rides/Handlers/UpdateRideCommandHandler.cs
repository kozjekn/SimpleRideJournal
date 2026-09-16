using AutoMapper;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Exceptions;
using RideJournal.Application.Features.Rides.Commands;
using RideJournal.Domain.Interfaces;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

public class UpdateRideCommandHandler : IRequestHandler<UpdateRideCommand, RideDto>
{
    private readonly IRideRepository _rideRepository;
    private readonly IMapper _mapper;

    public UpdateRideCommandHandler(IRideRepository rideRepository, IMapper mapper)
    {
        _rideRepository = rideRepository;
        _mapper = mapper;
    }

    public async Task<RideDto> Handle(UpdateRideCommand command, CancellationToken cancellationToken)
    {
        var ride = await _rideRepository.GetByIdAsync(command.RideId);
        if (ride == null)
            throw new NotFoundException($"Ride with id '{command.RideId}' not found.");

        if (ride.UserId != command.UserId)
            throw new ForbiddenException("You can only edit your own rides.");

        var updatedAt = DateTime.UtcNow;
        await _rideRepository.UpdateNameAndVisibilityAsync(
            command.RideId, command.Request.Name, command.Request.Visibility, updatedAt);

        // Reflect the write onto the instance we already have rather than re-reading.
        // The response only has to be consistent with what this request changed; the
        // evaluation fields it still carries are whatever the read above saw.
        ride.Name = command.Request.Name;
        ride.Visibility = command.Request.Visibility;
        ride.UpdatedAt = updatedAt;
        return _mapper.Map<RideDto>(ride);
    }
}
