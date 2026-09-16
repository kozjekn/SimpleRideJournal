using RideJournal.Domain.Entities;
using RideJournal.Domain.Enums;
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
}
