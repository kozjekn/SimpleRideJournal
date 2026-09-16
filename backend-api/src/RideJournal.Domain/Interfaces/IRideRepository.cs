using RideJournal.Domain.Entities;
using RideJournal.Domain.Enums;
using RideJournal.Domain.Models;
using RideJournal.Domain.ReadModels;

namespace RideJournal.Domain.Interfaces;

public interface IRideRepository
{
    Task<Ride?> GetByIdAsync(string id);

    /// <summary>
    /// Includes soft-deleted rides. The idempotent create and the delete both need
    /// this: a lookup that hid tombstones would report "no such ride" and let a
    /// client re-create one it had already deleted.
    /// </summary>
    Task<Ride?> GetByIdIncludingDeletedAsync(string id);

    // ── List reads ───────────────────────────────────────────────────────────
    // All three return RideSummary through a projection that excludes the route
    // point arrays. Callers over-fetch by one to derive a has-more flag.

    Task<List<RideSummary>> GetSummariesByUserIdAsync(string userId, int skip, int limit);
    Task<List<RideSummary>> GetFeedSummariesAsync(List<string> followeeIds, int skip, int limit);
    Task<List<RideSummary>> GetPublicSummariesByUserIdAsync(string userId, int skip, int limit);

    Task CreateAsync(Ride ride);

    /// <summary>
    /// Writes only the two user-editable fields. A whole-document replace here
    /// would revert whatever the evaluation worker wrote concurrently.
    /// </summary>
    Task UpdateNameAndVisibilityAsync(
        string id, string name, RideVisibility visibility, DateTime updatedAt);

    Task SoftDeleteAsync(string id);

    // ── Evaluation ───────────────────────────────────────────────────────────

    /// <summary>
    /// Atomically takes the next unevaluated ride and stamps the claim on it.
    /// </summary>
    /// <remarks>
    /// Find-and-update rather than read-then-write: the increment is what stops two
    /// instances (or a restarted one) from evaluating the same ride twice, and it is
    /// what makes a ride that crashes the normalizer eventually exceed
    /// <paramref name="maxAttempts"/> instead of being retried forever.
    /// </remarks>
    Task<Ride?> ClaimNextForEvaluationAsync(int maxAttempts);

    /// <summary>
    /// Writes evaluation output and marks the ride evaluated. Field-scoped, so it
    /// cannot revert a rename the owner made while the pass was running.
    /// </summary>
    Task ApplyEvaluationAsync(
        string id,
        List<NormalizedRoutePoint> normalizedPoints,
        RideEvaluationSummary summary,
        string? routeOutline,
        int pointCount);

    /// <summary>
    /// Gives up on a ride once its attempts reach the cap, so it stops being
    /// claimed. A no-op while attempts remain.
    /// </summary>
    Task MarkEvaluationFailedIfExhaustedAsync(string id, int maxAttempts);

    // ── Share links ──────────────────────────────────────────────────────────

    Task<Ride?> GetByShareTokenAsync(string token);

    /// <summary>Issues or replaces the ride's share token.</summary>
    Task SetShareTokenAsync(string id, string? token);
}
