using Microsoft.Extensions.Options;
using RideJournal.Application.Interfaces;
using RideJournal.Infrastructure.Settings;

namespace RideJournal.Infrastructure.Services;

/// <inheritdoc />
public class ShareLinkBuilder : IShareLinkBuilder
{
    private readonly AppSettings _settings;

    public ShareLinkBuilder(IOptions<AppSettings> settings)
    {
        _settings = settings.Value;
    }

    /// <remarks>
    /// Emits the <b>path</b> form, <c>/ride/{token}</c>, even though the Flutter
    /// web app currently routes on the URL fragment. The API redirects the path to
    /// the fragment, so every link already sent keeps working if and when the app
    /// switches to path URLs — whereas links minted in fragment form would all die
    /// at that switch, and a share link's whole point is to outlive the session
    /// that created it.
    /// </remarks>
    public string BuildUrl(string token) =>
        $"{_settings.PublicBaseUrl.TrimEnd('/')}/ride/{token}";
}
