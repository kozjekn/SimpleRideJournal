namespace RideJournal.Application.Interfaces;

/// <summary>
/// Runs both pipes over unevaluated rides. Driven by a background worker, so it
/// is expressed as "do one batch" rather than "evaluate this ride" — the claim
/// and the write are part of the same unit of work.
/// </summary>
public interface IRideEvaluationPipeline
{
    /// <summary>
    /// Claims and evaluates up to <paramref name="batchSize"/> rides. Returns how
    /// many were processed, so the caller can drain a backlog instead of sleeping
    /// between batches.
    /// </summary>
    Task<int> RunBatchAsync(int batchSize, CancellationToken cancellationToken);
}
