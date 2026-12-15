using MediatR;

namespace RideJournal.Application.Features.Rides.Commands;

public record RevokeShareLinkCommand(string RideId, string UserId) : IRequest<Unit>;
