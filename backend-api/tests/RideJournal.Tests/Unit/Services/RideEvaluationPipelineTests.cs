using FluentAssertions;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using RideJournal.Application.Interfaces;
using RideJournal.Application.Services;
using RideJournal.Domain.Entities;
using RideJournal.Domain.Interfaces;
using RideJournal.Domain.Models;

namespace RideJournal.Tests.Unit.Services;

public class RideEvaluationPipelineTests
{
    private readonly Mock<IRideRepository> _rideRepo = new();
    private readonly Mock<IRoutePointNormalizer> _normalizer = new();
    private readonly Mock<IRideSummaryEvaluator> _evaluator = new();
    private readonly Mock<IRouteOutlineGenerator> _outline = new();

    private RideEvaluationPipeline CreatePipeline() => new(
        _rideRepo.Object,
        _normalizer.Object,
        _evaluator.Object,
        _outline.Object,
        NullLogger<RideEvaluationPipeline>.Instance);

    private static Ride RideWithPoints(string id, int pointCount = 3) => new()
    {
        Id = id,
        UserId = "user-1",
        RoutePoints = Enumerable.Range(0, pointCount)
            .Select(i => new RoutePoint { Latitude = 46.0 + i * 0.001, Longitude = 14.0 })
            .ToList(),
    };

    /// <summary>Hands out the given rides one per claim, then nothing.</summary>
    private void QueueClaims(params Ride[] rides)
    {
        var queue = new Queue<Ride>(rides);
        _rideRepo.Setup(r => r.ClaimNextForEvaluationAsync(It.IsAny<int>()))
            .ReturnsAsync(() => queue.Count > 0 ? queue.Dequeue() : null);
    }

    [Fact]
    public async Task RunBatch_Should_Do_Nothing_When_There_Is_Nothing_To_Claim()
    {
        QueueClaims();

        var processed = await CreatePipeline().RunBatchAsync(10, CancellationToken.None);

        processed.Should().Be(0);
        _rideRepo.Verify(
            r => r.ApplyEvaluationAsync(
                It.IsAny<string>(), It.IsAny<List<NormalizedRoutePoint>>(),
                It.IsAny<RideEvaluationSummary>(), It.IsAny<string?>(), It.IsAny<int>()),
            Times.Never);
    }

    [Fact]
    public async Task RunBatch_Should_Stop_Claiming_Once_The_Queue_Is_Empty()
    {
        // Claiming is what costs a database round trip, so an empty queue must end
        // the pass rather than being retried batchSize times.
        QueueClaims(RideWithPoints("ride-1"));
        _normalizer.Setup(n => n.Normalize(It.IsAny<IReadOnlyList<RoutePoint>>()))
            .Returns(new List<NormalizedRoutePoint>());
        _evaluator.Setup(e => e.Evaluate(It.IsAny<IReadOnlyList<NormalizedRoutePoint>>()))
            .Returns(RideEvaluationSummary.Empty);

        var processed = await CreatePipeline().RunBatchAsync(10, CancellationToken.None);

        processed.Should().Be(1);
        _rideRepo.Verify(r => r.ClaimNextForEvaluationAsync(It.IsAny<int>()), Times.Exactly(2));
    }

    [Fact]
    public async Task RunBatch_Should_Write_Evaluation_Output_And_The_Raw_Point_Count()
    {
        var ride = RideWithPoints("ride-1", pointCount: 7);
        QueueClaims(ride);

        var normalized = new List<NormalizedRoutePoint> { new() { Latitude = 46.0 } };
        var summary = new RideEvaluationSummary { DistanceMeters = 1234, MovingTimeMs = 5678 };
        _normalizer.Setup(n => n.Normalize(ride.RoutePoints)).Returns(normalized);
        _evaluator.Setup(e => e.Evaluate(normalized)).Returns(summary);
        _outline.Setup(o => o.Generate(normalized)).Returns("M0,0L1,1");

        await CreatePipeline().RunBatchAsync(10, CancellationToken.None);

        // The point count comes from the RAW track, not the normalized one: it is
        // what the recording actually contains, and outlier rejection would
        // otherwise make it drift down on every re-evaluation.
        _rideRepo.Verify(
            r => r.ApplyEvaluationAsync("ride-1", normalized, summary, "M0,0L1,1", 7),
            Times.Once);
    }

    [Fact]
    public async Task RunBatch_Should_Honour_The_Batch_Size()
    {
        // The pass is sequential precisely because each claim materialises a whole
        // track; the batch size is what bounds how long one pass holds the scope.
        QueueClaims(Enumerable.Range(0, 10).Select(i => RideWithPoints($"ride-{i}")).ToArray());
        _normalizer.Setup(n => n.Normalize(It.IsAny<IReadOnlyList<RoutePoint>>()))
            .Returns(new List<NormalizedRoutePoint>());
        _evaluator.Setup(e => e.Evaluate(It.IsAny<IReadOnlyList<NormalizedRoutePoint>>()))
            .Returns(RideEvaluationSummary.Empty);

        var processed = await CreatePipeline().RunBatchAsync(3, CancellationToken.None);

        processed.Should().Be(3);
    }

    [Fact]
    public async Task RunBatch_Should_Keep_Going_After_One_Ride_Throws()
    {
        // One unparseable track must not stop the pass, or a single bad ride blocks
        // the whole backfill behind it.
        QueueClaims(RideWithPoints("bad"), RideWithPoints("good"));
        _normalizer.Setup(n => n.Normalize(It.IsAny<IReadOnlyList<RoutePoint>>()))
            .Returns(new List<NormalizedRoutePoint>());
        _evaluator.Setup(e => e.Evaluate(It.IsAny<IReadOnlyList<NormalizedRoutePoint>>()))
            .Returns(RideEvaluationSummary.Empty);
        _outline.SetupSequence(o => o.Generate(It.IsAny<IReadOnlyList<NormalizedRoutePoint>>()))
            .Throws(new InvalidOperationException("boom"))
            .Returns("M0,0L1,1");

        var processed = await CreatePipeline().RunBatchAsync(10, CancellationToken.None);

        processed.Should().Be(1);
        _rideRepo.Verify(
            r => r.ApplyEvaluationAsync("good", It.IsAny<List<NormalizedRoutePoint>>(),
                It.IsAny<RideEvaluationSummary>(), "M0,0L1,1", It.IsAny<int>()),
            Times.Once);
    }

    [Fact]
    public async Task RunBatch_Should_Give_Up_On_A_Ride_That_Keeps_Failing()
    {
        // The claim already charged an attempt, so the cap is what eventually stops
        // a poison ride being retried on every single pass, forever.
        QueueClaims(RideWithPoints("bad"));
        _normalizer.Setup(n => n.Normalize(It.IsAny<IReadOnlyList<RoutePoint>>()))
            .Throws(new InvalidOperationException("boom"));

        await CreatePipeline().RunBatchAsync(10, CancellationToken.None);

        _rideRepo.Verify(
            r => r.MarkEvaluationFailedIfExhaustedAsync(
                "bad", RideEvaluationConstants.MaxEvaluationAttempts),
            Times.Once);
    }

    [Fact]
    public async Task RunBatch_Should_Stop_On_Cancellation()
    {
        QueueClaims(Enumerable.Range(0, 10).Select(i => RideWithPoints($"ride-{i}")).ToArray());
        using var source = new CancellationTokenSource();
        source.Cancel();

        var processed = await CreatePipeline().RunBatchAsync(10, source.Token);

        processed.Should().Be(0);
        _rideRepo.Verify(r => r.ClaimNextForEvaluationAsync(It.IsAny<int>()), Times.Never);
    }
}
