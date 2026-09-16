using AutoMapper;
using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Features.Rides.Queries;
using RideJournal.Domain.Interfaces;
using RideJournal.Domain.ReadModels;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

/// <summary>
/// Backs <c>GET /api/rides/user/{userId}/public</c>. No caller check: the filter
/// itself restricts the result to public rides, so there is nothing to authorise.
/// </summary>
public class GetPublicRidesByUserQueryHandler
    : IRequestHandler<GetPublicRidesByUserQuery, PagedResult<RideSummaryDto>>
{
    private readonly IRideRepository _rideRepository;
    private readonly IMapper _mapper;

    public GetPublicRidesByUserQueryHandler(IRideRepository rideRepository, IMapper mapper)
    {
        _rideRepository = rideRepository;
        _mapper = mapper;
    }

    public async Task<PagedResult<RideSummaryDto>> Handle(
        GetPublicRidesByUserQuery query, CancellationToken cancellationToken)
    {
        var skip = Pagination.ClampSkip(query.Skip);
        var limit = Pagination.ClampLimit(query.Limit);

        var rides = await _rideRepository.GetPublicSummariesByUserIdAsync(
            query.UserId, skip, limit + 1);

        return PagedResult<RideSummary>
            .FromOverfetch(rides, limit)
            .Map(items => _mapper.Map<List<RideSummaryDto>>(items));
    }
}
