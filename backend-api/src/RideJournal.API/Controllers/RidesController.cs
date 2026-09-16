using RideJournal.API.Extensions;
using RideJournal.Application.Common;
using RideJournal.Application.DTOs.Rides;
using RideJournal.Application.Features.Rides.Commands;
using RideJournal.Application.Features.Rides.Queries;
using MediatR;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace RideJournal.API.Controllers;

[ApiController]
[Route("api/[controller]")]
[Authorize]
public class RidesController : ControllerBase
{
    private readonly IMediator _mediator;

    public RidesController(IMediator mediator)
    {
        _mediator = mediator;
    }

    /// <remarks>
    /// Points-free and paged. This used to return every ride the caller owned with
    /// every route point inline, which for a few hundred rides is hundreds of
    /// megabytes in one response.
    /// </remarks>
    [HttpGet]
    public async Task<ActionResult<PagedResult<RideSummaryDto>>> GetMyRides(
        [FromQuery] int skip = 0, [FromQuery] int limit = Pagination.DefaultLimit)
    {
        var userId = User.GetUserId();
        var result = await _mediator.Send(new GetUserRidesQuery(userId, skip, limit));
        return Ok(result);
    }

    [HttpGet("{id}")]
    public async Task<ActionResult<RideDto>> GetRide(string id)
    {
        var userId = User.GetUserId();
        var result = await _mediator.Send(new GetRideByIdQuery(id, userId));
        return Ok(result);
    }

    /// <remarks>
    /// Idempotent: replaying a client-generated id the caller already owns returns
    /// 200 with the stored ride instead of failing, so an upload retried after an
    /// ambiguous timeout is safe.
    /// </remarks>
    [HttpPost]
    public async Task<ActionResult<RideDto>> CreateRide([FromBody] CreateRideRequest request)
    {
        var userId = User.GetUserId();
        var result = await _mediator.Send(new CreateRideCommand(request, userId));
        return result.Created
            ? CreatedAtAction(nameof(GetRide), new { id = result.Ride.Id }, result.Ride)
            : Ok(result.Ride);
    }

    [HttpPut("{id}")]
    public async Task<ActionResult<RideDto>> UpdateRide(string id, [FromBody] UpdateRideRequest request)
    {
        var userId = User.GetUserId();
        var result = await _mediator.Send(new UpdateRideCommand(id, request, userId));
        return Ok(result);
    }

    [HttpDelete("{id}")]
    public async Task<ActionResult> DeleteRide(string id)
    {
        var userId = User.GetUserId();
        await _mediator.Send(new DeleteRideCommand(id, userId));
        return NoContent();
    }

    [HttpGet("feed")]
    public async Task<ActionResult<PagedResult<RideSummaryDto>>> GetFeed(
        [FromQuery] int skip = 0, [FromQuery] int limit = Pagination.DefaultLimit)
    {
        var userId = User.GetUserId();
        var result = await _mediator.Send(new GetFeedRidesQuery(userId, skip, limit));
        return Ok(result);
    }

    [HttpGet("user/{userId}/public")]
    public async Task<ActionResult<PagedResult<RideSummaryDto>>> GetUserPublicRides(
        string userId, [FromQuery] int skip = 0, [FromQuery] int limit = Pagination.DefaultLimit)
    {
        var result = await _mediator.Send(new GetPublicRidesByUserQuery(userId, skip, limit));
        return Ok(result);
    }

    /// <remarks>
    /// Idempotent, and does not change the ride's visibility — a link handed to one
    /// person must not also publish the ride to the followers feed.
    /// </remarks>
    [HttpPost("{id}/share")]
    public async Task<ActionResult<ShareLinkDto>> CreateShareLink(string id)
    {
        var userId = User.GetUserId();
        var result = await _mediator.Send(new CreateShareLinkCommand(id, userId));
        return Ok(result);
    }

    [HttpDelete("{id}/share")]
    public async Task<ActionResult> RevokeShareLink(string id)
    {
        var userId = User.GetUserId();
        await _mediator.Send(new RevokeShareLinkCommand(id, userId));
        return NoContent();
    }

    /// <remarks>
    /// Anonymous by design: holding the token is the authorisation, which is what
    /// lets a rider send a private ride to someone with no account. An unknown or
    /// revoked token answers 404, so it cannot be told apart from a wrong one.
    /// </remarks>
    [HttpGet("shared/{token}")]
    [AllowAnonymous]
    public async Task<ActionResult<RideDto>> GetSharedRide(string token)
    {
        var result = await _mediator.Send(new GetSharedRideQuery(token));
        return Ok(result);
    }

    [HttpGet("public/{id}")]
    [AllowAnonymous]
    public async Task<ActionResult<RideDto>> GetPublicRide(string id)
    {
        var result = await _mediator.Send(new GetPublicRideQuery(id));
        return Ok(result);
    }
}
