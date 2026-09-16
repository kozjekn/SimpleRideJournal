using FluentAssertions;
using RideJournal.Infrastructure.Services;

namespace RideJournal.Tests.Unit.Services;

public class ShareTokenGeneratorTests
{
    private readonly ShareTokenGenerator _generator = new();

    [Fact]
    public void Generate_Should_Be_Url_Safe()
    {
        // The token goes straight into a path segment. '+', '/' and '=' would need
        // escaping, and a messenger's link parser is as likely to truncate them as
        // to escape them.
        var tokens = Enumerable.Range(0, 200).Select(_ => _generator.Generate()).ToList();

        tokens.Should().OnlyContain(t => t.All(
            c => char.IsAsciiLetterOrDigit(c) || c == '-' || c == '_'));
    }

    [Fact]
    public void Generate_Should_Not_Repeat()
    {
        // It is a credential, not an id: a collision would hand one rider's ride to
        // someone holding a link to another.
        var tokens = Enumerable.Range(0, 1000).Select(_ => _generator.Generate()).ToList();

        tokens.Distinct().Should().HaveCount(tokens.Count);
    }

    [Fact]
    public void Generate_Should_Be_Long_Enough_To_Resist_Guessing()
    {
        // 16 bytes in base64url is 22 characters. The token is the only thing
        // gating an otherwise private ride.
        _generator.Generate().Length.Should().BeGreaterThanOrEqualTo(22);
    }
}
