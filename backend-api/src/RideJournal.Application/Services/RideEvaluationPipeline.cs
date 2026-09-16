using Microsoft.Extensions.Logging;
using RideJournal.Application.Interfaces;
using RideJournal.Domain.Interfaces;

namespace RideJournal.Application.Services;

/// <inheritdoc />
public class RideEvaluationPipeline : IRideEvaluationPipeline
{
    private readonly IRideRepository _rideRepository;
    private readonly IRoutePointNormalizer _normalizer;
    private readonly IRideSummaryEvaluator _evaluator;
    private readonly IRouteOutlineGenerator _outlineGenerator;
    private readonly ILogger<RideEvaluationPipeline> _logger;

    public RideEvaluationPipeline(
        IRideRepository rideRepository,
        IRoutePointNormalizer normalizer,
        IRideSummaryEvaluator evaluator,
        IRouteOutlineGenerator outlineGenerator,
        ILogger<RideEvaluationPipeline> logger)
    {
        _rideRepository = rideRepository;
        _normalizer = normalizer;
        _evaluator = evaluator;
        _outlineGenerator = outlineGenerator;
        _logger = logger;
    }

    public async Task<int> RunBatchAsync(int batchSize, CancellationToken cancellationToken)
    {
        var processed = 0;

        // Sequential, deliberately. Each claim materialises a whole track, and a
        // long ride is multiple megabytes; running a batch of ten concurrently
        // would hold ten of them at once. Do not turn this into Task.WhenAll.
        for (var i = 0; i < batchSize && !cancellationToken.IsCancellationRequested; i++)
        {
            var ride = await _rideRepository.ClaimNextForEvaluationAsync(
                RideEvaluationConstants.MaxEvaluationAttempts);
            if (ride == null) break;

            try
            {
                var normalized = _normalizer.Normalize(ride.RoutePoints);
                var summary = _evaluator.Evaluate(normalized);
                var outline = _outlineGenerator.Generate(normalized);

                await _rideRepository.ApplyEvaluationAsync(
                    ride.Id, normalized, summary, outline, ride.RoutePoints.Count);
                processed++;
            }
            catch (Exception ex)
            {
                // The claim already incremented the attempt counter, so a ride that
                // keeps throwing is dropped from the claim query after the cap
                // rather than being retried forever. Logged per ride: one bad track
                // must not stop the batch.
                _logger.LogError(ex, "Evaluation failed for ride {RideId}.", ride.Id);
                await _rideRepository.MarkEvaluationFailedIfExhaustedAsync(
                    ride.Id, RideEvaluationConstants.MaxEvaluationAttempts);
            }
        }

        return processed;
    }
}
