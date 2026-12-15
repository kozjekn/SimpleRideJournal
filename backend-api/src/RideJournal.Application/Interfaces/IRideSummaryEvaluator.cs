using RideJournal.Domain.Entities;
using RideJournal.Domain.Models;

namespace RideJournal.Application.Interfaces;

/// <summary>
/// Pipe 2 of the evaluation pipeline: reduces a normalized track to the numbers
/// shown on a ride.
/// </summary>
public interface IRideSummaryEvaluator
{
    RideEvaluationSummary Evaluate(IReadOnlyList<NormalizedRoutePoint> points);
}
