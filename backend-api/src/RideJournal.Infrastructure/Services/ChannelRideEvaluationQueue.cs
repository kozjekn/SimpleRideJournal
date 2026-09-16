using System.Threading.Channels;
using RideJournal.Application.Interfaces;

namespace RideJournal.Infrastructure.Services;

/// <summary>
/// In-memory hint channel, so a just-uploaded ride is evaluated in well under a
/// second instead of waiting out the poll interval.
/// </summary>
/// <remarks>
/// A bounded channel that <b>drops</b> when full. The hints carry no information
/// the claim query does not already have, so losing one costs latency and
/// nothing else — which is what makes dropping the correct full-channel policy
/// here, and what keeps this safe with more than one instance or across a
/// restart.
/// </remarks>
public class ChannelRideEvaluationQueue : IRideEvaluationQueue
{
    private readonly Channel<string> _channel = Channel.CreateBounded<string>(
        new BoundedChannelOptions(256)
        {
            FullMode = BoundedChannelFullMode.DropWrite,
            SingleReader = true,
        });

    public void Hint(string rideId) => _channel.Writer.TryWrite(rideId);

    public async Task WaitForHintAsync(TimeSpan timeout, CancellationToken cancellationToken)
    {
        using var timeoutSource = new CancellationTokenSource(timeout);
        using var linked = CancellationTokenSource.CreateLinkedTokenSource(
            cancellationToken, timeoutSource.Token);

        try
        {
            await _channel.Reader.WaitToReadAsync(linked.Token);

            // Drain whatever else is queued. The caller re-runs the claim query,
            // which will pick up every hinted ride in one batch, so leaving the
            // rest queued would just spin the loop once per hint.
            while (_channel.Reader.TryRead(out _)) { }
        }
        catch (OperationCanceledException)
        {
            // Two ways to get here and neither is a fault: the poll interval
            // elapsed with no hint (falling through to a poll is the point — hints
            // are an optimisation, not the trigger), or the host is shutting down.
            //
            // Not filtered on which token fired: letting a shutdown cancellation
            // escape faults the BackgroundService, and .NET's default
            // BackgroundServiceExceptionBehavior.StopHost then tears down the whole
            // process on the way out. The caller re-checks its stopping token
            // immediately, so returning normally here is enough.
        }
    }
}
