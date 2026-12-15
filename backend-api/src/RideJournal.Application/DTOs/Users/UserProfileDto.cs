namespace RideJournal.Application.DTOs.Users;

public class UserProfileDto
{
    public string Id { get; set; } = string.Empty;

    /// <summary>
    /// Null on anyone else's profile. An email address is not public information,
    /// and it is only here so the signed-in rider can see their own.
    /// </summary>
    public string? Email { get; set; }

    public string DisplayName { get; set; } = string.Empty;
    public string? ProfilePictureBase64 { get; set; }
    public int FollowerCount { get; set; }
    public int FollowingCount { get; set; }
    public bool IsFollowing { get; set; }
    public DateTime CreatedAt { get; set; }
}
