namespace RideJournal.Application.DTOs.Users;

/// <summary>
/// The public face of a user: enough to render a row and open their profile.
/// </summary>
/// <remarks>
/// Deliberately no <c>Email</c>. This shape rides along on feed entries, which are
/// the widest audience any user data reaches — the address belongs only on a rider's
/// own profile.
/// </remarks>
public class UserSummaryDto
{
    public string Id { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;
    public string? ProfilePictureBase64 { get; set; }
}
