using RideJournal.Application.Exceptions;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Enums;
using RideJournal.Domain.Interfaces;
using RideJournal.Domain.ReadModels;
using RideJournal.Infrastructure.Persistence;
using MongoDB.Driver;

namespace RideJournal.Infrastructure.Repositories;

public class RideRepository : IRideRepository
{
    private readonly MongoDbContext _context;

    public RideRepository(MongoDbContext context)
    {
        _context = context;
    }

    /// <summary>
    /// Excludes soft-deleted rides. Every read composes with this so a tombstone
    /// is never visible as a live ride.
    /// </summary>
    private static FilterDefinition<Ride> NotDeleted =>
        Builders<Ride>.Filter.Eq(r => r.DeletedAt, null);

    public async Task<Ride?> GetByIdAsync(string id)
    {
        var filter = Builders<Ride>.Filter.And(
            Builders<Ride>.Filter.Eq(r => r.Id, id),
            NotDeleted
        );
        return await _context.Rides.Find(filter).FirstOrDefaultAsync();
    }

    public async Task<Ride?> GetByIdIncludingDeletedAsync(string id)
    {
        return await _context.Rides.Find(r => r.Id == id).FirstOrDefaultAsync();
    }

    /// <summary>
    /// Runs a list query through <see cref="RideProjections.Summary"/> so the route
    /// point arrays are never read off disk. Every list read goes through here,
    /// which is what keeps that guarantee in one place.
    /// </summary>
    private Task<List<RideSummary>> FindSummariesAsync(
        FilterDefinition<Ride> filter, int skip, int limit) =>
        _context.Rides
            .Find(filter)
            .Project(RideProjections.Summary)
            .SortByDescending(r => r.StartTime)
            .Skip(skip)
            .Limit(limit)
            .ToListAsync();

    public Task<List<RideSummary>> GetSummariesByUserIdAsync(string userId, int skip, int limit)
    {
        var filter = Builders<Ride>.Filter.And(
            Builders<Ride>.Filter.Eq(r => r.UserId, userId),
            NotDeleted
        );
        return FindSummariesAsync(filter, skip, limit);
    }

    public Task<List<RideSummary>> GetFeedSummariesAsync(List<string> followeeIds, int skip, int limit)
    {
        var filter = Builders<Ride>.Filter.And(
            Builders<Ride>.Filter.In(r => r.UserId, followeeIds),
            Builders<Ride>.Filter.In(r => r.Visibility, new[] { RideVisibility.Followers, RideVisibility.Public }),
            NotDeleted
        );
        return FindSummariesAsync(filter, skip, limit);
    }

    public Task<List<RideSummary>> GetPublicSummariesByUserIdAsync(string userId, int skip, int limit)
    {
        var filter = Builders<Ride>.Filter.And(
            Builders<Ride>.Filter.Eq(r => r.UserId, userId),
            Builders<Ride>.Filter.Eq(r => r.Visibility, RideVisibility.Public),
            NotDeleted
        );
        return FindSummariesAsync(filter, skip, limit);
    }

    public async Task CreateAsync(Ride ride)
    {
        ride.ServerUpdatedAt = DateTime.UtcNow;
        try
        {
            await _context.Rides.InsertOneAsync(ride);
        }
        catch (MongoWriteException ex)
            when (ex.WriteError?.Category == ServerErrorCategory.DuplicateKey)
        {
            // Surfaced as 409 by ExceptionHandlingMiddleware rather than a 500.
            // The driver detail stays in Infrastructure.
            throw new ConflictException($"Ride with id '{ride.Id}' already exists.");
        }
    }

    /// <remarks>
    /// Field-scoped rather than a whole-document replace. A rename read the ride,
    /// mutated two fields and wrote the entire document back, so it would silently
    /// revert every evaluation field the background worker had written in between.
    /// </remarks>
    public async Task UpdateNameAndVisibilityAsync(
        string id, string name, RideVisibility visibility, DateTime updatedAt)
    {
        var update = Builders<Ride>.Update
            .Set(r => r.Name, name)
            .Set(r => r.Visibility, visibility)
            .Set(r => r.UpdatedAt, updatedAt)
            .Set(r => r.ServerUpdatedAt, DateTime.UtcNow);

        await _context.Rides.UpdateOneAsync(r => r.Id == id, update);
    }

    public async Task SoftDeleteAsync(string id)
    {
        var now = DateTime.UtcNow;
        var update = Builders<Ride>.Update
            .Set(r => r.DeletedAt, now)
            .Set(r => r.ServerUpdatedAt, now);

        await _context.Rides.UpdateOneAsync(r => r.Id == id, update);
    }
}
