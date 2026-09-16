using RideJournal.Domain.Entities;
using MongoDB.Bson;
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

        // Drops come first: CreateManyAsync below only adds, and re-creating an
        // index that already exists under the same name with different options is
        // an error rather than a no-op.
        //
        // UserId_1_ServerUpdatedAt_1 and UserId_1_DeletedAt_1_ServerUpdatedAt_1
        // existed only for the sync pull, which is gone; a stale index still costs
        // a write on every ride update. ShareToken_1 was created sparse+unique,
        // which does not do what it looks like — see the comment on its
        // replacement below.
        await DropIfExistsAsync(context.Rides, "UserId_1_ServerUpdatedAt_1");
        await DropIfExistsAsync(context.Rides, "UserId_1_DeletedAt_1_ServerUpdatedAt_1");
        await DropIfExistsAsync(context.Rides, "ShareToken_1");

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
            // Backs the anonymous share-link lookup, and keeps tokens unique — it
            // is a capability, so a collision would hand one rider's ride to
            // someone holding a link to another.
            //
            // PARTIAL, not sparse. A sparse index only skips documents where the
            // field is *absent*, and the driver writes ShareToken as an explicit
            // null for every ride that has no link — so sparse+unique indexed all
            // of them under the same null key and the second ride ever created
            // failed with a duplicate-key error. Filtering on the field being a
            // string indexes only rides that actually have a token.
            new CreateIndexModel<Ride>(
                Builders<Ride>.IndexKeys.Ascending(r => r.ShareToken),
                new CreateIndexOptions<Ride>
                {
                    Unique = true,
                    PartialFilterExpression =
                        Builders<Ride>.Filter.Type(r => r.ShareToken, BsonType.String),
                })
        });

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
