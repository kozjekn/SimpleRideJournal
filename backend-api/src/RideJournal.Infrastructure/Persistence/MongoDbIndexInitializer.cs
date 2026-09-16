using RideJournal.Domain.Entities;
using MongoDB.Driver;

namespace RideJournal.Infrastructure.Persistence;

public static class MongoDbIndexInitializer
{
    public static async Task CreateIndexesAsync(MongoDbContext context)
    {
        // Users indexes
        await context.Users.Indexes.CreateManyAsync(new[]
        {
            new CreateIndexModel<User>(
                Builders<User>.IndexKeys.Ascending(u => u.Email),
                new CreateIndexOptions { Unique = true }),
            new CreateIndexModel<User>(
                Builders<User>.IndexKeys.Ascending(u => u.GoogleId),
                new CreateIndexOptions { Sparse = true }),
            new CreateIndexModel<User>(
                Builders<User>.IndexKeys.Text(u => u.DisplayName))
        });

        // Rides indexes
        await context.Rides.Indexes.CreateManyAsync(new[]
        {
            new CreateIndexModel<Ride>(
                Builders<Ride>.IndexKeys.Ascending(r => r.UserId)),
            // Backs "my rides": filter on owner and tombstone, sort by start time
            // descending. The sort field has to be in the index or Mongo sorts the
            // whole matched set in memory, which is what a paged list read cannot
            // afford.
            new CreateIndexModel<Ride>(
                Builders<Ride>.IndexKeys
                    .Ascending(r => r.UserId)
                    .Ascending(r => r.DeletedAt)
                    .Descending(r => r.StartTime)),
            new CreateIndexModel<Ride>(
                Builders<Ride>.IndexKeys.Ascending(r => r.Visibility).Descending(r => r.StartTime)),
            // Backs the evaluation worker's claim query.
            new CreateIndexModel<Ride>(
                Builders<Ride>.IndexKeys
                    .Ascending(r => r.EvaluatedAt)
                    .Ascending(r => r.EvaluationFailedAt)),
            // Backs the anonymous share-link lookup. Sparse: only rides with a link
            // issued have the field at all, which is the minority.
            new CreateIndexModel<Ride>(
                Builders<Ride>.IndexKeys.Ascending(r => r.ShareToken),
                new CreateIndexOptions { Sparse = true, Unique = true })
        });

        // Indexes the sync pull needed, now that it is gone. Dropped by name
        // because CreateManyAsync above only adds; a stale index still costs a
        // write on every ride update.
        await DropIfExistsAsync(context.Rides, "UserId_1_ServerUpdatedAt_1");
        await DropIfExistsAsync(context.Rides, "UserId_1_DeletedAt_1_ServerUpdatedAt_1");

        // Follows indexes
        await context.Follows.Indexes.CreateManyAsync(new[]
        {
            new CreateIndexModel<Follow>(
                Builders<Follow>.IndexKeys
                    .Ascending(f => f.FollowerId)
                    .Ascending(f => f.FolloweeId),
                new CreateIndexOptions { Unique = true }),
            new CreateIndexModel<Follow>(
                Builders<Follow>.IndexKeys.Ascending(f => f.FolloweeId))
        });

        // RefreshTokens indexes
        await context.RefreshTokens.Indexes.CreateManyAsync(new[]
        {
            new CreateIndexModel<RefreshToken>(
                Builders<RefreshToken>.IndexKeys.Ascending(t => t.Token),
                new CreateIndexOptions { Unique = true }),
            new CreateIndexModel<RefreshToken>(
                Builders<RefreshToken>.IndexKeys.Ascending(t => t.UserId))
        });
    }

    /// <summary>
    /// Drops an index if it is there, and says nothing if it is not — so this is
    /// safe on a fresh database as well as on one that predates the change.
    /// </summary>
    private static async Task DropIfExistsAsync<T>(IMongoCollection<T> collection, string name)
    {
        try
        {
            await collection.Indexes.DropOneAsync(name);
        }
        catch (MongoCommandException ex) when (ex.CodeName == "IndexNotFound")
        {
            // Already absent. Nothing to do.
        }
    }
}
