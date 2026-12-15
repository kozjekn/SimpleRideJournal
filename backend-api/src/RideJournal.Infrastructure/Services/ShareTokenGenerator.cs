using System.Security.Cryptography;
using RideJournal.Application.Interfaces;

namespace RideJournal.Infrastructure.Services;

/// <inheritdoc />
public class ShareTokenGenerator : IShareTokenGenerator
{
    /// <summary>
    /// 16 bytes, so guessing a token is not a viable way to read someone's rides.
    /// The token is the only thing gating an otherwise private ride, so this is
    /// sized as a credential rather than as an id.
    /// </summary>
    private const int TokenBytes = 16;

    public string Generate()
    {
        var bytes = RandomNumberGenerator.GetBytes(TokenBytes);

        // Base64Url: no padding and no '+' or '/', so the token can go straight
        // into a path segment without escaping — and without a proxy or a
        // messenger's link parser mangling it.
        return WebEncoders_Base64UrlEncode(bytes);
    }

    private static string WebEncoders_Base64UrlEncode(byte[] bytes) =>
        Convert.ToBase64String(bytes)
            .TrimEnd('=')
            .Replace('+', '-')
            .Replace('/', '_');
}
