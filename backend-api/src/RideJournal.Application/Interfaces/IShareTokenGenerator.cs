namespace RideJournal.Application.Interfaces;

/// <summary>Mints the opaque capability token behind a ride's share link.</summary>
public interface IShareTokenGenerator
{
    /// <summary>
    /// A URL-safe token with enough entropy that it cannot be guessed — it is the
    /// only thing protecting an otherwise private ride.
    /// </summary>
    string Generate();
}
