using AutoMapper;
using RideJournal.Application.DTOs.Auth;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.DTOs.Users;
using RideJournal.Domain.Entities;
using RideJournal.Domain.ReadModels;

namespace RideJournal.Application.Mapping;

public class MappingProfile : Profile
{
    public MappingProfile()
    {
        // User -> UserDto
        CreateMap<User, UserDto>();

        // Ride -> RideDto. One direction only: the reverse map existed for the
        // sync push, which is gone, and an inbound full-ride DTO would have been a
        // way for a client to write the server-owned evaluation fields.
        CreateMap<Ride, RideDto>();

        // RideSummary -> RideSummaryDto, the list row. Rider is ignored rather than
        // mapped: it has no counterpart on the read model on purpose, because the
        // Mongo projection is reflected off RideSummary's properties and would
        // silently drop one that no Ride field backs. The feed handler fills it in.
        CreateMap<RideSummary, RideSummaryDto>()
            .ForMember(dest => dest.Rider, opt => opt.Ignore());

        // User -> UserSummaryDto, the rider caption on a feed row.
        CreateMap<User, UserSummaryDto>();

        // RoutePoint <-> RoutePointDto
        CreateMap<RoutePoint, RoutePointDto>();
        CreateMap<RoutePointDto, RoutePoint>();

        // NormalizedRoutePoint -> its DTO. Outbound only: it is produced by the
        // evaluation pipeline, never accepted from a caller.
        CreateMap<NormalizedRoutePoint, NormalizedRoutePointDto>();

        // CreateRideRequest -> Ride. Everything a client may not set is ignored
        // explicitly, and MappingProfileTests' AssertConfigurationIsValid is what
        // enforces that a newly added Ride field gets a decision here rather than
        // silently becoming writable or silently staying default.
        CreateMap<CreateRideRequest, Ride>()
            .ForMember(dest => dest.UserId, opt => opt.Ignore())
            .ForMember(dest => dest.CreatedAt, opt => opt.Ignore())
            .ForMember(dest => dest.UpdatedAt, opt => opt.Ignore())
            .ForMember(dest => dest.ServerUpdatedAt, opt => opt.Ignore())
            .ForMember(dest => dest.DeletedAt, opt => opt.Ignore())
            // Evaluation output: written by the background pipeline only.
            .ForMember(dest => dest.MovingTimeMs, opt => opt.Ignore())
            .ForMember(dest => dest.StoppedTimeMs, opt => opt.Ignore())
            .ForMember(dest => dest.ElevationLossMeters, opt => opt.Ignore())
            .ForMember(dest => dest.NormalizedPoints, opt => opt.Ignore())
            .ForMember(dest => dest.RouteOutline, opt => opt.Ignore())
            .ForMember(dest => dest.EvaluatedAt, opt => opt.Ignore())
            .ForMember(dest => dest.EvaluationAttempts, opt => opt.Ignore())
            .ForMember(dest => dest.EvaluationFailedAt, opt => opt.Ignore())
            // Derived from the posted track by the handler, not supplied.
            .ForMember(dest => dest.PointCount, opt => opt.Ignore())
            // A share link is issued through its own endpoint.
            .ForMember(dest => dest.ShareToken, opt => opt.Ignore());
    }
}
