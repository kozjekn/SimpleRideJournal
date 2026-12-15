using RideJournal.Application.DTOs.Rides;
using MediatR;

namespace RideJournal.Application.Features.Rides.Commands;

/// <summary>
/// Issues a share link for a ride, or returns the existing one. Idempotent on
/// purpose: tapping Share twice should not invalidate the link already sent.
/// </summary>
public record CreateShareLinkCommand(string RideId, string UserId) : IRequest<ShareLinkDto>;
