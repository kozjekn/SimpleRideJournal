using RideJournal.Application.DTOs.Rides;
using MediatR;

namespace RideJournal.Application.Features.Rides.Queries;

/// <summary>
/// Reads a ride by its share token, with no caller identity. The token is the
/// authorisation.
/// </summary>
public record GetSharedRideQuery(string Token) : IRequest<RideDto>;
