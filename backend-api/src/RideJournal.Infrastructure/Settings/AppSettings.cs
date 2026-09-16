namespace RideJournal.Infrastructure.Settings;

public class AppSettings
{
    /// <summary>
    /// Public origin the web bundle is served from, used to build share URLs.
    /// The combined production image serves the Flutter web build and the API from
    /// the same origin, so in that deployment this is just the API's own URL.
    /// </summary>
    public string PublicBaseUrl { get; set; } = string.Empty;
}
