using AutoMapper;
using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Features.Rides.Queries;
using RideJournal.Domain.Interfaces;
using RideJournal.Domain.ReadModels;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

public class GetFeedRidesQueryHandler
    : IRequestHandler<GetFeedRidesQuery, PagedResult<RideSummaryDto>>
{
    private readonly IRideRepository _rideRepository;
    private readonly IFollowRepository _followRepository;
    private readonly IMapper _mapper;

    public GetFeedRidesQueryHandler(
        IRideRepository rideRepository,
        IFollowRepository followRepository,
        IMapper mapper)
    {
        _rideRepository = rideRepository;
        _followRepository = followRepository;
        _mapper = mapper;
    }

    public async Task<PagedResult<RideSummaryDto>> Handle(
        GetFeedRidesQuery query, CancellationToken cancellationToken)
    {
        var followeeIds = await _followRepository.GetFolloweeIdsAsync(query.UserId);
        if (followeeIds.Count == 0)
            return PagedResult<RideSummaryDto>.Empty();

        var skip = Pagination.ClampSkip(query.Skip);
        var limit = Pagination.ClampLimit(query.Limit);

        var rides = await _rideRepository.GetFeedSummariesAsync(followeeIds, skip, limit + 1);

        return PagedResult<RideSummary>
            .FromOverfetch(rides, limit)
            .Map(items => _mapper.Map<List<RideSummaryDto>>(items));
    }
}
