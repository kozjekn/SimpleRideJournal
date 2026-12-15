using FluentAssertions;
using Microsoft.Extensions.Options;
using RideJournal.Infrastructure.Services;
using RideJournal.Infrastructure.Settings;

namespace RideJournal.Tests.Unit.Services;

/// <summary>
/// The handler tests mock <c>IShareLinkBuilder</c>, so nothing there notices a link
/// that comes out without a host — which is exactly how relative share links shipped.
/// These cover the builder itself.
/// </summary>
public class ShareLinkBuilderTests
{
    private static ShareLinkBuilder BuilderFor(string publicBaseUrl) =>
        new(Options.Create(new AppSettings { PublicBaseUrl = publicBaseUrl }));

    [Theory]
    [InlineData("https://ride.kozjek.dev", "https://ride.kozjek.dev/ride/tok123")]
    [InlineData("https://ride.kozjek.dev/", "https://ride.kozjek.dev/ride/tok123")]
    [InlineData("http://localhost:5000", "http://localhost:5000/ride/tok123")]
    public void BuildUrl_Should_Produce_An_Absolute_Url(string baseUrl, string expected)
    {
        BuilderFor(baseUrl).BuildUrl("tok123").Should().Be(expected);
    }

    [Fact]
    public void BuildUrl_Should_Keep_A_Base_Path()
    {
        // Concatenation would work here but Uri.Combine without the trailing slash
        // would replace "app" rather than append to it.
        BuilderFor("https://kozjek.dev/app")
            .BuildUrl("tok123")
            .Should().Be("https://kozjek.dev/app/ride/tok123");
    }

    [Fact]
    public void BuildUrl_Should_Never_Return_A_Relative_Uri()
    {
        var url = BuilderFor("https://ride.kozjek.dev").BuildUrl("tok123");

        Uri.TryCreate(url, UriKind.Absolute, out var uri).Should().BeTrue();
        uri!.Host.Should().Be("ride.kozjek.dev");
    }
}
