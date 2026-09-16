namespace RideJournal.Application.Interfaces;

/// <summary>
/// Turns a share token into the URL to hand to a share sheet. An abstraction
/// because the public origin is deployment configuration, which Application
/// cannot read.
/// </summary>
public interface IShareLinkBuilder
{
    string BuildUrl(string token);
}
