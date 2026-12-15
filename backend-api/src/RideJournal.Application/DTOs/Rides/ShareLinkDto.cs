namespace RideJournal.Application.DTOs.Rides;

/// <summary>Response to creating (or re-reading) a ride's share link.</summary>
public class ShareLinkDto
{
    public string Token { get; set; } = string.Empty;

    /// <summary>
    /// The full URL to hand to a share sheet, built from the configured public
    /// base URL. Assembled server-side so the client does not have to know how the
    /// web bundle is routed.
    /// </summary>
    public string Url { get; set; } = string.Empty;
}
