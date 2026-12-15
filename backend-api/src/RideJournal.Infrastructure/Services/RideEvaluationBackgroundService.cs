using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using RideJournal.Application.Interfaces;
using RideJournal.Infrastructure.Settings;

namespace RideJournal.Infrastructure.Services;

/// <summary>
/// Drains unevaluated rides in the background.
/// </summary>
/// <remarks>
/// <para>
/// Evaluation is deliberately not inline in <c>POST /api/rides</c>: normalising a
/// 200k-point track is real work, and making the upload wait for it would put it
/// behind the request timeout of the slowest ride a rider ever records.
/// </para>
/// <para>
/// Because every ride written before this feature has a null <c>EvaluatedAt</c>,
/// the same loop backfills the existing collection with no separate migration.
/// </para>
/// </remarks>
public class RideEvaluationBackgroundService : BackgroundService
{
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly IRideEvaluationQueue _queue;
    private readonly RideEvaluationSettings _settings;
    private readonly ILogger<RideEvaluationBackgroundService> _logger;

    public RideEvaluationBackgroundService(
        IServiceScopeFactory scopeFactory,
        IRideEvaluationQueue queue,
        IOptions<RideEvaluationSettings> settings,
        ILogger<RideEvaluationBackgroundService> logger)
    {
        _scopeFactory = scopeFactory;
        _queue = queue;
        _settings = settings.Value;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!_settings.Enabled)
        {
            _logger.LogInformation("Ride evaluation worker is disabled by configuration.");
            return;
        }

        var pollInterval = TimeSpan.FromSeconds(Math.Max(1, _settings.PollIntervalSeconds));
        var batchSize = Math.Max(1, _settings.BatchSize);

        while (!stoppingToken.IsCancellationRequested)
        {
            int processed;
            try
            {
                // A scope per pass: the repository and the pipeline are scoped, and
                // a singleton BackgroundService holding one scope for its lifetime
                // would keep a Mongo session and every claimed document alive for
                // as long as the process runs.
                using var scope = _scopeFactory.CreateScope();
                var pipeline = scope.ServiceProvider.GetRequiredService<IRideEvaluationPipeline>();
                processed = await pipeline.RunBatchAsync(batchSize, stoppingToken);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                // Anything the pipeline could not handle per-ride — most likely the
                // database being unreachable. Swallowed and retried after a wait:
                // letting it escape ExecuteAsync silently kills the worker for the
                // lifetime of the process.
                _logger.LogError(ex, "Ride evaluation pass failed; retrying after the poll interval.");
                processed = 0;
            }

            // A full batch means there is probably a backlog, so go straight back
            // round rather than sleeping through it — this is what drains the
            // initial backfill at a sensible rate.
            if (processed >= batchSize) continue;

            await _queue.WaitForHintAsync(pollInterval, stoppingToken);
        }
    }
}
