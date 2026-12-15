using AutoMapper;
using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Features.Rides.Queries;
using RideJournal.Domain.Interfaces;
using RideJournal.Domain.ReadModels;
using MediatR;

namespace RideJournal.Application.Features.Rides.Handlers;

public class GetUserRidesQueryHandler
    : IRequestHandler<GetUserRidesQuery, PagedResult<RideSummaryDto>>
{
    private readonly IRideRepository _rideRepository;
    private readonly IMapper _mapper;

    public GetUserRidesQueryHandler(IRideRepository rideRepository, IMapper mapper)
    {
        _rideRepository = rideRepository;
        _mapper = mapper;
    }

    public async Task<PagedResult<RideSummaryDto>> Handle(
        GetUserRidesQuery query, CancellationToken cancellationToken)
    {
        var skip = Pagination.ClampSkip(query.Skip);
        var limit = Pagination.ClampLimit(query.Limit);

        // One extra row, discarded before responding: it answers "is there another
        // page?" without a second count query against the same filter.
        var rides = await _rideRepository.GetSummariesByUserIdAsync(
            query.UserId, skip, limit + 1);

        return PagedResult<RideSummary>
            .FromOverfetch(rides, limit)
            .Map(items => _mapper.Map<List<RideSummaryDto>>(items));
    }
}
