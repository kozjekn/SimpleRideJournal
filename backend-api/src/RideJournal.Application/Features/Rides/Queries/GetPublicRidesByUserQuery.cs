using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using MediatR;

namespace RideJournal.Application.Features.Rides.Queries;

public record GetPublicRidesByUserQuery(string UserId, int Skip = 0, int Limit = Pagination.DefaultLimit)
    : IRequest<PagedResult<RideSummaryDto>>;
