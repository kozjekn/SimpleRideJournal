using RideJournal.Domain.Entities;

namespace RideJournal.Domain.Interfaces;

public interface IUserRepository
{
    Task<User?> GetByIdAsync(string id);

    /// <summary>
    /// Batch form of <see cref="GetByIdAsync"/>, for decorating a page of rows with
    /// their authors. One query rather than one per row — a feed page of 20 would
    /// otherwise be 20 round trips. Missing ids are simply absent from the result.
    /// </summary>
    Task<List<User>> GetByIdsAsync(IEnumerable<string> ids);

    Task<User?> GetByEmailAsync(string email);
    Task<User?> GetByGoogleIdAsync(string googleId);
    Task<List<User>> SearchAsync(string query, int skip = 0, int limit = 20);
    Task CreateAsync(User user);
    Task UpdateAsync(User user);
}
