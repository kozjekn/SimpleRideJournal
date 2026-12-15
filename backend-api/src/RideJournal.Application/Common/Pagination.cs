namespace RideJournal.Application.Common;

/// <summary>
/// Bounds caller-supplied paging parameters.
/// </summary>
/// <remarks>
/// Every list endpoint took <c>skip</c>/<c>limit</c> straight from the query
/// string with no bound, so <c>?limit=1000000</c> was a valid request for the
/// whole collection in one response. Clamping here rather than in a validator
/// keeps the endpoints usable — a caller asking for too much gets the maximum
/// page, not a 400.
/// </remarks>
public static class Pagination
{
    public const int DefaultLimit = 20;
    public const int MaxLimit = 100;

    public static int ClampLimit(int limit) =>
        limit <= 0 ? DefaultLimit : Math.Min(limit, MaxLimit);

    public static int ClampSkip(int skip) => Math.Max(0, skip);
}
