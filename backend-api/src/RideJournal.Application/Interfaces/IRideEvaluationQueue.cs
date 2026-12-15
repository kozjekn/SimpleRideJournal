namespace RideJournal.Application.Interfaces;

/// <summary>
/// A hint that a ride wants evaluating now rather than at the next poll.
/// </summary>
/// <remarks>
/// Hints only. The worker's claim query stays the source of truth, so a dropped,
/// duplicated or out-of-order hint changes nothing but latency — which is what
/// makes an in-memory channel an acceptable implementation, and what makes this
/// safe across a restart or more than one instance.
/// </remarks>
public interface IRideEvaluationQueue
{
    void Hint(string rideId);

    /// <summary>
    /// Completes when a hint arrives, or after <paramref name="timeout"/>, or on
    /// cancellation. The return value is deliberately not the ride id: the caller
    /// must go back to the claim query regardless.
    /// </summary>
    Task WaitForHintAsync(TimeSpan timeout, CancellationToken cancellationToken);
}
