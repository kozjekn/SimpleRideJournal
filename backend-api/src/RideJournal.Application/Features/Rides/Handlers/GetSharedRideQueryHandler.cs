using AutoMapper;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Exceptions;
using RideJournal.Application.Features.Rides.Queries;
using RideJournal.Domain.Interfaces;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

public class GetSharedRideQueryHandler : IRequestHandler<GetSharedRideQuery, RideDto>
{
    private readonly IRideRepository _rideRepository;
    private readonly IMapper _mapper;

    public GetSharedRideQueryHandler(IRideRepository rideRepository, IMapper mapper)
    {
        _rideRepository = rideRepository;
        _mapper = mapper;
    }

    /// <remarks>
    /// Holding the token is the authorisation, so <see cref="Domain.Enums.RideVisibility"/>
    /// is deliberately not consulted — a share link exists precisely to hand out a
    /// private ride. A revoked or never-issued token is a 404 rather than a 403,
    /// so a caller cannot distinguish "wrong token" from "token was withdrawn".
    /// </remarks>
    public async Task<RideDto> Handle(
        GetSharedRideQuery query, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(query.Token))
            throw new NotFoundException("Shared ride not found.");

        var ride = await _rideRepository.GetByShareTokenAsync(query.Token);
        if (ride == null)
            throw new NotFoundException("Shared ride not found.");

        return _mapper.Map<RideDto>(ride);
    }
}
