using System.Diagnostics;
using FluentAssertions;
using RideJournal.Infrastructure.Services;

namespace RideJournal.Tests.Unit.Services;

public class ChannelRideEvaluationQueueTests
{
    [Fact]
    public async Task WaitForHint_Should_Return_Immediately_When_A_Hint_Is_Waiting()
    {
        var queue = new ChannelRideEvaluationQueue();
        queue.Hint("ride-1");

        var stopwatch = Stopwatch.StartNew();
        await queue.WaitForHintAsync(TimeSpan.FromSeconds(30), CancellationToken.None);

        stopwatch.Elapsed.Should().BeLessThan(TimeSpan.FromSeconds(5));
    }

    [Fact]
    public async Task WaitForHint_Should_Return_On_Timeout_Without_Throwing()
    {
        var queue = new ChannelRideEvaluationQueue();

        var act = () => queue.WaitForHintAsync(
            TimeSpan.FromMilliseconds(50), CancellationToken.None);

        await act.Should().NotThrowAsync();
    }

    [Fact]
    public async Task WaitForHint_Should_Not_Throw_When_The_Host_Is_Shutting_Down()
    {
        // A cancellation escaping here faults the BackgroundService, and .NET's
        // default StopHost behaviour then tears down the whole process on the way
        // out — which showed up as a crash dump on every clean shutdown.
        var queue = new ChannelRideEvaluationQueue();
        using var shutdown = new CancellationTokenSource();
        shutdown.Cancel();

        var act = () => queue.WaitForHintAsync(TimeSpan.FromSeconds(30), shutdown.Token);

        await act.Should().NotThrowAsync();
    }

    [Fact]
    public async Task WaitForHint_Should_Drain_Every_Queued_Hint()
    {
        // The caller re-runs the claim query, which picks up every hinted ride in
        // one batch. Leaving the rest queued would spin the loop once per hint.
        var queue = new ChannelRideEvaluationQueue();
        for (var i = 0; i < 5; i++) queue.Hint($"ride-{i}");

        await queue.WaitForHintAsync(TimeSpan.FromSeconds(30), CancellationToken.None);

        var stopwatch = Stopwatch.StartNew();
        await queue.WaitForHintAsync(TimeSpan.FromMilliseconds(100), CancellationToken.None);
        stopwatch.Elapsed.Should().BeGreaterThan(TimeSpan.FromMilliseconds(50));
    }

    [Fact]
    public void Hint_Should_Not_Block_When_The_Channel_Is_Full()
    {
        // Hints carry nothing the claim query does not already have, so dropping
        // one costs latency and nothing else. Blocking an HTTP request on a full
        // channel would be a far worse trade.
        var queue = new ChannelRideEvaluationQueue();

        var act = () =>
        {
            for (var i = 0; i < 10_000; i++) queue.Hint($"ride-{i}");
        };

        act.Should().NotThrow();
    }
}
