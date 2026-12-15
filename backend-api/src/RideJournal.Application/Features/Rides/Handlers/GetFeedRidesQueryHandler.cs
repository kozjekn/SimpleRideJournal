using AutoMapper;
using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.DTOs.Users;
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
    private readonly IUserRepository _userRepository;
    private readonly IMapper _mapper;

    public GetFeedRidesQueryHandler(
        IRideRepository rideRepository,
        IFollowRepository followRepository,
        IUserRepository userRepository,
        IMapper mapper)
    {
        _rideRepository = rideRepository;
        _followRepository = followRepository;
        _userRepository = userRepository;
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

        var page = PagedResult<RideSummary>
            .FromOverfetch(rides, limit)
            .Map(items => _mapper.Map<List<RideSummaryDto>>(items));

        await AttachRidersAsync(page.Items);
        return page;
    }

    /// <summary>
    /// A feed row that cannot say who rode it is not a feed row, so the rider is
    /// resolved here rather than left to the client.
    /// </summary>
    /// <remarks>
    /// One batch lookup for the whole page. The followers and following handlers
    /// still call <c>GetByIdAsync</c> inside a loop; that is a page of round trips,
    /// and not a pattern to spread here.
    /// </remarks>
    private async Task AttachRidersAsync(List<RideSummaryDto> rows)
    {
        if (rows.Count == 0)
            return;

        var riders = await _userRepository.GetByIdsAsync(rows.Select(r => r.UserId));
        var byId = riders.ToDictionary(u => u.Id, _mapper.Map<UserSummaryDto>);

        foreach (var row in rows)
        {
            // A deleted account leaves its rides behind; those keep a null Rider and
            // the client simply omits the caption.
            if (byId.TryGetValue(row.UserId, out var rider))
                row.Rider = rider;
        }
    }
}
