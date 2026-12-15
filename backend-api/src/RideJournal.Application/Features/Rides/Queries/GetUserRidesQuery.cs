using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using MediatR;

namespace RideJournal.Application.Features.Rides.Queries;

/// <summary>
/// One page of the caller's own rides, newest first. Used to return every ride
/// with every route point inline and no paging at all.
/// </summary>
public record GetUserRidesQuery(string UserId, int Skip = 0, int Limit = Pagination.DefaultLimit)
    : IRequest<PagedResult<RideSummaryDto>>;
