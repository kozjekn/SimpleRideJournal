using System.Text.RegularExpressions;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Interfaces;
using RideJournal.Infrastructure.Persistence;
using MongoDB.Driver;

namespace RideJournal.Infrastructure.Repositories;

public class UserRepository : IUserRepository
{
    private readonly MongoDbContext _context;

    public UserRepository(MongoDbContext context)
    {
        _context = context;
    }

    public async Task<User?> GetByIdAsync(string id)
    {
        return await _context.Users.Find(u => u.Id == id).FirstOrDefaultAsync();
    }

    public async Task<List<User>> GetByIdsAsync(IEnumerable<string> ids)
    {
        var idList = ids.Distinct().ToList();
        if (idList.Count == 0)
            return [];

        return await _context.Users
            .Find(Builders<User>.Filter.In(u => u.Id, idList))
            .ToListAsync();
    }

    public async Task<User?> GetByEmailAsync(string email)
    {
        return await _context.Users.Find(u => u.Email == email).FirstOrDefaultAsync();
    }

    public async Task<User?> GetByGoogleIdAsync(string googleId)
    {
        return await _context.Users.Find(u => u.GoogleId == googleId).FirstOrDefaultAsync();
    }

    public async Task<List<User>> SearchAsync(string query, int skip = 0, int limit = 20)
    {
        // Escaped: the query is a user-typed substring, not a pattern. Unescaped,
        // a name containing "(" or "*" is either an invalid regex (500) or a
        // pathological one.
        var pattern = new MongoDB.Bson.BsonRegularExpression(Regex.Escape(query), "i");
        var filter = Builders<User>.Filter.Or(
            Builders<User>.Filter.Regex(u => u.DisplayName, pattern),
            Builders<User>.Filter.Regex(u => u.Email, pattern)
        );

        return await _context.Users
            .Find(filter)
            .Skip(skip)
            .Limit(limit)
            .ToListAsync();
    }

    public async Task CreateAsync(User user)
    {
        await _context.Users.InsertOneAsync(user);
    }

    public async Task UpdateAsync(User user)
    {
        await _context.Users.ReplaceOneAsync(u => u.Id == user.Id, user);
    }
}
